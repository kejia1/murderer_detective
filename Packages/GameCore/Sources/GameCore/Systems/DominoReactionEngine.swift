import Foundation

// MARK: - Universal Tag-Driven Domino Reaction Engine (Map-Agnostic)

/// Emergent systemic chain reactions fired solely by combinations of abstract state tags.
public enum ReactionKind: String, Codable, Sendable, Equatable {
    case slipAndSpill       // dark + rushed + slick/wet residue -> loud slip + fresh trace + stress
    case doorLatchDamaged   // locked door + high stress/entropy/rushed -> slam + latch weakened
    case residueAmplified   // powdery/sooty/oily medium + contact -> amplified spread
    case smokeAlarmAlert    // soot + crowded -> audible alarm ripple + entropy bump
    case panicContagion     // high stress + crowded -> stress spills into room atmosphere
}

public struct DominoTrigger: Codable, Sendable, Equatable {
    public let kind: ReactionKind
    public let soundRadius: Double
    public let soundLabel: String
    public let colorHex: String
    public let entropyDelta: Double
    public let stressDelta: Double
    public let traceKind: String?
    public let traceIntensity: Double
    public let damagesDoor: Bool
}

/// Pure rule table turning overlapping actor/environment/target state tags into emergent chain reactions.
public enum DominoReactionEngine {
    public static func evaluate(
        actorTags: Set<String>,
        environmentTags: Set<String>,
        targetTags: Set<String> = [],
        urgency: ActionUrgency,
        stress: Double,
        entropy: Double
    ) -> [DominoTrigger] {
        var triggers: [DominoTrigger] = []
        let isDark = environmentTags.contains("dark")
        let isCrowded = environmentTags.contains("crowded")
        let hasSlick = actorTags.contains("oil") || actorTags.contains("blood") || targetTags.contains("oil") || targetTags.contains("blood")
        let hasPowderOrSoot = actorTags.contains("soot") || actorTags.contains("powder") || targetTags.contains("soot") || targetTags.contains("powder")
        let isLockedDoor = targetTags.contains("lockedDoor")

        // 1. Dark + rushed + slick residue => slip & spill!
        if isDark && urgency == .rushed && hasSlick {
            triggers.append(DominoTrigger(
                kind: .slipAndSpill,
                soundRadius: 215,
                soundLabel: "扑通!",
                colorHex: "#FF5252",
                entropyDelta: 4.5,
                stressDelta: 12.0,
                traceKind: actorTags.contains("oil") ? "oil" : "blood",
                traceIntensity: 0.72,
                damagesDoor: false
            ))
        }

        // 2. Locked door + panicked/rushed/high-entropy interaction => latch weakened + big slam!
        if isLockedDoor && (urgency == .rushed || stress >= 60 || entropy >= 70) {
            triggers.append(DominoTrigger(
                kind: .doorLatchDamaged,
                soundRadius: 230,
                soundLabel: "砰咔!",
                colorHex: "#FFAB40",
                entropyDelta: 5.0,
                stressDelta: 6.0,
                traceKind: nil,
                traceIntensity: 0.0,
                damagesDoor: true
            ))
        }

        // 3. Dry soot/powder + active contact => amplified residue bloom
        if hasPowderOrSoot && environmentTags.contains("contact") {
            triggers.append(DominoTrigger(
                kind: .residueAmplified,
                soundRadius: 95,
                soundLabel: "噗",
                colorHex: "#B0BEC5",
                entropyDelta: 1.5,
                stressDelta: 2.0,
                traceKind: actorTags.contains("powder") || targetTags.contains("powder") ? "powder" : "soot",
                traceIntensity: 0.60,
                damagesDoor: false
            ))
        }

        // 4. Soot + crowded => smoke notice alert!
        if actorTags.contains("soot") && isCrowded {
            triggers.append(DominoTrigger(
                kind: .smokeAlarmAlert,
                soundRadius: 190,
                soundLabel: "咳咳!",
                colorHex: "#FFD54F",
                entropyDelta: 4.0,
                stressDelta: 5.0,
                traceKind: nil,
                traceIntensity: 0.0,
                damagesDoor: false
            ))
        }

        // 5. High stress + crowded => panic contagion
        if stress >= 72 && isCrowded {
            triggers.append(DominoTrigger(
                kind: .panicContagion,
                soundRadius: 150,
                soundLabel: "骚动!",
                colorHex: "#EA80FC",
                entropyDelta: 3.5,
                stressDelta: 4.0,
                traceKind: nil,
                traceIntensity: 0.0,
                damagesDoor: false
            ))
        }

        return triggers
    }
}
