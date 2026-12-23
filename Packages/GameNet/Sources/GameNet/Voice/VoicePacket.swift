import Foundation
import GameCore

public enum VoicePacketType: UInt8, Sendable {
    case hello = 1
    case audio = 2
}

/// Compact binary UDP voice frame (42-byte header + optional 16kHz mono Int16 PCM payload).
public struct VoicePacket: Sendable, Equatable {
    public static let magic: UInt32 = 0x4D44_5631 // "MDV1"
    public static let headerSize: Int = 42
    public static let maxPlayerIDBytes: Int = 32
    public static let sampleRate: Double = 16_000

    public let type: VoicePacketType
    public let isSpeaking: Bool
    public let seq: UInt16
    public let senderPlayerId: String
    public let pcmSamples: [Int16]

    public init(type: VoicePacketType, isSpeaking: Bool, seq: UInt16, senderPlayerId: String, pcmSamples: [Int16] = []) {
        self.type = type
        self.isSpeaking = isSpeaking
        self.seq = seq
        self.senderPlayerId = senderPlayerId
        self.pcmSamples = pcmSamples
    }

    public func encode() -> Data {
        var data = Data(capacity: Self.headerSize + pcmSamples.count * 2)
        var magicBE = Self.magic.bigEndian
        withUnsafeBytes(of: &magicBE) { data.append(contentsOf: $0) }
        data.append(type.rawValue)
        data.append(isSpeaking ? 1 : 0)
        var seqBE = seq.bigEndian
        withUnsafeBytes(of: &seqBE) { data.append(contentsOf: $0) }

        var idBytes = [UInt8](repeating: 0, count: Self.maxPlayerIDBytes)
        let utf8 = Array(senderPlayerId.utf8.prefix(Self.maxPlayerIDBytes))
        for i in 0..<utf8.count { idBytes[i] = utf8[i] }
        data.append(contentsOf: idBytes)

        var countBE = UInt16(min(pcmSamples.count, 2048)).bigEndian
        withUnsafeBytes(of: &countBE) { data.append(contentsOf: $0) }

        for s in pcmSamples.prefix(2048) {
            var le = s.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        return data
    }

    public static func decode(_ data: Data) -> VoicePacket? {
        guard data.count >= headerSize else { return nil }
        let bytes = [UInt8](data)
        let magicVal = (UInt32(bytes[0]) << 24) | (UInt32(bytes[1]) << 16) | (UInt32(bytes[2]) << 8) | UInt32(bytes[3])
        guard magicVal == magic else { return nil }
        guard let type = VoicePacketType(rawValue: bytes[4]) else { return nil }
        let speaking = bytes[5] != 0
        let seq = (UInt16(bytes[6]) << 8) | UInt16(bytes[7])

        let idSlice = bytes[8..<(8 + maxPlayerIDBytes)]
        let trimmed = idSlice.prefix { $0 != 0 }
        let senderId = String(bytes: trimmed, encoding: .utf8) ?? ""

        let sampleCount = Int((UInt16(bytes[40]) << 8) | UInt16(bytes[41]))
        let expectedTotal = headerSize + sampleCount * 2
        guard data.count >= expectedTotal else { return nil }

        var samples: [Int16] = []
        samples.reserveCapacity(sampleCount)
        var offset = headerSize
        for _ in 0..<sampleCount {
            let lo = UInt16(bytes[offset])
            let hi = UInt16(bytes[offset + 1]) << 8
            samples.append(Int16(bitPattern: lo | hi))
            offset += 2
        }

        return VoicePacket(type: type, isSpeaking: speaking, seq: seq, senderPlayerId: senderId, pcmSamples: samples)
    }

    public static func computeRMS(_ samples: [Int16]) -> Float {
        guard !samples.isEmpty else { return 0 }
        var sum: Float = 0
        for s in samples {
            let f = Float(s) / Float(Int16.max)
            sum += f * f
        }
        return sqrt(sum / Float(samples.count))
    }
}

public struct SpatialMix: Sendable, Equatable {
    public let gain: Float // 0.0 ... 1.0
    public let pan: Float  // -1.0 (left) ... +1.0 (right)

