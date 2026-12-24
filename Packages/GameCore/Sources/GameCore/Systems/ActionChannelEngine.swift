import Foundation

// MARK: - Universal Action Wind-Up, Channeling & Interrupt Engine (Map-Agnostic)

public enum ChannelKind: String, Codable, Sendable, Equatable {
    case scrubTrace
    case compareLineage
    case smearFakeBlood
    case plantItem
    case tamperPolaroid
}

public struct ActionChannelState: Codable, Sendable, Equatable {
    public let kind: ChannelKind
    public let targetCategory: String
    public let targetId: String
    public let targetX: Double
    public let targetY: Double
    public var progress: Double          // 0.0 ... 1.0
    public let durationSec: Double
    public let startedAt: Double

    public init(
        kind: ChannelKind,
        targetCategory: String,
        targetId: String,
        targetX: Double,
        targetY: Double,
        progress: Double = 0.0,
        durationSec: Double,
        startedAt: Double
    ) {
        self.kind = kind
        self.targetCategory = targetCategory
        self.targetId = targetId
        self.targetX = targetX
        self.targetY = targetY
        self.progress = max(0.0, min(1.0, progress))
        self.durationSec = max(0.25, durationSec)
        self.startedAt = startedAt
    }
}

public struct ChannelInterruptOutcome: Sendable, Equatable {
    public let emitsNoise: Bool
    public let noiseRadius: Double
    public let soundLabel: String
    public let leavesResidue: Bool
    public let stressDelta: Double
}

/// Pure channeling state machine giving delicate physical actions real wind-up tension and interrupt consequences.
public enum ActionChannelEngine {
    public static func baseDuration(for kind: ChannelKind) -> Double {
        switch kind {
        case .scrubTrace: return 1.35
        case .compareLineage: return 1.05
        case .smearFakeBlood: return 1.15
        case .plantItem: return 0.90
        case .tamperPolaroid: return 1.25
        }
    }

    public static func start(
        kind: ChannelKind,
        targetCategory: String,
        targetId: String,
        x: Double,
        y: Double,
        urgency: ActionUrgency,
        focus: Double,
        entropy: Double,
        now: Double
    ) -> ActionChannelState {
        let risk = RiskRewardEngine.evaluate(
            baseDuration: baseDuration(for: kind),
            baseNoiseRadius: 110,
            urgency: urgency,
            entropy: entropy
        )
        // Low focus slows delicate handwork up to +35%
        let focusRatio = max(0.0, min(1.0, focus / ScarcityEngine.maxFocus))
        let focusPenalty = 1.0 + (1.0 - focusRatio) * 0.35
        let dur = max(0.35, risk.effectiveDuration * focusPenalty)
        return ActionChannelState(
            kind: kind,
            targetCategory: targetCategory,
            targetId: targetId,
            targetX: x,
            targetY: y,
            progress: 0.0,
            durationSec: dur,
            startedAt: now
        )
    }

    public static func step(
        _ state: ActionChannelState,
        dt: Double,
        actorMovedFar: Bool,
        urgency: ActionUrgency
    ) -> (state: ActionChannelState, completed: Bool, interrupt: ChannelInterruptOutcome?) {
        if actorMovedFar {
            let outcome = evaluateInterrupt(for: state, urgency: urgency)
            return (state, false, outcome)
        }
        var next = state
        next.progress = min(1.0, state.progress + max(0.0, dt) / state.durationSec)
        if next.progress >= 1.0 {
            return (next, true, nil)
        }
        return (next, false, nil)
    }

    public static func evaluateInterrupt(for state: ActionChannelState, urgency: ActionUrgency) -> ChannelInterruptOutcome {
        let noisy = (urgency == .rushed || state.progress >= 0.35)
        let leavesResidue = state.progress >= 0.25 && (state.kind == .scrubTrace || state.kind == .smearFakeBlood || state.kind == .plantItem)
        let radius = urgency == .rushed ? 185.0 : 120.0
        let label: String
        switch state.kind {
        case .scrubTrace: label = "刷！"
        case .compareLineage: label = "咔"
        case .smearFakeBlood: label = "啪嗒!"
        case .plantItem: label = "哎呀!"
        case .tamperPolaroid: label = "刺啦!"
        }
        let stressDelta = urgency == .rushed ? 8.0 : 4.0
        return ChannelInterruptOutcome(
            emitsNoise: noisy,
            noiseRadius: radius,
            soundLabel: label,
            leavesResidue: leavesResidue,
            stressDelta: stressDelta
        )
    }
}
