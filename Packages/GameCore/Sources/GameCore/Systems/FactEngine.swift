import Foundation

// MARK: - Universal 4D Fact & Conflict Engine (Subject × Action/Item × Place × Time)

public enum FactVerb: String, Codable, Sendable, Equatable {
    case seenInRoom
    case pickedUp
    case dropped
    case planted
    case tamperedTime
    case triggeredPower
    case wipedTrace
    case forged
    case bloodTested
    case stickerRipped
    case killed
    case rippedButton
    case snappedPhoto
    case accused
}

public struct WorldFact: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let subjectPlayerId: String
    public let subjectName: String
    public let verb: FactVerb
    public let itemId: String?
    public let itemName: String?
    public let roomId: String
    public let roomName: String
    public let displayedClockSec: Double
    public let realClockSec: Double
    public let tags: Set<String>
    public let isForged: Bool
    public let isPublic: Bool

    public init(
        id: String,
        subjectPlayerId: String,
        subjectName: String,
        verb: FactVerb,
        itemId: String? = nil,
        itemName: String? = nil,
        roomId: String,
        roomName: String,
        displayedClockSec: Double,
        realClockSec: Double,
        tags: Set<String> = [],
        isForged: Bool = false,
        isPublic: Bool = false
    ) {
        self.id = id
        self.subjectPlayerId = subjectPlayerId
        self.subjectName = subjectName
        self.verb = verb
        self.itemId = itemId
        self.itemName = itemName
        self.roomId = roomId
        self.roomName = roomName
        self.displayedClockSec = displayedClockSec
        self.realClockSec = realClockSec
        self.tags = tags
        self.isForged = isForged
        self.isPublic = isPublic
    }
}

public enum ConflictKind: String, Codable, Sendable, Equatable {
    case spatial        // Same person in two non-adjacent rooms within an impossible time window
    case ownership      // Item belongs to A yet was handled/held/planted by B
    case temporal       // Displayed clock timestamp disagrees sharply with true match timeline
    case physical       // Trace/forgery contradicts innocence or matches active stain
    case corroboration  // Two independent facts lock onto the same person/item/room

    public var badgeTitle: String {
        switch self {
        case .spatial: return "空间冲突"
        case .ownership: return "流转实锤"
        case .temporal: return "时间线冲突"
        case .physical: return "物理矛盾"
        case .corroboration: return "闭环实锤"
        }
    }
}

public struct FactConflict: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let kind: ConflictKind
    public let title: String
    public let detail: String
    public let refAId: String
    public let refBId: String
    public let implicatedPlayerIds: [String]
    public let suspicionBoost: Int
    public let isContradiction: Bool

    public init(
        id: String,
        kind: ConflictKind,
        title: String,
        detail: String,
        refAId: String,
        refBId: String,
        implicatedPlayerIds: [String],
        suspicionBoost: Int,
        isContradiction: Bool
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.detail = detail
        self.refAId = refAId
        self.refBId = refBId
        self.implicatedPlayerIds = implicatedPlayerIds
        self.suspicionBoost = suspicionBoost
        self.isContradiction = isContradiction
    }
}

/// Pure, map-agnostic deduction graph evaluating facts and roundtable evidence pairs on ANY scenario.
public enum FactEngine {
    public static let maxCredibility: Int = 3

    /// Universal credibility multiplier applied to accusation & objection weight.
    public static func credibilityWeight(for credibility: Int) -> Double {
        switch max(0, min(maxCredibility, credibility)) {
        case 3: return 1.0
        case 2: return 0.78
        case 1: return 0.55
        default: return 0.35
        }
    }

    public static func buildRoomAdjacency(doors: [DoorDef]) -> [String: Set<String>] {
        var graph: [String: Set<String>] = [:]
        for d in doors {
            graph[d.roomA, default: []].insert(d.roomB)
            graph[d.roomB, default: []].insert(d.roomA)
        }
        return graph
    }

    public static func areAdjacentOrSame(roomA: String, roomB: String, adjacency: [String: Set<String>]) -> Bool {
        if roomA == roomB { return true }
        return adjacency[roomA]?.contains(roomB) == true
    }

