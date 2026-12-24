import Foundation

// MARK: - Universal Action Scarcity & Focus Budget Engine (Map-Agnostic)

/// Uniform precision-action categories drawing from a single conserved focus/stamina pool.
public enum FocusCostKind: String, Codable, Sendable, Equatable {
    case inspectTrace
    case scrubTrace
    case forceInspect
    case plantOrForge
    case distraction
    case snapPhoto
    case relaySignal
    case lineageCompare
}

/// Pure resource-conservation engine creating real opportunity cost instead of free unlimited button spam.
public enum ScarcityEngine {
    public static let maxFocus: Double = 100.0
    public static let startingFocus: Double = 100.0

    public static func cost(for kind: FocusCostKind, entropy: Double = 10.0) -> Double {
        let base: Double
        switch kind {
        case .inspectTrace: base = 10.0
        case .scrubTrace: base = 14.0
        case .forceInspect: base = 24.0
        case .plantOrForge: base = 22.0
        case .distraction: base = 16.0
        case .snapPhoto: base = 18.0
        case .relaySignal: base = 8.0
        case .lineageCompare: base = 15.0
        }
        // High chaos slightly raises cognitive cost of precision work.
        let entropyFactor = 1.0 + max(0.0, min(0.28, entropy / 360.0))
        return (base * entropyFactor).rounded()
    }

    public static func canAfford(current: Double, kind: FocusCostKind, entropy: Double = 10.0) -> Bool {
        current >= cost(for: kind, entropy: entropy)
    }

    /// Returns the new focus balance if affordable, or nil when exhausted.
    public static func spend(current: Double, kind: FocusCostKind, entropy: Double = 10.0) -> Double? {
        let c = cost(for: kind, entropy: entropy)
        guard current >= c else { return nil }
        return max(0.0, current - c)
    }

    /// Passive regeneration governed by urgency stance and ambient tension.
    public static func stepRecovery(
        current: Double,
        urgency: ActionUrgency,
        isBlackout: Bool,
        dt: Double
    ) -> Double {
        guard dt > 0 else { return max(0.0, min(maxFocus, current)) }
        var rate: Double
        switch urgency {
        case .stealth: rate = 5.4   // quiet patience restores focus
        case .normal: rate = 3.2
        case .rushed: rate = 0.8    // frantic rushing starves focus
        }
        if isBlackout { rate *= 0.65 }
        return max(0.0, min(maxFocus, current + rate * dt))
    }

    /// Rewards sharp deduction (linking conflicts or exposing forgery) with conserved focus refund.
    public static func refundForDeduction(current: Double, amount: Double = 22.0) -> Double {
        max(0.0, min(maxFocus, current + amount))
    }
}
