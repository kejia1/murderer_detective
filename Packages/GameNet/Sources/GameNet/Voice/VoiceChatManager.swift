import Foundation
import AVFoundation
import Network
import GameCore

private final class UnsafeSendableBox<T>: @unchecked Sendable {
    var value: T
    init(value: T) { self.value = value }
}

/// Lightweight UDP relay server hosted alongside the TCP game server (port = tcpPort + 1).
public final class VoiceRelayServer: @unchecked Sendable {
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.murderdet.voicerelay")
    private var peerConnections: [String: NWConnection] = [:]
    private let onHostReceive: @Sendable (VoicePacket) -> Void

    public init(onHostReceive: @escaping @Sendable (VoicePacket) -> Void) {
        self.onHostReceive = onHostReceive
    }

    public func start(port: UInt16) throws {
        let params = NWParameters.udp
        params.allowLocalEndpointReuse = true
        let nwPort = NWEndpoint.Port(rawValue: port) ?? 47891
        let listener = try NWListener(using: params, on: nwPort)

        listener.stateUpdateHandler = { state in
            if case .ready = state {
                GameLogger.shared.info("VOICE", "UDP 语音中继已启动，端口=\(port)")
            } else if case .failed(let err) = state {
                GameLogger.shared.error("VOICE", "UDP 语音中继启动失败: \(err.localizedDescription)")
            }
        }

        listener.newConnectionHandler = { [weak self] conn in
            self?.handleNewConnection(conn)
        }

        self.listener = listener
        listener.start(queue: queue)
    }

    public func broadcastFromHost(_ packet: VoicePacket) {
        let data = packet.encode()
        queue.async { [weak self] in
            guard let self else { return }
            for (pid, conn) in self.peerConnections where pid != packet.senderPlayerId {
                conn.send(content: data, completion: .contentProcessed { _ in })
            }
        }
    }

    public func stop() {
        queue.sync {
            listener?.cancel()
            listener = nil
            for (_, conn) in peerConnections {
                conn.cancel()
            }
            peerConnections.removeAll()
        }
    }

    private func handleNewConnection(_ conn: NWConnection) {
        conn.stateUpdateHandler = { state in
            if case .failed = state { conn.cancel() }
        }
        conn.start(queue: queue)
        receiveLoop(conn)
    }

    private func receiveLoop(_ conn: NWConnection) {
        conn.receiveMessage { [weak self] data, _, _, error in
            guard let self else { return }
            if let data, let packet = VoicePacket.decode(data), !packet.senderPlayerId.isEmpty {
                // Register or refresh sender UDP connection
                self.peerConnections[packet.senderPlayerId] = conn
                if packet.type == .audio {
                    // Deliver to host player
                    self.onHostReceive(packet)
                    // Relay to all other remote peers
                    for (pid, peer) in self.peerConnections where pid != packet.senderPlayerId {
                        peer.send(content: data, completion: .contentProcessed { _ in })
                    }
                }
            }
            if error == nil {
                self.receiveLoop(conn)
            }
        }
    }
}

/// Real-time AVAudioEngine proximity voice chat manager (16kHz mono Int16 PCM over UDP).
@MainActor
public final class VoiceChatManager: ObservableObject {
    @Published public var isVoiceEnabled: Bool = false
    @Published public var isMicMuted: Bool = true
    @Published public var isLocalSpeaking: Bool = false
    @Published public var speakingPlayerIds: Set<String> = []
    @Published public var statusText: String = "语音未开启"
    @Published public var permissionDenied: Bool = false

