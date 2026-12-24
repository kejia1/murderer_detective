import Foundation

// MARK: - Universal Match Entropy / Tension Pacing Engine (Map-Agnostic)

public enum EntropyPhase: String, Codable, Sendable, Equatable {
    case calm      // 0...24: probing & careful setup
    case tense     // 25...54: suspicion spreading
    case volatile  // 55...79: cracks everywhere, mistakes amplify
    case meltdown  // 80...100: full systemic chaos

    public var displayName: String {
        switch self {
        case .calm: return "暗流"
        case .tense: return "紧绷"
        case .volatile: return "动荡"
        case .meltdown: return "失控"
        }
    }

    public var icon: String {
        switch self {
        case .calm: return "🟦"
        case .tense: return "🟨"
        case .volatile: return "🟧"
        case .meltdown: return "🟥"
        }
    }
}

public enum EntropyEvent: Sendable, Equatable {
    case forgery
    case conflictDetected
    case kill
    case blackout
    case clockTamper
    case contractBreach
    case rushedAction
    case distraction
    case voteSplit
    case evidenceLinked
    case forgeryExposed
}

public struct EntropyModifiers: Sendable, Equatable {
    public let soundMultiplier: Double
    public let decalDecayMultiplier: Double
    public let cooldownMultiplier: Double
    public let suspicionGainMultiplier: Double
}

/// Pure scalar pacing system: player choices drive global entropy, which smoothly shifts system physics.
public enum EntropyEngine {
    public static func clampEntropy(_ value: Double) -> Double {
        max(0.0, min(100.0, value))
    }

    public static func phase(for entropy: Double) -> EntropyPhase {
        let e = clampEntropy(entropy)
        if e < 25 { return .calm }
        if e < 55 { return .tense }
        if e < 80 { return .volatile }
        return .meltdown
    }

    public static func applyEvent(_ event: EntropyEvent, to current: Double) -> Double {
        let delta: Double
        switch event {
        case .forgery: delta = 8.0
        case .conflictDetected: delta = 6.5
        case .kill: delta = 18.0
        case .blackout: delta = 12.0
        case .clockTamper: delta = 10.0
        case .contractBreach: delta = 14.0
        case .rushedAction: delta = 2.5
        case .distraction: delta = 3.5
        case .voteSplit: delta = 9.0
        case .evidenceLinked: delta = -7.0     // order restored by deduction
        case .forgeryExposed: delta = -5.5
        }
        return clampEntropy(current + delta)
    }

    public static func passiveStep(current: Double, dt: Double) -> Double {
        guard dt > 0 else { return clampEntropy(current) }
        // Gentle cooling toward a slight baseline of 10 so matches breathe between peaks.
        let target = 10.0
        let rate = current > target ? 0.55 : 0.12
        let next = current + (current > target ? -rate * dt : rate * dt)
        return clampEntropy(next)
    }

    public static func modifiers(for entropy: Double) -> EntropyModifiers {
        let t = clampEntropy(entropy) / 100.0 // 0.0 ... 1.0
        return EntropyModifiers(
            soundMultiplier: 1.0 + t * 0.35,         // chaos amplifies panic noise
            decalDecayMultiplier: 1.0 - t * 0.30,    // chaos keeps scenes messier longer
            cooldownMultiplier: 1.0 - t * 0.22,      // late-game speeds up
            suspicionGainMultiplier: 1.0 + t * 0.38  // accusations hit harder in panic
        )
    }
}