    /// Analyze public/visible facts for universal contradictions & corroborations across any map topology.
    public static func analyzePublicConflicts(
        facts: [WorldFact],
        doors: [DoorDef],
        clockOffsetSec: Double,
        maxResults: Int = 8
    ) -> [FactConflict] {
        let publicFacts = facts.filter(\.isPublic)
        guard publicFacts.count >= 2 else { return [] }
        let adjacency = buildRoomAdjacency(doors: doors)
        var results: [FactConflict] = []
        var seenPairs: Set<String> = []

        for i in 0..<publicFacts.count {
            for j in (i + 1)..<publicFacts.count {
                let a = publicFacts[i]
                let b = publicFacts[j]
                if let conflict = compareFacts(a, b, adjacency: adjacency, clockOffsetSec: clockOffsetSec) {
                    let key = [a.id, b.id].sorted().joined(separator: "|") + "|" + conflict.kind.rawValue
                    if !seenPairs.contains(key) {
                        seenPairs.insert(key)
                        results.append(conflict)
                    }
                }
                if results.count >= maxResults { return results }
            }
        }
        return results
    }

    /// Evaluate two facts directly; order-independent.
    public static func compareFacts(
        _ a: WorldFact,
        _ b: WorldFact,
        adjacency: [String: Set<String>],
        clockOffsetSec: Double
    ) -> FactConflict? {
        // 1. Temporal contradiction: time was tampered & record timestamp diverges noticeably
        if abs(clockOffsetSec) >= 60.0 {
            let driftA = abs(a.displayedClockSec - a.realClockSec)
            let driftB = abs(b.displayedClockSec - b.realClockSec)
            if (driftA >= 60.0 || driftB >= 60.0) && (a.verb == .tamperedTime || b.verb == .tamperedTime) {
                let other = a.verb == .tamperedTime ? b : a
                let tamperer = a.verb == .tamperedTime ? a : b
                return FactConflict(
                    id: "temp_\(a.id)_\(b.id)",
                    kind: .temporal,
                    title: "⏱ 时间线冲突！",
                    detail: "\(tamperer.subjectName) 曾篡改时间，与 \(other.subjectName) 在「\(other.roomName)」的记录产生偏差！",
                    refAId: a.id,
                    refBId: b.id,
                    implicatedPlayerIds: Array(Set([tamperer.subjectPlayerId])),
                    suspicionBoost: 24,
                    isContradiction: true
                )
            }
        }

        // 2. Spatial impossibility: same subject recorded in non-adjacent rooms within 10s
        if a.subjectPlayerId == b.subjectPlayerId &&
            !areAdjacentOrSame(roomA: a.roomId, roomB: b.roomId, adjacency: adjacency) &&
            abs(a.realClockSec - b.realClockSec) <= 10.0 &&
            a.roomId != "unknown" && b.roomId != "unknown" {
            return FactConflict(
                id: "spat_\(a.id)_\(b.id)",
                kind: .spatial,
                title: "🚪 空间冲突！",
                detail: "\(a.subjectName) 几乎同时出现在不相连的「\(a.roomName)」和「\(b.roomName)」！",
                refAId: a.id,
                refBId: b.id,
                implicatedPlayerIds: [a.subjectPlayerId],
                suspicionBoost: 26,
                isContradiction: true
            )
        }

        // 3. Physical / Forgery contradiction
        if a.isForged != b.isForged,
           let ia = a.itemId, ia == b.itemId {
            let forger = a.isForged ? a : b
            return FactConflict(
                id: "phys_\(a.id)_\(b.id)",
                kind: .physical,
                title: "🧪 造假破绽！",
                detail: "围绕「\(forger.itemName ?? "证物")」出现真伪矛盾，\(forger.subjectName) 涉嫌动过手脚！",
                refAId: a.id,
                refBId: b.id,
                implicatedPlayerIds: [forger.subjectPlayerId],
                suspicionBoost: 28,
                isContradiction: true
            )
        }

        // 4. Ownership chain: same item moved between different actors
        if let ia = a.itemId, ia == b.itemId, a.subjectPlayerId != b.subjectPlayerId,
           (a.verb == .planted || b.verb == .planted || a.verb == .pickedUp || b.verb == .pickedUp) {
            return FactConflict(
                id: "own_\(a.id)_\(b.id)",
                kind: .ownership,
                title: "📦 流转实锤！",
                detail: "「\(a.itemName ?? "证物")」在 \(a.subjectName) 与 \(b.subjectName) 之间发生异常转手！",
                refAId: a.id,
                refBId: b.id,
                implicatedPlayerIds: [a.subjectPlayerId, b.subjectPlayerId],
                suspicionBoost: 20,
                isContradiction: false
            )
        }

        return nil
    }

