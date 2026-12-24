import Foundation

// MARK: - Universal Risk-Reward & Urgency Curve Engine (Map-Agnostic)

/// Universal pacing stance allowing any player to trade speed/efficiency for noise/trace/stress exposure.
public enum ActionUrgency: String, Codable, Sendable, CaseIterable, Equatable, Identifiable {
    case stealth  // slow, quiet, minimal trace, calms stress
    case normal   // balanced baseline
    case rushed   // fast & sloppy: louder sound ripples, stronger trace spread, higher stress & entropy

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .stealth: return "轻手轻脚"
        case .normal: return "正常"
        case .rushed: return "匆忙强干"
        }
    }

    public var icon: String {
        switch self {
        case .stealth: return "🤫"
        case .normal: return "🚶"
        case .rushed: return "🏃"
        }
    }

    public var next: ActionUrgency {
        switch self {
        case .stealth: return .normal
        case .normal: return .rushed
        case .rushed: return .stealth
        }
    }
}

public struct ActionRiskOutcome: Sendable, Equatable {
    public let effectiveDuration: Double
    public let speedMultiplier: Double
    public let effectiveNoiseRadius: Double
    public let traceTransferMultiplier: Double
    public let stressDelta: Double
    public let entropyDelta: Double
}

/// Pure mathematical tradeoff curve applied uniformly to movement, tasks, doors, pickups, and sabotage.
public enum RiskRewardEngine {
    public static func evaluate(
        baseDuration: Double = 1.0,
        baseNoiseRadius: Double = 120.0,
        urgency: ActionUrgency,
        entropy: Double = 0.0
    ) -> ActionRiskOutcome {
        let normEntropy = max(0.0, min(1.0, entropy / 100.0))
        let speed: Double
        let noise: Double
        let trace: Double
        let stress: Double
        let entDelta: Double

        switch urgency {
        case .stealth:
            speed = 0.68
            noise = 0.48
            trace = 0.55
            stress = -4.0
            entDelta = 0.0
        case .normal:
            speed = 1.0
            noise = 1.0
            trace = 1.0
            stress = 0.5
            entDelta = 0.2
        case .rushed:
            speed = 1.42
            noise = 1.65 + normEntropy * 0.28
            trace = 1.50
            stress = 11.0 + normEntropy * 6.0
            entDelta = 2.2
        }

        let effectiveDuration = max(0.15, baseDuration / speed)
        return ActionRiskOutcome(
            effectiveDuration: effectiveDuration,
            speedMultiplier: speed,
            effectiveNoiseRadius: baseNoiseRadius * noise,
            traceTransferMultiplier: trace,
            stressDelta: stress,
            entropyDelta: entDelta
        )
    }

    public static func stepStress(current: Double, urgency: ActionUrgency, isBlackout: Bool, nearDanger: Bool, dt: Double) -> Double {
        guard dt > 0 else { return current }
        var rate = -4.5 // calm recovery baseline
        if urgency == .stealth { rate -= 3.5 }
        if urgency == .rushed { rate += 6.0 }
        if isBlackout { rate += 3.2 }
        if nearDanger { rate += 8.5 }
        return max(0.0, min(100.0, current + rate * dt))
    }
}
