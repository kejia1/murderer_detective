import Testing
import Foundation
import GameCore
@testable import GameNet

@Suite("GameNet Framing & TCP Multiplayer Tests")
struct GameNetTests {
    @Test("Length-prefixed TCP FrameCodec handles split and coalesced chunks")
    func testFrameCodecChunking() throws {
        let p1 = ClientPacket(seq: 1, command: .join(displayName: "Alice"))
        let p2 = ClientPacket(seq: 2, command: .ringBell)
        let combined = try FrameCodec.encode(p1) + FrameCodec.encode(p2)

        let decoder = FrameCodec.Decoder()
        // Feed 3 bytes at a time
        var idx = 0
        var out: [ClientPacket] = []
        while idx < combined.count {
            let end = min(combined.count, idx + 3)
            decoder.append(combined.subdata(in: idx..<end))
            while let msg = try decoder.nextFrame(as: ClientPacket.self) {
                out.append(msg)
            }
            idx = end
        }
        #expect(out.count == 2)
        #expect(out[0].seq == 1)
        #expect(out[1].seq == 2)
    }

    @Test("Two TCP clients sync with host MatchEngine over localhost")
    func testLocalhostTCPMultiplayer() async throws {
        let pack = try ScenarioLoader.loadScenario(id: "01_black_pine_manor")
        let engine = MatchEngine(scenario: pack)
        actor ClientBox {
            var welcomeId: String?
            var lastSnapshot: GameSnapshot?
            func setWelcome(_ id: String) { welcomeId = id }
            func setSnapshot(_ snap: GameSnapshot) { lastSnapshot = snap }
            func id() -> String? { welcomeId }
            func snap() -> GameSnapshot? { lastSnapshot }
        }

        let boxA = ClientBox()
        let boxB = ClientBox()

        actor ServerHolder {
            var server: TCPHostServer?
            func set(_ s: TCPHostServer) { server = s }
            func get() -> TCPHostServer? { server }
        }
        let holder = ServerHolder()

        let wiredServer = TCPHostServer(
            onPacket: { clientId, packet in
                Task {
                    let outcome = await engine.handleCommand(packet.command, from: clientId)
                    if let s = await holder.get() {
                        s.send(ServerPacket(seq: 1, payload: .welcome(playerId: clientId, scenario: pack)), to: clientId)
                        let snap = await engine.snapshot(for: clientId)
                        s.send(ServerPacket(seq: 2, payload: .snapshot(snap)), to: clientId)
                        if let msg = outcome.message {
                            s.send(ServerPacket(seq: 3, payload: .toast(accepted: outcome.accepted, message: msg)), to: clientId)
                        }
                    }
                }
            },
            onDisconnect: { _ in }
        )
        await holder.set(wiredServer)

        let port: UInt16 = 0
        actor ReadyBox {
            var port: UInt16 = 0
            func set(_ p: UInt16) { port = p }
            func get() -> UInt16 { port }
        }
        let ready = ReadyBox()
        let serverWithPort = TCPHostServer(
            onReady: { actual in
                Task { await ready.set(actual) }
            },
            onPacket: { clientId, packet in
                Task {
                    let outcome = await engine.handleCommand(packet.command, from: clientId)
                    if let s = await holder.get() {
                        s.send(ServerPacket(seq: 1, payload: .welcome(playerId: clientId, scenario: pack)), to: clientId)
                        let snap = await engine.snapshot(for: clientId)
                        s.send(ServerPacket(seq: 2, payload: .snapshot(snap)), to: clientId)
                        if let msg = outcome.message {
                            s.send(ServerPacket(seq: 3, payload: .toast(accepted: outcome.accepted, message: msg)), to: clientId)
                        }
                    }
                }
            },
            onDisconnect: { _ in }
        )
        await holder.set(serverWithPort)
        _ = wiredServer

        try serverWithPort.start(port: port, roomName: "TestRoom", advertiseBonjour: false)
        var actualPort: UInt16 = 0
        for _ in 0..<40 {
            actualPort = await ready.get()
            if actualPort > 0 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(actualPort > 0, "TCP listener failed to become ready")

        let clientA = TCPClientConnection(
            onPacket: { pkt in
                Task {
                    switch pkt.payload {
                    case .welcome(let pid, _): await boxA.setWelcome(pid)
                    case .snapshot(let snap): await boxA.setSnapshot(snap)
                    default: break
                    }
                }
            },
            onStateChange: { _, _ in }
        )
        let clientB = TCPClientConnection(
            onPacket: { pkt in
                Task {
                    switch pkt.payload {
                    case .welcome(let pid, _): await boxB.setWelcome(pid)
                    case .snapshot(let snap): await boxB.setSnapshot(snap)
                    default: break
                    }
                }
            },
            onStateChange: { _, _ in }
        )

        clientA.connect(host: "127.0.0.1", port: actualPort)
        clientB.connect(host: "127.0.0.1", port: actualPort)
        try await Task.sleep(for: .milliseconds(250))

        clientA.send(ClientPacket(seq: 1, command: .join(displayName: "玩家甲")))
        clientB.send(ClientPacket(seq: 1, command: .join(displayName: "玩家乙")))
        for _ in 0..<40 {
            let a = await boxA.snap()
            let b = await boxB.snap()
            if a != nil && b != nil { break }
            try await Task.sleep(for: .milliseconds(50))
        }

        let snapA = await boxA.snap()
        let snapB = await boxB.snap()
        #expect(snapA != nil)
        #expect(snapB != nil)
        #expect(await engine.allPlayerIDs().count == 2)

        clientA.disconnect()
        clientB.disconnect()
        serverWithPort.stop()
    }

    @Test("VoicePacket binary round-trip encodes and decodes PCM samples accurately")
    func testVoicePacketRoundTrip() {
        let samples: [Int16] = [0, 1200, -1200, 16384, -16384, 32000, -32000]
        let original = VoicePacket(type: .audio, isSpeaking: true, seq: 42, senderPlayerId: "net_abc123", pcmSamples: samples)
        let raw = original.encode()
        let decoded = VoicePacket.decode(raw)
        #expect(decoded == original)
        #expect(VoicePacket.computeRMS(samples) > 0.1)
    }

    @Test("SpatialVoiceMixer applies global roundtable, proximity fade, room muffling, stereo pan, and dead anti-spoiler")
    func testSpatialVoiceMixer() {
        var listener = PlayerState(id: "p1", displayName: "A", isBot: false, isHost: true, roleId: "baron_arthur", x: 100, y: 100, roomId: "study", shoeType: .boot, stains: [])
        var speaker = PlayerState(id: "p2", displayName: "B", isBot: false, isHost: false, roleId: "widow_elena", x: 100, y: 100, roomId: "study", shoeType: .heel, stains: [])

        // Roundtable -> full volume centered
        let rt = SpatialVoiceMixer.compute(phase: .roundtable, listener: listener, speaker: speaker)
        #expect(rt.gain == 1.0)
        #expect(rt.pan == 0.0)

        // Close same room -> full volume
        speaker.x = 150
        let close = SpatialVoiceMixer.compute(phase: .freeRoam, listener: listener, speaker: speaker)
        #expect(close.gain == 1.0)
        #expect(close.pan > 0.1) // speaker is to the right

        // Mid distance different room -> muffled
        speaker.x = 260
        speaker.roomId = "upper_corridor"
        let muffled = SpatialVoiceMixer.compute(phase: .freeRoam, listener: listener, speaker: speaker)
        #expect(muffled.gain > 0.0 && muffled.gain < 0.5)

        // Far away -> silent
        speaker.x = 700
        let far = SpatialVoiceMixer.compute(phase: .freeRoam, listener: listener, speaker: speaker)
        #expect(far.gain == 0.0)

        // Dead speaker -> alive listener blocked (anti-spoiler!)
        speaker.x = 110
        speaker.roomId = "study"
        speaker.status = .dead
        let ghostToAlive = SpatialVoiceMixer.compute(phase: .freeRoam, listener: listener, speaker: speaker)
        #expect(ghostToAlive.gain == 0.0)

        // Dead -> dead allowed
        listener.status = .dead
        let ghostToGhost = SpatialVoiceMixer.compute(phase: .freeRoam, listener: listener, speaker: speaker)
        #expect(ghostToGhost.gain > 0.8)

        // Roundtable anti-spoiler: dead speaker -> alive listener MUST be muted!
        listener.status = .alive
        speaker.status = .dead
        let rtDeadToAlive = SpatialVoiceMixer.compute(phase: .roundtable, listener: listener, speaker: speaker)
        #expect(rtDeadToAlive.gain == 0.0)

        // Post-game replay -> everyone hears everyone!
        let replayAll = SpatialVoiceMixer.compute(phase: .replaySummary, listener: listener, speaker: speaker)
        #expect(replayAll.gain == 1.0)
    }
}