    public init(gain: Float, pan: Float) {
        self.gain = gain
        self.pan = pan
    }
}

/// Computes proximity voice attenuation, wall muffling, stereo pan, and dead-to-alive anti-spoiler rules.
public enum SpatialVoiceMixer {
    public static let fullVolumeDistance: Double = 110.0
    public static let maxHearingDistance: Double = 360.0
    public static let differentRoomMuffle: Float = 0.45

    public static func compute(
        phase: MatchPhase,
        listener: PlayerState,
        speaker: PlayerState
    ) -> SpatialMix {
        guard listener.id != speaker.id else { return SpatialMix(gain: 0, pan: 0) }

        // Lobby, election, and post-game replay -> everyone talks freely
        if phase == .lobby || phase == .introElectDetective || phase == .replaySummary {
            return SpatialMix(gain: 1.0, pan: 0.0)
        }

        // Anti-spoiler rule: during BOTH freeRoam and roundtable, alive players CANNOT hear dead/jailed!
        if listener.status == .alive && speaker.status != .alive {
            return SpatialMix(gain: 0.0, pan: 0.0)
        }

        // Ghost / cellar channel: dead & jailed hear each other clearly
        if listener.status != .alive && speaker.status != .alive {
            return SpatialMix(gain: 0.9, pan: 0.0)
        }

        // Alive speakers in roundtable -> clear global room voice
        if phase == .roundtable {
            return SpatialMix(gain: 1.0, pan: 0.0)
        }

        // Proximity voice between living players
        let dist = hypot(speaker.x - listener.x, speaker.y - listener.y)
        if dist >= maxHearingDistance {
            return SpatialMix(gain: 0.0, pan: 0.0)
        }

        var gain: Float
        if dist <= fullVolumeDistance {
            gain = 1.0
        } else {
            let t = (dist - fullVolumeDistance) / (maxHearingDistance - fullVolumeDistance)
            gain = Float(max(0.0, 1.0 - t))
        }

        // Wall / different-room muffling
        if listener.roomId != speaker.roomId {
            gain *= differentRoomMuffle
        }

        // Stereo left/right pan based on relative horizontal position
        let dx = speaker.x - listener.x
        let pan = Float(max(-1.0, min(1.0, dx / 220.0)))
        return SpatialMix(gain: gain, pan: pan)
    }

    public static func compute(
        phase: MatchPhase,
        listener: PlayerView,
        speaker: PlayerView
    ) -> SpatialMix {
        guard listener.id != speaker.id else { return SpatialMix(gain: 0, pan: 0) }
        if phase == .lobby || phase == .introElectDetective || phase == .replaySummary { return SpatialMix(gain: 1.0, pan: 0.0) }
        if listener.status == .alive && speaker.status != .alive { return SpatialMix(gain: 0.0, pan: 0.0) }
        if listener.status != .alive && speaker.status != .alive { return SpatialMix(gain: 0.9, pan: 0.0) }
        if phase == .roundtable { return SpatialMix(gain: 1.0, pan: 0.0) }
        guard speaker.x >= 0 && speaker.y >= 0 else { return SpatialMix(gain: 0.0, pan: 0.0) }

        let dist = hypot(speaker.x - listener.x, speaker.y - listener.y)
        if dist >= maxHearingDistance { return SpatialMix(gain: 0.0, pan: 0.0) }

        var gain: Float
        if dist <= fullVolumeDistance {
            gain = 1.0
        } else {
            let t = (dist - fullVolumeDistance) / (maxHearingDistance - fullVolumeDistance)
            gain = Float(max(0.0, 1.0 - t))
        }
        if listener.roomId != speaker.roomId {
            gain *= differentRoomMuffle
        }
        let pan = Float(max(-1.0, min(1.0, (speaker.x - listener.x) / 220.0)))
        return SpatialMix(gain: gain, pan: pan)
    }
}
