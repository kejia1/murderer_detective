import Foundation

// MARK: - Universal Spatiotemporal Reachability Solver (Map-Agnostic)

/// Represents a physical room-to-room transition inferred from consecutive facts.
public struct TransitCheck: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let playerId: String
    public let fromRoomId: String
    public let toRoomId: String
    public let elapsedSec: Double
    public let requiredSec: Double
    public let isImpossible: Bool
}

/// Computes shortest walkable travel times across any map's room-door graph
/// to detect physically impossible alibis/transits without any hardcoded room rules.
public enum SpatiotemporalEngine {
    public static let defaultMoveSpeed: Double = 148.0
    public static let lockedDoorPenaltySec: Double = 14.0

    private struct DijkstraResult {
        let costs: [String: Double]
        let firstDoor: [String: DoorDef]
    }

    private static func computeShortestPaths(
        from roomA: String,
        to targetRoom: String?,
        map: MapDef,
        lockedDoorIds: Set<String>,
        moveSpeed: Double
    ) -> DijkstraResult? {
        let speed = max(40.0, moveSpeed)
        let ts = map.tileSize
        var roomCenters: [String: Point2D] = [:]
        for r in map.rooms {
            let rect = r.worldRect(tileSize: ts)
            roomCenters[r.id] = Point2D(x: (rect.minX + rect.maxX) * 0.5, y: (rect.minY + rect.maxY) * 0.5)
        }
        guard roomCenters[roomA] != nil else { return nil }
        if let targetRoom, roomCenters[targetRoom] == nil { return nil }

        // Build weighted adjacency list using actual doorway coordinates (centerA -> door -> centerB).
        var adj: [String: [(neighbor: String, costSec: Double, door: DoorDef)]] = [:]
        for d in map.doors {
            guard let cA = roomCenters[d.roomA], let cB = roomCenters[d.roomB] else { continue }
            let dPt = Point2D(x: d.x, y: d.y)
            let dist = cA.distance(to: dPt) + dPt.distance(to: cB)
            let baseSec = max(0.8, (dist * 0.72) / speed) // 0.72 accounts for cutting near walls rather than room center
            let penalty = lockedDoorIds.contains(d.id) ? lockedDoorPenaltySec : 0.0
            let total = baseSec + penalty
            adj[d.roomA, default: []].append((d.roomB, total, d))
            adj[d.roomB, default: []].append((d.roomA, total, d))
        }

        // Dijkstra shortest path over the room graph
        var best: [String: Double] = [roomA: 0.0]
        var firstDoor: [String: DoorDef] = [:]
        var visited = Set<String>()
        while true {
            guard let current = best
                .filter({ !visited.contains($0.key) })
                .min(by: { $0.value < $1.value }) else {
                break
            }
            if let targetRoom, current.key == targetRoom {
                return DijkstraResult(costs: best, firstDoor: firstDoor)
            }
            visited.insert(current.key)
            for edge in adj[current.key] ?? [] where !visited.contains(edge.neighbor) {
                let cand = current.value + edge.costSec
                if cand < (best[edge.neighbor] ?? Double.infinity) {
                    best[edge.neighbor] = cand
                    firstDoor[edge.neighbor] = (current.key == roomA) ? edge.door : (firstDoor[current.key] ?? edge.door)
                }
            }
        }
        return DijkstraResult(costs: best, firstDoor: firstDoor)
    }

    /// Shortest estimated travel time in seconds between two room IDs on any `MapDef`.
    public static func minTravelSeconds(
        from roomA: String,
        to roomB: String,
        map: MapDef,
        lockedDoorIds: Set<String> = [],
        moveSpeed: Double = defaultMoveSpeed
    ) -> Double? {
        if roomA == roomB { return 0.0 }
        return computeShortestPaths(from: roomA, to: roomB, map: map, lockedDoorIds: lockedDoorIds, moveSpeed: moveSpeed)?.costs[roomB]
    }

    /// Returns the first doorway along the minimum-time path from `fromRoom` to `toRoom`,
    /// naturally routing around locked doors whenever an unlocked detour is faster.
    public static func nextDoorToward(
        fromRoom: String,
        toRoom: String,
        map: MapDef,
        lockedDoorIds: Set<String> = [],
        moveSpeed: Double = defaultMoveSpeed
    ) -> DoorDef? {
        guard fromRoom != toRoom else { return nil }
        return computeShortestPaths(from: fromRoom, to: toRoom, map: map, lockedDoorIds: lockedDoorIds, moveSpeed: moveSpeed)?.firstDoor[toRoom]
    }

    /// Scans chronological facts per actor and flags physically impossible room-to-room transits.
    public static func evaluateTransits(
        facts: [WorldFact],
        map: MapDef,
        lockedDoorIds: Set<String> = [],
        moveSpeed: Double = defaultMoveSpeed,
        toleranceSec: Double = 1.6
    ) -> [TransitCheck] {
        var byActor: [String: [WorldFact]] = [:]
        for f in facts where f.roomId != "unknown" && !f.isForged {
            byActor[f.subjectPlayerId, default: []].append(f)
        }
        var checks: [TransitCheck] = []
        for (pid, list) in byActor {
            let sorted = list.sorted { $0.realClockSec < $1.realClockSec }
            guard sorted.count >= 2 else { continue }
            for i in 0..<(sorted.count - 1) {
                let a = sorted[i]
                let b = sorted[i + 1]
                guard a.roomId != b.roomId else { continue }
                let elapsed = max(0.0, b.realClockSec - a.realClockSec)
                guard let req = minTravelSeconds(
                    from: a.roomId,
                    to: b.roomId,
                    map: map,
                    lockedDoorIds: lockedDoorIds,
                    moveSpeed: moveSpeed
                ) else { continue }
                let impossible = (elapsed + toleranceSec) < req
                checks.append(TransitCheck(
                    id: "tr_\(a.id)_\(b.id)",
                    playerId: pid,
                    fromRoomId: a.roomId,
                    toRoomId: b.roomId,
                    elapsedSec: elapsed,
                    requiredSec: req,
                    isImpossible: impossible
                ))
            }
        }
        return checks
    }

    /// Converts impossible transits into universal `FactConflict` records for courtroom reckoning.
    public static func impossibleTransitConflicts(
        facts: [WorldFact],
        map: MapDef,
        lockedDoorIds: Set<String> = [],
        moveSpeed: Double = defaultMoveSpeed
    ) -> [FactConflict] {
        let checks = evaluateTransits(
            facts: facts,
            map: map,
            lockedDoorIds: lockedDoorIds,
            moveSpeed: moveSpeed
        )
        return checks.filter(\.isImpossible).prefix(6).map { tc in
            FactConflict(
                id: "st_\(tc.id)",
                kind: .spatial,
                title: "⚡️ 通行时间不可能！",
                detail: "两地最短通行约需 \(Int(tc.requiredSec.rounded()))s，但记录间隔仅 \(Int(tc.elapsedSec.rounded()))s！",
                refAId: tc.fromRoomId,
                refBId: tc.toRoomId,
                implicatedPlayerIds: [tc.playerId],
                suspicionBoost: 28,
                isContradiction: true
            )
        }
    }
}
