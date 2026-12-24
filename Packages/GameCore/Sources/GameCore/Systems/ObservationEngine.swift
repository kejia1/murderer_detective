import Foundation

// MARK: - Universal Observation Filtering & Cognitive Distortion Engine (Map-Agnostic)

/// Subjectively filtered version of an objective `WorldFact` as perceived by one specific observer.
public struct ObservedFact: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let factId: String
    public let subjectLabel: String
    public let verbLabel: String
    public let roomLabel: String
    public let approxClockSec: Double
    public let confidence: Double    // 0.0 ... 1.0
    public let isBlurred: Bool
}

/// Pure function ensuring players never share a sterile omniscient feed: distance, darkness, occlusion, stress & entropy blur facts.
public enum ObservationEngine {
    public static func filterFact(
        _ fact: WorldFact,
        observerId: String,
        distance: Double,
        isOccluded: Bool,
        isDark: Bool,
        observerStress: Double,
        observerCredibility: Int,
        entropy: Double
    ) -> ObservedFact {
        var confidence = 1.0
        confidence -= min(0.45, max(0.0, (distance - 90.0) / 520.0))
        if isOccluded { confidence -= 0.24 }
        if isDark { confidence -= 0.18 }
        confidence -= max(0.0, min(0.22, observerStress / 450.0))
        confidence -= Double(max(0, FactEngine.maxCredibility - observerCredibility)) * 0.06
        confidence -= max(0.0, min(0.18, entropy / 560.0))
        confidence = max(0.12, min(1.0, confidence))

        let isBlurred = confidence < 0.62
        let subjectLabel: String
        if fact.subjectPlayerId == observerId || confidence >= 0.56 {
            subjectLabel = fact.subjectName
        } else {
            subjectLabel = "模糊身影"
        }

        let roomLabel: String = confidence >= 0.42 ? fact.roomName : "某处"
        let verbLabel: String
        switch fact.verb {
        case .tamperedTime: verbLabel = confidence >= 0.50 ? "篡改时间" : "摆弄机关"
        case .triggeredPower: verbLabel = confidence >= 0.45 ? "拉动电闸" : "制造异响"
        case .bloodTested: verbLabel = "验出假血"
        case .stickerRipped: verbLabel = "撕破伪造贴纸"
        case .killed: verbLabel = confidence >= 0.45 ? "下手灭口" : "剧烈冲突"
        case .snappedPhoto: verbLabel = "留下抓拍"
        case .accused: verbLabel = "当庭指控"
        case .wipedTrace: verbLabel = confidence >= 0.55 ? "擦拭痕迹" : "蹲下摸索"
        case .planted: verbLabel = confidence >= 0.60 ? "塞入物品" : "贴近他人"
        case .pickedUp: verbLabel = "拾起物品"
        case .dropped: verbLabel = "丢落物件"
        case .forged: verbLabel = "动手脚"
        case .rippedButton: verbLabel = "扯下线索"
        case .seenInRoom: verbLabel = "现身"
        }

        // Deterministic timestamp jitter proportional to uncertainty (no flaky random flicker!)
        let maxJitter = (1.0 - confidence) * 24.0
        let hash = stableHash("\(observerId)|\(fact.id)")
        let signedUnit = (Double(hash % 1001) / 500.0) - 1.0 // -1.0 ... 1.0
        let approxTime = fact.displayedClockSec + signedUnit * maxJitter

        return ObservedFact(
            id: "\(observerId)_\(fact.id)",
            factId: fact.id,
            subjectLabel: subjectLabel,
            verbLabel: verbLabel,
            roomLabel: roomLabel,
            approxClockSec: approxTime,
            confidence: confidence,
            isBlurred: isBlurred
        )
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
