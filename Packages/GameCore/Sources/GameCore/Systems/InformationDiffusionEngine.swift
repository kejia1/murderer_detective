import Foundation

// MARK: - Universal Information Diffusion & Rumor Mutation Engine (Map-Agnostic)

/// How an actor chooses to relay an observed fact to the room or another player.
public enum DiffusionIntent: String, Codable, Sendable, Equatable {
    case faithful  // passes observed data honestly (still loses slight fidelity per hop)
    case vague     // intentionally obscures room or identity
    case spin      // shifts timestamp/room deliberately, marking the signal mutated
}

/// A portable, hop-tracked signal that mutates deterministically as it travels from actor to actor.
public struct DiffusedSignal: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let rootFactId: String
    public let originObserverId: String
    public let chain: [String]
    public let subjectLabel: String
    public let verbLabel: String
    public let roomId: String
    public let approxClockSec: Double
    public let reliability: Double     // 0.0 ... 1.0
    public let isMutated: Bool
    public let intent: DiffusionIntent

    public var hopCount: Int { max(0, chain.count - 1) }
    public var rootSourceId: String { originObserverId }
}

/// Pure propagation engine tracking hop decay, deterministic distortion, mutation lineage, and forked contradictions.
public enum InformationDiffusionEngine {
    public static let maxHops: Int = 5

    public static func seed(from observed: ObservedFact, fact: WorldFact, observerId: String) -> DiffusedSignal {
        DiffusedSignal(
            id: "sig_\(fact.id)_\(observerId)",
            rootFactId: fact.id,
            originObserverId: observerId,
            chain: [observerId],
            subjectLabel: observed.subjectLabel,
            verbLabel: observed.verbLabel,
            roomId: fact.roomId,
            approxClockSec: observed.approxClockSec,
            reliability: observed.confidence,
            isMutated: observed.isBlurred,
            intent: .faithful
        )
    }

    /// Relays an existing signal through another actor, degrading reliability and applying deterministic jitter or spin.
    public static func relay(
        _ signal: DiffusedSignal,
        via actorId: String,
        intent: DiffusionIntent,
        entropy: Double,
        overrideRoomId: String? = nil
    ) -> DiffusedSignal {
        let nextChain = signal.chain.count < maxHops + 1 ? (signal.chain + [actorId]) : signal.chain
        let hopPenalty = 0.14 + max(0.0, min(0.10, entropy / 900.0))
        let intentPenalty: Double
        switch intent {
        case .faithful: intentPenalty = 0.0
        case .vague: intentPenalty = 0.12
        case .spin: intentPenalty = 0.22
        }
        let nextReliability = max(0.08, signal.reliability - hopPenalty - intentPenalty)

        let jitterScale = (1.0 - nextReliability) * 18.0 + (intent == .spin ? 22.0 : 0.0)
        let h = stableHash("\(signal.id)|\(actorId)|\(nextChain.count)|\(intent.rawValue)")
        let signedUnit = (Double(h % 1001) / 500.0) - 1.0
        let nextClock = signal.approxClockSec + signedUnit * jitterScale

        let nextSubject = (intent == .vague || nextReliability < 0.40) ? "模糊身影" : signal.subjectLabel
        let nextRoom = (intent == .spin && overrideRoomId != nil) ? overrideRoomId! : signal.roomId
        let mutated = signal.isMutated || intent == .spin || nextReliability < 0.46

        return DiffusedSignal(
            id: "sig_\(signal.rootFactId)_\(actorId)_h\(nextChain.count - 1)",
            rootFactId: signal.rootFactId,
            originObserverId: signal.originObserverId,
            chain: nextChain,
            subjectLabel: nextSubject,
            verbLabel: signal.verbLabel,
            roomId: nextRoom,
            approxClockSec: nextClock,
            reliability: nextReliability,
            isMutated: mutated,
            intent: intent
        )
    }

    /// Detects whether two relayed signals spawned from the same root fact now disagree (hearsay fork / lie detected).
    public static func isForkContradiction(_ a: DiffusedSignal, _ b: DiffusedSignal) -> Bool {
        guard a.rootFactId == b.rootFactId else { return false }
        let roomDiff = a.roomId != b.roomId
        let timeDiff = abs(a.approxClockSec - b.approxClockSec) >= 28.0
        return roomDiff || timeDiff
    }

    private static func stableHash(_ text: String) -> UInt64 {
        var h: UInt64 = 14695981039346656037
        for byte in text.utf8 {
            h ^= UInt64(byte)
            h &*= 1099511628211
        }
        return h
    }
}
