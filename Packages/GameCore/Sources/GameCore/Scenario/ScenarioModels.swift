import Foundation

public enum ShoeType: String, Codable, Sendable, CaseIterable {
    case none
    case boot
    case heel
    case slipper

    public var displayName: String {
        switch self {
        case .none: return "无"
        case .boot: return "方头靴"
        case .heel: return "高跟鞋"
        case .slipper: return "软底鞋"
        }
    }
}

public enum VisualStain: String, Codable, Sendable, CaseIterable, Hashable {
    case bloodSleeve
    case sootSmoke
    case whitePowder
    case wineSplash
    case crookedHat
    case bandAid
    case clownNose
    case syrupHand
    case inkSmudge

    public var displayName: String {
        switch self {
        case .bloodSleeve: return "袖口血点"
        case .sootSmoke: return "烟灰黑气"
        case .whitePowder: return "白色药粉"
        case .wineSplash: return "红酒渍"
        case .crookedHat: return "帽子歪斜"
        case .bandAid: return "创可贴"
        case .clownNose: return "小丑红鼻"
        case .syrupHand: return "糖浆粘手"
        case .inkSmudge: return "墨水蹭脸"
        }
    }
}

public enum ObjectiveKind: String, Codable, Sendable, Equatable {
    case deliverItemToFixture
    case stashItemInContainer
    case burnItem
    case plantItemElsewhere
    case wipeAnyDecal
    case tamperClock
    case swapShoes
    case triggerBlackout
}

public struct SecretObjectiveDef: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let title: String
    public let description: String
    public let kind: ObjectiveKind
    public let targetItemId: String?
    public let targetFixtureId: String?
    public let targetContainerId: String?
    public let rewardPoints: Int
    public let looksSuspiciousBecause: String?

    public init(
        id: String,
        title: String,
        description: String,
        kind: ObjectiveKind,
        targetItemId: String? = nil,
        targetFixtureId: String? = nil,
        targetContainerId: String? = nil,
        rewardPoints: Int = 40,
        looksSuspiciousBecause: String? = nil
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.kind = kind
        self.targetItemId = targetItemId
        self.targetFixtureId = targetFixtureId
        self.targetContainerId = targetContainerId
        self.rewardPoints = rewardPoints
        self.looksSuspiciousBecause = looksSuspiciousBecause
    }
}

public struct VictimDef: Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let title: String
    public let roomId: String
    public let x: Double
    public let y: Double
    public let causeSummary: String
}

public struct RoleDef: Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let title: String
    public let colorHex: String
    public let accentHex: String
    public let shoeType: ShoeType
    public let spawnRoomId: String
    public let spawnX: Double
    public let spawnY: Double
    public let motive: String
    public let secretObjective: SecretObjectiveDef
    public let conflictWith: [String]
    public let startingItemIds: [String]
    public let startingStains: [VisualStain]
}

public enum InitialItemLocationDef: Codable, Sendable {
    case floor(roomId: String, x: Double, y: Double)
    case container(containerId: String)
    case playerRole(roleId: String)

    enum CodingKeys: String, CodingKey {
        case type, roomId, x, y, containerId, roleId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let type = try c.decode(String.self, forKey: .type)
        switch type {
        case "floor":
            self = .floor(
                roomId: try c.decode(String.self, forKey: .roomId),
                x: try c.decode(Double.self, forKey: .x),
                y: try c.decode(Double.self, forKey: .y)
            )
        case "container":
            self = .container(containerId: try c.decode(String.self, forKey: .containerId))
        case "playerRole":
            self = .playerRole(roleId: try c.decode(String.self, forKey: .roleId))
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "Unknown location type: \(type)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .floor(let roomId, let x, let y):
            try c.encode("floor", forKey: .type)
            try c.encode(roomId, forKey: .roomId)
            try c.encode(x, forKey: .x)
            try c.encode(y, forKey: .y)
        case .container(let containerId):
            try c.encode("container", forKey: .type)
            try c.encode(containerId, forKey: .containerId)
        case .playerRole(let roleId):
            try c.encode("playerRole", forKey: .type)
            try c.encode(roleId, forKey: .roleId)
        }
    }
}

public enum ItemCapability: String, Codable, Sendable, CaseIterable, Hashable {
    case lethal
    case flammable
    case bloody
    case incriminating
    case fakeBloodSource
    case buttonClue
    case stolenCandidate
}

public struct ItemDef: Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let description: String
    public let kind: String
    public let initialLocation: InitialItemLocationDef
    public let tags: [String]
    public let trueOwnerId: String?
    public let colorHex: String
    public let capabilities: [ItemCapability]?

    public var effectiveCapabilities: Set<ItemCapability> {
        var result = Set(capabilities ?? [])
        if kind == "weapon" || tags.contains("sharp") || tags.contains("murderWeapon") { result.insert(.lethal) }
        if tags.contains("flammable") { result.insert(.flammable) }
        if tags.contains("bloody") { result.insert(.bloody) }
        if tags.contains("incriminating") { result.insert(.incriminating) }
        if tags.contains("fakeBlood") { result.insert(.fakeBloodSource) }
        if tags.contains("buttonClue") { result.insert(.buttonClue) }
        if tags.contains("stolenCandidate") { result.insert(.stolenCandidate) }
        return result
    }

    public func hasCapability(_ cap: ItemCapability) -> Bool {
        effectiveCapabilities.contains(cap)
    }
}

public struct InitialDecalDef: Codable, Sendable {
    public let x: Double
    public let y: Double
    public let colorHex: String
    public let shoeType: ShoeType
    public let kind: String
}

