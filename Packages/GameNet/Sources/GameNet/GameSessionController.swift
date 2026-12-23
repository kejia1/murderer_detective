import Foundation
import Network
import GameCore

@MainActor
public final class GameSessionController: ObservableObject {
    public enum ConnectionMode: Equatable {
        case disconnected
        case hosting
        case joining
        case connectedClient
    }

    @Published public var mode: ConnectionMode = .disconnected
    @Published public var availableScenarioIDs: [String] = []
    @Published public var scenarioSummaries: [ScenarioSummary] = []
    @Published public var selectedScenarioID: String = "01_black_pine_manor"
    @Published public var scenario: ScenarioPack?
    @Published public var localPlayerId: String?
    @Published public var snapshot: GameSnapshot?
    @Published public var statusToast: String?
    @Published public var discoveredResults: [NWBrowser.Result] = []
    @Published public var hostingPort: UInt16 = 0
    @Published public var errorMessage: String?
    @Published public var archive: PlayerArchive = PlayerArchiveStore.load()
    @Published public var selectedPaceMode: MatchPaceMode = .blitz
    @Published public var selectedNightModifier: NightModifier? = nil
    @Published public var lastArchiveRewardText: String?
    public let voice = VoiceChatManager()

    private var hostEngine: MatchEngine?
    private var hostServer: TCPHostServer?
    private var clientConn: TCPClientConnection?
    private var browser: BonjourRoomBrowser?
    private var tickTask: Task<Void, Never>?
    private var clientSeq: Int = 0
    private var serverSeq: Int = 0
    private var remoteClientIDs: Set<String> = []
    private var toastClearTask: Task<Void, Never>?
    private var joinedHostAddress: String = "127.0.0.1"
    private var joinedVoicePort: UInt16 = 47891
    private var pendingClientVoiceStart: Bool = false

    public init() {
        refreshScenarios()
        startBrowsing()
        voice.setMixProvider { [weak self] speakerId in
            guard let self, let snap = self.snapshot, let myId = self.localPlayerId,
                  let me = snap.players.first(where: { $0.id == myId }),
                  let speaker = snap.players.first(where: { $0.id == speakerId }) else {
                return SpatialMix(gain: 1.0, pan: 0.0)
            }
            return SpatialVoiceMixer.compute(phase: snap.phase, listener: me, speaker: speaker)
        }
    }

    public func refreshScenarios() {
        let summaries = ScenarioLoader.loadScenarioSummaries()
        scenarioSummaries = summaries
        availableScenarioIDs = summaries.map(\.id)
        if let first = availableScenarioIDs.first, !availableScenarioIDs.contains(selectedScenarioID) {
            selectedScenarioID = first
        }
    }

    public func startBrowsing() {
        browser?.stop()
        let b = BonjourRoomBrowser { [weak self] results in
            Task { @MainActor in
                self?.discoveredResults = results
            }
        }
        browser = b
        b.start()
    }

