import Foundation

// MARK: - Universal Group Psychology Dynamics Engine (Map-Agnostic)

/// Tracks crowd anchoring, bandwagon pile-ons, and repeated empty-accusation fatigue within a court cycle.
public struct GroupDynamicsState: Codable, Sendable, Equatable {
    public var anchoredTargetId: String?
    public var anchorCredibility: Int
    public var anchorStrength: Double                 // 0.0 ... 1.0
    public var accuseCountByActor: [String: Int]
    public var instigatorsByTarget: [String: [String]] // ordered actors who piled onto a target

    public init(
        anchoredTargetId: String? = nil,
        anchorCredibility: Int = 0,
        anchorStrength: Double = 0.0,
        accuseCountByActor: [String: Int] = [:],
        instigatorsByTarget: [String: [String]] = [:]
    ) {
        self.anchoredTargetId = anchoredTargetId
        self.anchorCredibility = anchorCredibility
        self.anchorStrength = anchorStrength
        self.accuseCountByActor = accuseCountByActor
        self.instigatorsByTarget = instigatorsByTarget
    }
}

public struct AccusationImpact: Sendable, Equatable {
    public let effectiveDelta: Int
    public let anchorBonus: Double
    public let bandwagonBonus: Double
    public let fatigueMultiplier: Double
    public let updatedState: GroupDynamicsState
}

public struct BacklashOutcome: Sendable, Equatable {
    public let instigatorIds: [String]
    public let suspicionPenalty: Int
    public let shouldCrackLeadCredibility: Bool
}

/// Pure social-psychology engine producing anchoring, bandwagon inertia, cry-wolf fatigue, and pile-on backlash.
public enum GroupDynamicsEngine {
    /// Evaluates how hard an accusation lands given crowd anchoring, existing pile-on momentum, and accuser fatigue.
    public static func evaluateAccusation(
        baseDelta: Int,
        accuserId: String,
        accuserCredibility: Int,
        targetId: String,
        state: GroupDynamicsState
    ) -> AccusationImpact {
        var next = state
        let priorAccuses = next.accuseCountByActor[accuserId, default: 0]
        next.accuseCountByActor[accuserId] = priorAccuses + 1

        // Exponential cry-wolf fatigue: spamming accusations dilutes weight quickly.
        let fatigueMultiplier = pow(0.80, Double(max(0, priorAccuses - 1)))

        // Anchoring: first credible accusation sets the court's frame.
        var anchorBonus = 1.0
        if next.anchoredTargetId == nil {
            if accuserCredibility >= 2 {
                next.anchoredTargetId = targetId
                next.anchorCredibility = accuserCredibility
                next.anchorStrength = accuserCredibility >= 3 ? 0.34 : 0.20
            }
        } else if next.anchoredTargetId == targetId {
            anchorBonus += next.anchorStrength
        } else {
            // Shifting frame away from a strong anchor incurs mild psychological resistance.
            anchorBonus = max(0.76, 1.0 - next.anchorStrength * 0.45)
        }

        // Bandwagon inertia: each distinct prior accuser compounds pressure on the same target.
        var list = next.instigatorsByTarget[targetId] ?? []
        let priorUniqueCount = Set(list).count
        let bandwagonBonus = 1.0 + min(0.55, Double(priorUniqueCount) * 0.16)
        if !list.contains(accuserId) {
            list.append(accuserId)
        }
        next.instigatorsByTarget[targetId] = list

        let raw = Double(baseDelta) * fatigueMultiplier * anchorBonus * bandwagonBonus
        let effective = max(1, Int(raw.rounded()))
        return AccusationImpact(
            effectiveDelta: effective,
            anchorBonus: anchorBonus,
            bandwagonBonus: bandwagonBonus,
            fatigueMultiplier: fatigueMultiplier,
            updatedState: next
        )
    }

    /// Computes amplified crowd backlash when a piled-on target is exonerated (e.g., fake blood / forged photo exposed).
    public static func evaluateBacklash(clearedTargetId: String, state: GroupDynamicsState) -> BacklashOutcome {
        let instigators = state.instigatorsByTarget[clearedTargetId] ?? []
        let crowdSize = max(1, instigators.count)
        let penalty = min(45, 14 + (crowdSize - 1) * 9)
        return BacklashOutcome(
            instigatorIds: instigators,
            suspicionPenalty: penalty,
            shouldCrackLeadCredibility: state.anchoredTargetId == clearedTargetId && !instigators.isEmpty
        )
    }

    /// Normalized heat (0...1) for diegetic visual pulse rings around an anchored/bandwagoned target.
    public static func targetHeat(for targetId: String, state: GroupDynamicsState) -> Double {
        let count = Double((state.instigatorsByTarget[targetId] ?? []).count)
        let anchorHeat = (state.anchoredTargetId == targetId) ? state.anchorStrength : 0.0
        return max(0.0, min(1.0, count * 0.25 + anchorHeat))
    }
}