public struct EndingDef: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let title: String
    public let winner: String // "killer", "innocents", "nobody"
    public let description: String
}

public struct ScenarioMeta: Codable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let minPlayers: Int
    public let maxPlayers: Int
    public let idealPlayers: Int
    public let introDurationSec: Double
    public let matchDurationSec: Double
    public let roundtableDurationSec: Double
    public let killerCount: Int
    public let victim: VictimDef
    public let roles: [RoleDef]
    public let items: [ItemDef]
    public let initialDecals: [InitialDecalDef]
    public let randomTaskPool: [SecretObjectiveDef]?
    public let endings: [EndingDef]
}

public struct Point2D: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public func distance(to other: Point2D) -> Double {
        hypot(x - other.x, y - other.y)
    }
}

public struct RoomDef: Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let x: Int
    public let y: Int
    public let width: Int
    public let height: Int
    public let floorStyle: String
    public let isBasement: Bool

    public func worldRect(tileSize: Double) -> (minX: Double, minY: Double, maxX: Double, maxY: Double) {
        let minX = Double(x) * tileSize
        let minY = Double(y) * tileSize
        let maxX = Double(x + width) * tileSize
        let maxY = Double(y + height) * tileSize
        return (minX, minY, maxX, maxY)
    }

    public func contains(point: Point2D, tileSize: Double) -> Bool {
        let r = worldRect(tileSize: tileSize)
        return point.x >= r.minX && point.x <= r.maxX && point.y >= r.minY && point.y <= r.maxY
    }
}

public struct DoorDef: Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let roomA: String
    public let roomB: String
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double
    public let isHorizontal: Bool
    public let initiallyLocked: Bool
}

public struct ContainerDef: Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let roomId: String
    public let x: Double
    public let y: Double
    public let kind: String
    public let canHidePlayer: Bool
}

/// Universal, map-agnostic interactive capabilities for any fixture across 100+ scenarios.
public enum FixtureCapability: String, Codable, Sendable, CaseIterable, Hashable {
    case destroyStation   // fireplace / incinerator / overboard
    case clockTamper      // clock / ship log / security terminal
    case powerSwitch      // fusebox / breaker / generator
    case disguiseStation  // shoe rack / locker / costume stand
    case meetingBell      // roundtable bell / intercom / siren
    case dropOff          // objective desk / chute / mailbox
    case ventPass         // basement vent / dumbwaiter / hatch
    case hauntable        // ghost can rattle or disturb
}

public struct FixtureDef: Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let roomId: String
    public let x: Double
    public let y: Double
    public let kind: String
    public let payload: String?
    public let capabilities: [FixtureCapability]?

    public static func defaultCapabilities(forKind kind: String) -> Set<FixtureCapability> {
        switch kind {
        case "fireplace", "incinerator", "furnace", "overboard":
            return [.destroyStation, .hauntable]
        case "clock", "logbook", "terminal":
            return [.clockTamper, .hauntable]
        case "fusebox", "breaker", "generator":
            return [.powerSwitch, .hauntable]
        case "shoeRack", "locker", "wardrobeRack":
            return [.disguiseStation, .hauntable]
        case "bell", "intercom", "siren":
            return [.meetingBell, .hauntable]
        case "objectiveDesk", "dropOff", "mailbox":
            return [.dropOff, .hauntable]
        case "vent", "hatch", "chute":
            return [.ventPass, .hauntable]
        default:
            return [.hauntable]
        }
    }

    public var effectiveCapabilities: Set<FixtureCapability> {
        if let capabilities, !capabilities.isEmpty {
            return Set(capabilities)
        }
        return Self.defaultCapabilities(forKind: kind)
    }

    public func hasCapability(_ capability: FixtureCapability) -> Bool {
        effectiveCapabilities.contains(capability)
    }
}

public struct SpawnPointDef: Codable, Sendable {
    public let roomId: String
    public let x: Double
    public let y: Double
}

public struct MapDef: Codable, Sendable {
    public let tileSize: Double
    public let gridWidth: Int
    public let gridHeight: Int
    public let ambientColorHex: String
    public let rooms: [RoomDef]
    public let doors: [DoorDef]
    public let containers: [ContainerDef]
    public let fixtures: [FixtureDef]
    public let roundtableAnchor: Point2D
    public let spawnPoints: [SpawnPointDef]

    public var worldWidth: Double { Double(gridWidth) * tileSize }
    public var worldHeight: Double { Double(gridHeight) * tileSize }
}

public struct EventDef: Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let type: String
    public let triggerWindowStartSec: Double
    public let triggerWindowEndSec: Double
    public let durationSec: Double
    public let headline: String
    public let payload: [String: String]
}

public struct EventsFile: Codable, Sendable {
    public let events: [EventDef]
}

public struct TitleRuleDef: Codable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let description: String
    public let metric: String
}

public struct DialoguesDef: Codable, Sendable {
    public let replayTemplates: [String: String]
    public let titleRules: [TitleRuleDef]
    public let roundtablePrompts: [String]
}

public struct ScenarioPack: Codable, Sendable, Identifiable {
    public let meta: ScenarioMeta
    public let map: MapDef
    public let events: [EventDef]
    public let dialogues: DialoguesDef

    public var id: String { meta.id }
    public var title: String { meta.title }

    public init(meta: ScenarioMeta, map: MapDef, events: [EventDef], dialogues: DialoguesDef) {
        self.meta = meta
        self.map = map
        self.events = events
        self.dialogues = dialogues
    }
}