    public func hostRoom(playerName: String, port: UInt16 = 47890, fillWithBotsImmediately: Bool = false) {
        disconnect()
        do {
            let pack = try ScenarioLoader.loadScenario(id: selectedScenarioID)
            let issues = ScenarioValidator.validate(pack)
            guard issues.isEmpty else {
                let msg = "剧本校验失败: \(issues.first!.description)"
                GameLogger.shared.error("SCENARIO", msg)
                errorMessage = msg
                return
            }
            GameLogger.shared.info("NET", "创建房主房间: 剧本=\(pack.id) 昵称=\(playerName) 端口=\(port) 补AI=\(fillWithBotsImmediately)")

            let engine = MatchEngine(scenario: pack)
            self.scenario = pack
            self.hostEngine = engine
            let hostId = "host_local"
            self.localPlayerId = hostId
            self.mode = .hosting
            self.errorMessage = nil

            let server = TCPHostServer(
                onReady: { [weak self] actualPort in
                    Task { @MainActor in
                        self?.hostingPort = actualPort
                        let voicePort = actualPort &+ 1
                        self?.voice.startAsHost(localPlayerId: hostId, voicePort: voicePort)
                        self?.showToast("联机房间已开启（端口 \(actualPort)，语音端口 \(voicePort)）")
                    }
                },
                onPacket: { [weak self] clientId, packet in
                    Task { @MainActor in
                        await self?.handleRemotePacket(clientId: clientId, packet: packet)
                    }
                },
                onDisconnect: { [weak self] clientId in
                    Task { @MainActor in
                        self?.remoteClientIDs.remove(clientId)
                        await self?.hostEngine?.disconnectPlayer(id: clientId)
                    }
                }
            )
            self.hostServer = server
            try server.start(port: port, roomName: "\(playerName)的\(pack.title)")

            Task {
                _ = await engine.registerPlayer(id: hostId, displayName: playerName, isHost: true, isBot: false)
                _ = await engine.handleCommand(.setPaceMode(mode: self.selectedPaceMode), from: hostId)
                _ = await engine.handleCommand(.setNightModifier(modifier: self.selectedNightModifier), from: hostId)
                if fillWithBotsImmediately {
                    let outcome = await engine.handleCommand(.startMatch(fillWithBots: true), from: hostId)
                    GameLogger.shared.info("NET", "一键开黑 startMatch accepted=\(outcome.accepted) msg=\(outcome.message ?? "ok")")
                    if let msg = outcome.message { self.showToast(msg) }
                }
                let snap = await engine.snapshot(for: hostId)
                self.snapshot = snap
                self.recordReplayIfNeeded(snap)
                GameLogger.shared.info("NET", "初始快照已下发 phase=\(snap.phase.rawValue) players=\(snap.players.count)")
                self.startHostLoop()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func joinRoom(host: String, port: UInt16, playerName: String) {
        disconnect()
        mode = .joining
        errorMessage = nil
        joinedHostAddress = host
        joinedVoicePort = port &+ 1
        pendingClientVoiceStart = true

        let conn = TCPClientConnection(
            onPacket: { [weak self] packet in
                Task { @MainActor in
                    self?.handleServerPacket(packet)
                }
            },
            onStateChange: { [weak self] connected, err in
                Task { @MainActor in
                    if connected {
                        self?.mode = .connectedClient
                        self?.send(.join(displayName: playerName))
                        self?.showToast("已连接到房主服务器！")
                    } else {
                        self?.mode = .disconnected
                        self?.errorMessage = err ?? "连接已断开"
                    }
                }
            }
        )
        clientConn = conn
        conn.connect(host: host, port: port)
    }

    public func joinDiscoveredRoom(_ result: NWBrowser.Result, playerName: String) {
        disconnect()
        mode = .joining
        errorMessage = nil

        let conn = TCPClientConnection(
            onPacket: { [weak self] packet in
                Task { @MainActor in
                    self?.handleServerPacket(packet)
                }
            },
            onStateChange: { [weak self] connected, err in
                Task { @MainActor in
                    if connected {
                        self?.mode = .connectedClient
                        self?.send(.join(displayName: playerName))
                        self?.showToast("已加入局域网房间！")
                    } else {
                        self?.mode = .disconnected
                        self?.errorMessage = err ?? "连接已断开"
                    }
                }
            }
        )
        clientConn = conn
        conn.connect(endpoint: result.endpoint)
    }

    public func send(_ command: GameCommand) {
        if case .move = command {
            // move is already throttled-logged in WorldScene to avoid spamming
        } else {
            GameLogger.shared.info("CMD", "发送指令: \(command)")
        }
        if let engine = hostEngine, let hostId = localPlayerId {
            Task {
                let outcome = await engine.handleCommand(command, from: hostId)
                if !outcome.accepted {
                    GameLogger.shared.warn("CMD", "指令被拒: \(command) 原因=\(outcome.message ?? "无")")
                }
                if let msg = outcome.message {
                    self.showToast(msg)
                }
                let snap = await engine.snapshot(for: hostId)
                self.snapshot = snap
                self.recordReplayIfNeeded(snap)
            }
        } else if let conn = clientConn {
            clientSeq += 1
            conn.send(ClientPacket(seq: clientSeq, command: command))
        }
    }

    public func attachNewspaperToArchive(path: String, matchId: String) {
        archive.attachNewspaperPath(path, forMatchId: matchId)
        PlayerArchiveStore.save(archive)
    }

    private func recordReplayIfNeeded(_ snap: GameSnapshot?) {
        guard let snap, snap.phase == .replaySummary, let replay = snap.replay, let myId = localPlayerId else { return }
        guard !archive.recordedMatchIDs.contains(replay.matchId) else { return }
        let res = archive.recordMatch(replay: replay, localPlayerId: myId)
        PlayerArchiveStore.save(archive)
        var parts = ["+\(res.xpGained) XP"]
        if !res.newlyUnlockedTitles.isEmpty {
            parts.append("新称号：\(res.newlyUnlockedTitles.joined(separator: "、"))")
        }
        if !res.newlyCompletedBounties.isEmpty {
            parts.append("达成悬赏：\(res.newlyCompletedBounties.joined(separator: "、"))")
        }
        lastArchiveRewardText = parts.joined(separator: " · ")
    }

    public func disconnect() {
        voice.stop()
        pendingClientVoiceStart = false
        tickTask?.cancel()
        tickTask = nil
        hostServer?.stop()
        hostServer = nil
        hostEngine = nil
        remoteClientIDs.removeAll()
        clientConn?.disconnect()
        clientConn = nil
        localPlayerId = nil
        snapshot = nil
        lastArchiveRewardText = nil
        mode = .disconnected
        hostingPort = 0
    }

    private func handleRemotePacket(clientId: String, packet: ClientPacket) async {
        guard let engine = hostEngine, let server = hostServer, let pack = scenario else { return }
        if !remoteClientIDs.contains(clientId) {
            remoteClientIDs.insert(clientId)
            serverSeq += 1
            server.send(ServerPacket(seq: serverSeq, payload: .welcome(playerId: clientId, scenario: pack)), to: clientId)
        }
        let outcome = await engine.handleCommand(packet.command, from: clientId)
        if let msg = outcome.message {
            serverSeq += 1
            server.send(ServerPacket(seq: serverSeq, payload: .toast(accepted: outcome.accepted, message: msg)), to: clientId)
        }
    }

    private func handleServerPacket(_ packet: ServerPacket) {
        switch packet.payload {
        case .welcome(let playerId, let pack):
            self.localPlayerId = playerId
            self.scenario = pack
            if pendingClientVoiceStart {
                pendingClientVoiceStart = false
                voice.startAsClient(localPlayerId: playerId, host: joinedHostAddress, voicePort: joinedVoicePort)
            }
        case .snapshot(let snap):
            self.snapshot = snap
            self.recordReplayIfNeeded(snap)
        case .toast(_, let msg):
            self.showToast(msg)
        case .error(let msg):
            self.errorMessage = msg
        }
    }

    private func startHostLoop() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            var broadcastAccum = 0.0
            var botRunner = BotRunner()
            let dt = 0.05 // 20 Hz
            while !Task.isCancelled {
                guard let self, let engine = self.hostEngine, let hostId = self.localPlayerId else { break }
                await engine.tick(dt: dt)
                await botRunner.step(engine: engine, dt: dt)
                broadcastAccum += dt
                if broadcastAccum >= 0.05 {
                    broadcastAccum = 0
                    let hostSnap = await engine.snapshot(for: hostId)
                    self.snapshot = hostSnap
                    self.recordReplayIfNeeded(hostSnap)
                    if let server = self.hostServer, !self.remoteClientIDs.isEmpty {
                        for cid in self.remoteClientIDs {
                            let snap = await engine.snapshot(for: cid)
                            self.serverSeq += 1
                            server.send(ServerPacket(seq: self.serverSeq, payload: .snapshot(snap)), to: cid)
                        }
                    }
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    private func showToast(_ text: String) {
        statusToast = text
        toastClearTask?.cancel()
        toastClearTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.2))
            if !Task.isCancelled {
                self?.statusToast = nil
            }
        }
    }
}