    private var audioEngine: AVAudioEngine?
    private var playerNodes: [String: AVAudioPlayerNode] = [:]
    private let playbackFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: VoicePacket.sampleRate, channels: 1, interleaved: false)!
    private var converter: AVAudioConverter?
    private var udpClient: NWConnection?
    private var relayServer: VoiceRelayServer?
    private let netQueue = DispatchQueue(label: "com.murderdet.voiceclient")

    private var localPlayerId: String?
    private var seq: UInt16 = 0
    private var speakerExpiryTasks: [String: Task<Void, Never>] = [:]
    private var mixProvider: (@MainActor (String) -> SpatialMix)?

    public init() {}

    public func setMixProvider(_ provider: @escaping @MainActor (String) -> SpatialMix) {
        self.mixProvider = provider
    }

    public func startAsHost(localPlayerId: String, voicePort: UInt16) {
        stop()
        self.localPlayerId = localPlayerId
        let relay = VoiceRelayServer { [weak self] packet in
            Task { @MainActor in
                self?.handleIncomingPacket(packet)
            }
        }
        do {
            try relay.start(port: voicePort)
            self.relayServer = relay
            self.isVoiceEnabled = true
            self.statusText = "房间语音就绪（按 M 开麦）"
            // Do NOT touch AVAudioEngine synchronously during room creation (prevents macOS CoreAudio MainActor stalls).
        } catch {
            GameLogger.shared.error("VOICE", "房主开启语音端口失败: \(error.localizedDescription)")
            self.statusText = "语音端口启动失败"
        }
    }

    public func startAsClient(localPlayerId: String, host: String, voicePort: UInt16) {
        stop()
        self.localPlayerId = localPlayerId
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: voicePort) ?? 47891)
        let conn = NWConnection(to: endpoint, using: .udp)
        self.udpClient = conn

        conn.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                guard let self else { return }
                switch state {
                case .ready:
                    self.isVoiceEnabled = true
                    self.statusText = "已连入房间语音（按 M 开麦）"
                    self.sendHello()
                    self.receiveClientLoop(conn)
                    GameLogger.shared.info("VOICE", "客户端已连接语音服务器 \(host):\(voicePort)")
                case .failed(let err):
                    self.statusText = "语音连接失败"
                    GameLogger.shared.warn("VOICE", "客户端语音连接失败: \(err.localizedDescription)")
                default:
                    break
                }
            }
        }
        conn.start(queue: netQueue)
    }

    public func toggleMic() {
        if isMicMuted {
            enableMic()
        } else {
            disableMic()
        }
    }

    public func enableMic() {
        guard isVoiceEnabled else {
            statusText = "请先加入或创建房间"
            return
        }
        let current = AVCaptureDevice.authorizationStatus(for: .audio)
        switch current {
        case .authorized:
            startMicCapture()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
                Task { @MainActor in
                    guard let self else { return }
                    if granted {
                        GameLogger.shared.info("VOICE", "已获得麦克风权限")
                        self.startMicCapture()
                    } else {
                        self.permissionDenied = true
                        self.statusText = "未授予麦克风权限"
                        GameLogger.shared.warn("VOICE", "用户拒绝了麦克风权限")
                    }
                }
            }
        default:
            permissionDenied = true
            statusText = "请在系统设置中允许麦克风"
            GameLogger.shared.warn("VOICE", "麦克风权限被拒绝，状态=\(current.rawValue)")
        }
    }

    public func disableMic() {
        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
        }
        isMicMuted = true
        isLocalSpeaking = false
        if let pid = localPlayerId {
            speakingPlayerIds.remove(pid)
        }
        statusText = "麦克风已静音（按 M 开麦）"
        GameLogger.shared.info("VOICE", "麦克风已静音")
    }

    public func stop() {
        disableMic()
        for (_, task) in speakerExpiryTasks { task.cancel() }
        speakerExpiryTasks.removeAll()
        speakingPlayerIds.removeAll()

        udpClient?.cancel()
        udpClient = nil
        relayServer?.stop()
        relayServer = nil

        for (_, node) in playerNodes {
            node.stop()
        }
        playerNodes.removeAll()
        audioEngine?.stop()
        audioEngine = nil
        converter = nil

        isVoiceEnabled = false
        statusText = "语音未开启"
    }

    private func ensurePlaybackEngineStarted() {
        if audioEngine == nil {
            audioEngine = AVAudioEngine()
            // Accessing mainMixerNode ensures a valid output graph exists before start()
            _ = audioEngine?.mainMixerNode
        }
        guard let engine = audioEngine, !engine.isRunning else { return }
        do {
            engine.prepare()
            try engine.start()
            GameLogger.shared.info("VOICE", "AVAudioEngine 音频引擎已启动")
        } catch {
            GameLogger.shared.error("VOICE", "AVAudioEngine 启动失败: \(error.localizedDescription)")
        }
    }

    private func startMicCapture() {
        ensurePlaybackEngineStarted()
        guard let engine = audioEngine else { return }
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0 && inputFormat.channelCount > 0 else {
            statusText = "未检测到可用麦克风"
            GameLogger.shared.warn("VOICE", "无可用麦克风输入设备")
            return
        }

        let targetFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: VoicePacket.sampleRate, channels: 1, interleaved: true)!
        guard let conv = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            statusText = "麦克风采样率转换失败"
            return
        }
        self.converter = conv

        input.removeTap(onBus: 0)
        let bufferSize: AVAudioFrameCount = 1024
        input.installTap(onBus: 0, bufferSize: bufferSize, format: inputFormat) { [weak self] buffer, _ in
            guard let self else { return }
            let ratio = VoicePacket.sampleRate / inputFormat.sampleRate
            let outCapacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
            guard let outBuf = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outCapacity) else { return }

            let inputBox = UnsafeSendableBox(value: buffer)
            let stateBox = UnsafeSendableBox(value: false)
            var error: NSError?
            conv.convert(to: outBuf, error: &error) { _, outStatus in
                if stateBox.value {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                stateBox.value = true
                outStatus.pointee = .haveData
                return inputBox.value
            }
            guard error == nil, let ptr = outBuf.int16ChannelData?[0] else { return }
            let count = Int(outBuf.frameLength)
            guard count > 0 else { return }

            let samples = Array(UnsafeBufferPointer(start: ptr, count: count))
            let rms = VoicePacket.computeRMS(samples)
            let speaking = rms > 0.018

            Task { @MainActor in
                self.dispatchLocalAudio(samples: samples, isSpeaking: speaking)
            }
        }

        isMicMuted = false
        statusText = "🎙 开麦中（自由行动近距离 / 圆桌全员，按 M 静音）"
        GameLogger.shared.info("VOICE", "麦克风已开启采集，源采样率=\(inputFormat.sampleRate)Hz -> 16000Hz")
    }

    private func dispatchLocalAudio(samples: [Int16], isSpeaking: Bool) {
        guard !isMicMuted, let pid = localPlayerId else { return }
        self.isLocalSpeaking = isSpeaking
        if isSpeaking {
            markSpeaking(pid)
        }
        // Only send packets when speaking (keeps bandwidth near 0 when quiet!)
        guard isSpeaking else { return }

        // Split into compact 320-sample (20ms) UDP frames so packets stay well under MTU
        var idx = 0
        while idx < samples.count {
            let end = min(samples.count, idx + 320)
            let chunk = Array(samples[idx..<end])
            seq &+= 1
            let packet = VoicePacket(type: .audio, isSpeaking: true, seq: seq, senderPlayerId: pid, pcmSamples: chunk)
            if let relay = relayServer {
                relay.broadcastFromHost(packet)
            } else if let conn = udpClient {
                let data = packet.encode()
                netQueue.async {
                    conn.send(content: data, completion: .contentProcessed { _ in })
                }
            }
            idx = end
        }
    }

    private func sendHello() {
        guard let pid = localPlayerId, let conn = udpClient else { return }
        let pkt = VoicePacket(type: .hello, isSpeaking: false, seq: 0, senderPlayerId: pid)
        let data = pkt.encode()
        netQueue.async {
            conn.send(content: data, completion: .contentProcessed { _ in })
        }
    }

    private func receiveClientLoop(_ conn: NWConnection) {
        conn.receiveMessage { [weak self] data, _, _, error in
            if let data, let pkt = VoicePacket.decode(data) {
                Task { @MainActor in
                    self?.handleIncomingPacket(pkt)
                }
            }
            if error == nil {
                Task { @MainActor in
                    self?.receiveClientLoop(conn)
                }
            }
        }
    }

    private func handleIncomingPacket(_ packet: VoicePacket) {
        guard packet.type == .audio, !packet.pcmSamples.isEmpty, packet.senderPlayerId != localPlayerId else { return }

        let mix = mixProvider?(packet.senderPlayerId) ?? SpatialMix(gain: 1.0, pan: 0.0)
        guard mix.gain > 0.01 else { return }

        if packet.isSpeaking {
            markSpeaking(packet.senderPlayerId)
        }

        ensurePlaybackEngineStarted()
        guard let engine = audioEngine else { return }

        let playerNode: AVAudioPlayerNode
        if let existing = playerNodes[packet.senderPlayerId] {
            playerNode = existing
        } else {
            playerNode = AVAudioPlayerNode()
            engine.attach(playerNode)
            engine.connect(playerNode, to: engine.mainMixerNode, format: playbackFormat)
            playerNode.play()
            playerNodes[packet.senderPlayerId] = playerNode
        }

        playerNode.volume = mix.gain
        playerNode.pan = mix.pan

        guard let buf = AVAudioPCMBuffer(pcmFormat: playbackFormat, frameCapacity: AVAudioFrameCount(packet.pcmSamples.count)),
              let ch = buf.floatChannelData?[0] else { return }
        buf.frameLength = AVAudioFrameCount(packet.pcmSamples.count)
        for i in 0..<packet.pcmSamples.count {
            ch[i] = Float(packet.pcmSamples[i]) / Float(Int16.max)
        }
        playerNode.scheduleBuffer(buf, completionHandler: nil)
    }

    private func markSpeaking(_ playerId: String) {
        speakingPlayerIds.insert(playerId)
        speakerExpiryTasks[playerId]?.cancel()
        speakerExpiryTasks[playerId] = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(360))
            if !Task.isCancelled {
                self?.speakingPlayerIds.remove(playerId)
            }
        }
    }
}
