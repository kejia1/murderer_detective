import Foundation

public struct ScenarioValidationIssue: Sendable, Equatable, CustomStringConvertible {
    public let code: String
    public let message: String

    public var description: String { "[\(code)] \(message)" }
}

public enum ScenarioValidator {
    public static func validate(_ pack: ScenarioPack) -> [ScenarioValidationIssue] {
        var issues: [ScenarioValidationIssue] = []

        let roomIDs = Set(pack.map.rooms.map(\.id))
        let roleIDs = Set(pack.meta.roles.map(\.id))
        let itemIDs = Set(pack.meta.items.map(\.id))
        let containerIDs = Set(pack.map.containers.map(\.id))
        let fixtureIDs = Set(pack.map.fixtures.map(\.id))

        func checkUnique(_ values: [String], kind: String) {
            var seen = Set<String>()
            for v in values {
                if !seen.insert(v).inserted {
                    issues.append(.init(code: "DUP_ID", message: "重复的\(kind) ID: \(v)"))
                }
            }
        }

        checkUnique(pack.map.rooms.map(\.id), kind: "房间")
        checkUnique(pack.map.doors.map(\.id), kind: "门")
        checkUnique(pack.map.containers.map(\.id), kind: "容器")
        checkUnique(pack.map.fixtures.map(\.id), kind: "机关/家具")
        checkUnique(pack.meta.roles.map(\.id), kind: "角色")
        checkUnique(pack.meta.items.map(\.id), kind: "证物")
        checkUnique(pack.events.map(\.id), kind: "事件")

        if !roomIDs.contains(pack.meta.victim.roomId) {
            issues.append(.init(code: "BAD_REF", message: "受害者所在房间不存在: \(pack.meta.victim.roomId)"))
        }

        // Doors reference valid rooms + graph connectivity check
        var adjacency: [String: Set<String>] = [:]
        for r in roomIDs { adjacency[r] = [] }
        for d in pack.map.doors {
            if !roomIDs.contains(d.roomA) || !roomIDs.contains(d.roomB) {
                issues.append(.init(code: "BAD_DOOR", message: "门 \(d.id) 引用了不存在的房间"))
            } else {
                adjacency[d.roomA, default: []].insert(d.roomB)
                adjacency[d.roomB, default: []].insert(d.roomA)
            }
        }
        if let start = pack.map.rooms.first?.id {
            var visited = Set<String>([start])
            var queue: [String] = [start]
            while !queue.isEmpty {
                let current = queue.removeFirst()
                for next in adjacency[current, default: []] where !visited.contains(next) {
                    visited.insert(next)
                    queue.append(next)
                }
            }
            for r in roomIDs where !visited.contains(r) {
                issues.append(.init(code: "UNREACHABLE_ROOM", message: "房间不可达: \(r)"))
            }
        }

        // Containers & Fixtures
        for c in pack.map.containers where !roomIDs.contains(c.roomId) {
            issues.append(.init(code: "BAD_REF", message: "容器 \(c.id) 引用了不存在的房间 \(c.roomId)"))
        }
        for f in pack.map.fixtures where !roomIDs.contains(f.roomId) {
            issues.append(.init(code: "BAD_REF", message: "机关 \(f.id) 引用了不存在的房间 \(f.roomId)"))
        }

        // Items
        for item in pack.meta.items {
            switch item.initialLocation {
            case .floor(let roomId, _, _):
                if !roomIDs.contains(roomId) {
                    issues.append(.init(code: "BAD_ITEM_LOC", message: "道具 \(item.id) 初始房间不存在: \(roomId)"))
                }
            case .container(let cid):
                if !containerIDs.contains(cid) {
                    issues.append(.init(code: "BAD_ITEM_LOC", message: "道具 \(item.id) 初始容器不存在: \(cid)"))
                }
            case .playerRole(let rid):
                if !roleIDs.contains(rid) {
                    issues.append(.init(code: "BAD_ITEM_LOC", message: "道具 \(item.id) 初始角色不存在: \(rid)"))
                }
            }
            if let owner = item.trueOwnerId, !roleIDs.contains(owner) {
                issues.append(.init(code: "BAD_REF", message: "道具 \(item.id) 的 trueOwnerId 不存在: \(owner)"))
            }
        }

        // Roles & Objectives
        for role in pack.meta.roles {
            if !roomIDs.contains(role.spawnRoomId) {
                issues.append(.init(code: "BAD_REF", message: "角色 \(role.id) 出生房间不存在: \(role.spawnRoomId)"))
            }
            for itemId in role.startingItemIds where !itemIDs.contains(itemId) {
                issues.append(.init(code: "BAD_REF", message: "角色 \(role.id) 初始物品不存在: \(itemId)"))
            }
            for conflictId in role.conflictWith where !roleIDs.contains(conflictId) {
                issues.append(.init(code: "BAD_REF", message: "角色 \(role.id) 冲突对象不存在: \(conflictId)"))
            }
            let obj = role.secretObjective
            if let itemId = obj.targetItemId, !itemIDs.contains(itemId) {
                issues.append(.init(code: "BAD_OBJ", message: "任务 \(obj.id) 目标道具不存在: \(itemId)"))
            }
            if let fid = obj.targetFixtureId, !fixtureIDs.contains(fid) {
                issues.append(.init(code: "BAD_OBJ", message: "任务 \(obj.id) 目标机关不存在: \(fid)"))
            }
            if let cid = obj.targetContainerId, !containerIDs.contains(cid) {
                issues.append(.init(code: "BAD_OBJ", message: "任务 \(obj.id) 目标容器不存在: \(cid)"))
            }
        }

        if let pool = pack.meta.randomTaskPool {
            checkUnique(pool.map(\.id), kind: "随机任务")
            for task in pool {
                if let itemId = task.targetItemId, !itemIDs.contains(itemId) {
                    issues.append(.init(code: "BAD_TASK", message: "随机任务 \(task.id) 目标道具不存在: \(itemId)"))
                }
                if let fid = task.targetFixtureId, !fixtureIDs.contains(fid) {
                    issues.append(.init(code: "BAD_TASK", message: "随机任务 \(task.id) 目标机关不存在: \(fid)"))
                }
                if let cid = task.targetContainerId, !containerIDs.contains(cid) {
                    issues.append(.init(code: "BAD_TASK", message: "随机任务 \(task.id) 目标容器不存在: \(cid)"))
                }
            }
        }

        // Endings must cover all 3 winner categories
        let winners = Set(pack.meta.endings.map(\.winner))
        for required in ["killer", "innocents", "nobody"] where !winners.contains(required) {
            issues.append(.init(code: "MISSING_ENDING", message: "缺少结局阵营: \(required)"))
        }

        return issues
    }
}