    /// Instant universal linker when a player drags TWO presented evidence cards together on the roundtable mat.
    public static func evaluatePresentedPair(
        evA: PresentedEvidence,
        evB: PresentedEvidence,
        items: [String: EvidenceItem],
        players: [String: PlayerState],
        clockOffsetSec: Double
    ) -> FactConflict? {
        guard evA.id != evB.id else { return nil }
        let sharedLinked = Array(Set(evA.linkedPlayerIds).intersection(Set(evB.linkedPlayerIds)))
        let sharedTargets: [String] = {
            if let ta = evA.targetPlayerId, let tb = evB.targetPlayerId, ta == tb { return [ta] }
            return sharedLinked
        }()

        // Case 1: One was exposed as forged/fake -> direct contradiction bonus!
        let aFake = (evA.inspectionState == "fakeBlood" || evA.inspectionState == "forgedPhoto")
        let bFake = (evB.inspectionState == "fakeBlood" || evB.inspectionState == "forgedPhoto")
        if aFake != bFake {
            let fakeEv = aFake ? evA : evB
            let realEv = aFake ? evB : evA
            let presenterName = players[fakeEv.presenterId]?.displayName ?? "对方"
            return FactConflict(
                id: "pair_fake_\(evA.id)_\(evB.id)",
                kind: .physical,
                title: "💥 当庭打脸！",
                detail: "「\(realEv.itemName)」直接拆穿了 \(presenterName) 甩出的伪造证物「\(fakeEv.itemName)」！",
                refAId: evA.id,
                refBId: evB.id,
                implicatedPlayerIds: [fakeEv.presenterId],
                suspicionBoost: 30,
                isContradiction: true
            )
        }

        // Case 2: Polaroid room contradiction against same suspect (spatial / temporal!)
        if evA.isPolaroid && evB.isPolaroid,
           let tid = sharedTargets.first,
           let rA = evA.displayRoomName, let rB = evB.displayRoomName, rA != rB {
            let name = players[tid]?.displayName ?? "嫌疑人"
            let isTemporal = abs(clockOffsetSec) >= 60.0
            return FactConflict(
                id: "pair_pol_\(evA.id)_\(evB.id)",
                kind: isTemporal ? .temporal : .spatial,
                title: isTemporal ? "⏱ 时间线矛盾！" : "🚪 空间矛盾！",
                detail: "两张抓拍显示 \(name) 同时在「\(rA)」与「\(rB)」\(isTemporal ? "（挂钟疑似被篡改！）" : "！")",
                refAId: evA.id,
                refBId: evB.id,
                implicatedPlayerIds: [tid],
                suspicionBoost: 32,
                isContradiction: true
            )
        }

        // Case 3: Physical evidence + Polaroid / Button clue / Second linked item pointing to same suspect -> Closed Loop!
        if let tid = sharedTargets.first {
            let name = players[tid]?.displayName ?? "嫌疑人"
            let hasButton = evA.tags.contains("buttonClue") || evB.tags.contains("buttonClue")
            let hasWeapon = evA.tags.contains("bloody") || evB.tags.contains("bloody") ||
                items[evA.itemId]?.tags.contains("murderWeapon") == true ||
                items[evB.itemId]?.tags.contains("murderWeapon") == true
            let boost = (hasButton || hasWeapon) ? 34 : 26
            return FactConflict(
                id: "pair_loop_\(evA.id)_\(evB.id)",
                kind: .corroboration,
                title: "🔗 铁证闭环！",
                detail: "「\(evA.itemName)」×「\(evB.itemName)」双线死锁 \(name)！",
                refAId: evA.id,
                refBId: evB.id,
                implicatedPlayerIds: [tid],
                suspicionBoost: boost,
                isContradiction: false
            )
        }

        // Case 4: Same item referenced by a Polaroid/evidence twice (transfer chain)
        if evA.presenterId != evB.presenterId && evA.itemId == evB.itemId {
            return FactConflict(
                id: "pair_chain_\(evA.id)_\(evB.id)",
                kind: .ownership,
                title: "📦 流转闭环！",
                detail: "「\(evA.itemName)」被两方相继亮出，请核查是谁转移了它！",
                refAId: evA.id,
                refBId: evB.id,
                implicatedPlayerIds: [evA.presenterId, evB.presenterId],
                suspicionBoost: 18,
                isContradiction: false
            )
        }

        return nil
    }
}
