import Foundation

public enum ItemLocation: Codable, Sendable, Equatable {
    case floor(roomId: String, x: Double, y: Double)
    case container(containerId: String)
    case player(playerId: String)
    case destroyed
}

public struct EvidenceItem: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public var name: String
    public var description: String
    public var kind: String
    public var location: ItemLocation
    public var tags: Set<String>
    public var trueOwnerId: String?
    public var lastTouchedBy: String?
    public var colorHex: String
    public var isEvidenceRevealed: Bool
    public var hasFakeBlood: Bool
    public var forgedByPlayerId: String?

    public init(
        id: String,
        name: String,
        description: String,
        kind: String,
        location: ItemLocation,
        tags: Set<String>,
        trueOwnerId: String?,
        lastTouchedBy: String? = nil,
        colorHex: String,
        isEvidenceRevealed: Bool = false,
        hasFakeBlood: Bool = false,
        forgedByPlayerId: String? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.kind = kind
        self.location = location
        self.tags = tags
        self.trueOwnerId = trueOwnerId
        self.lastTouchedBy = lastTouchedBy
        self.colorHex = colorHex
        self.isEvidenceRevealed = isEvidenceRevealed
        self.hasFakeBlood = hasFakeBlood
        self.forgedByPlayerId = forgedByPlayerId
    }
}

public struct DecalRecord: Codable, Sendable, Identifiable, Equatable {
    public let id: Int
    public var x: Double
    public var y: Double
    public var angle: Double
    public var colorHex: String
    public var shoeType: ShoeType
    public var kind: String // "bloodPool", "footprint", "powder", "wine", "fakeBlood"
    public var opacity: Double
    public var createdAt: Double
    public var isFakeFootprint: Bool

    public init(
        id: Int,
        x: Double,
        y: Double,
        angle: Double = 0,
        colorHex: String,
        shoeType: ShoeType,
        kind: String,
        opacity: Double = 1.0,
        createdAt: Double = 0,
        isFakeFootprint: Bool = false
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.angle = angle
        self.colorHex = colorHex
        self.shoeType = shoeType
        self.kind = kind
        self.opacity = opacity
        self.createdAt = createdAt
        self.isFakeFootprint = isFakeFootprint
    }
}

public enum MatchPhase: String, Codable, Sendable, Equatable {
    case lobby
    case introElectDetective
    case freeRoam
    case roundtable
    case replaySummary
}

public enum PlayerStatus: String, Codable, Sendable, Equatable {
    case alive
    case jailed
    case dead
}

public enum MatchPaceMode: String, Codable, Sendable, CaseIterable, Equatable, Identifiable {
    case blitz
    case standard
    case classic

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .blitz: return "3分钟快节奏"
        case .standard: return "5分钟标准局"
        case .classic: return "8分钟经典局"
        }
    }

    public var introDurationSec: Double {
        switch self {
        case .blitz: return 12
        case .standard: return 18
        case .classic: return 35
        }
    }

    public var freeRoamDurationSec: Double {
        switch self {
        case .blitz: return 180
        case .standard: return 300
        case .classic: return 480
        }
    }

    public var roundtableDurationSec: Double {
        switch self {
        case .blitz: return 55
        case .standard: return 65
        case .classic: return 75
        }
    }

    public var taskChannelDurationSec: Double {
        switch self {
        case .blitz: return 2.6
        case .standard: return 3.2
        case .classic: return 3.5
        }
    }
}

public enum MatchAct: String, Codable, Sendable, Equatable {
    case act1Quiet
    case act2Chaos
    case act3Dawn

    public var displayName: String {
        switch self {
        case .act1Quiet: return "第一幕 · 暗中准备"
        case .act2Chaos: return "第二幕 · 雷暴乱斗"
        case .act3Dawn: return "第三幕 · 黎明倒计时"
        }
    }
}

public enum NightModifier: String, Codable, Sendable, CaseIterable, Equatable, Identifiable {
    case classic
    case longBlackout
    case allKnives
    case doubleTrouble
    case speedRush
    case stormEcho
    case fakeBloodParty

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .classic: return "雨夜原味"
        case .longBlackout: return "长夜雷暴"
        case .allKnives: return "全员带刀"
        case .doubleTrouble: return "双倍脏证"
        case .speedRush: return "黎明急行"
        case .stormEcho: return "暴雨湿痕"
        case .fakeBloodParty: return "戏精狂欢"
        }
    }

    public var summary: String {
        switch self {
        case .classic: return "标准规则，原汁原味推理与遮丑。"
        case .longBlackout: return "停电频繁、闪电增多，凶手冷却缩短至16秒！"
        case .allKnives: return "开局每人袖口多藏一把防身短刀，人人都能灭口！"
        case .doubleTrouble: return "背刺盟友抢分暴涨至50分，案情更加混乱！"
        case .speedRush: return "全员移速+20%、任务读条提速30%，节奏拉满！"
        case .stormEcho: return "暴雨放大声波回响、湿痕留存翻倍，潜行更刺激！"
        case .fakeBloodParty: return "场上多刷出假血包，全员演技大赏升温！"
        }
    }

    public var icon: String {
        switch self {
        case .classic: return "🌧"
        case .longBlackout: return "⚡️"
        case .allKnives: return "🗡"
        case .doubleTrouble: return "🎭"
        case .speedRush: return "💨"
        case .stormEcho: return "⛈"
        case .fakeBloodParty: return "🧪"
        }
    }

    /// Universal sensory reach multiplier (applies to any map).
    public var soundRadiusMultiplier: Double {
        switch self {
        case .stormEcho: return 1.28
        case .longBlackout: return 1.12
        default: return 1.0
        }
    }

    /// Universal decal opacity decay multiplier (lower = stains stay wet longer).
    public var decalDecayMultiplier: Double {
        switch self {
        case .stormEcho: return 0.55
        case .speedRush: return 1.25
        default: return 1.0
        }
    }

    /// Extra fake-blood packs spawned on arbitrary map floors for chaos.
    public var extraFakeBloodPacks: Int {
        self == .fakeBloodParty ? 2 : 0
    }
}

public enum BonusChallengeKind: String, Codable, Sendable, Equatable {
    case snapPhoto
    case proposePact
    case betrayAlly
    case plantItem
    case blackmailSomeone
    case surviveClean
}

public struct BonusChallengeDef: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let kind: BonusChallengeKind
    public let title: String
    public let description: String
    public let rewardPoints: Int

    public init(id: String, kind: BonusChallengeKind, title: String, description: String, rewardPoints: Int) {
        self.id = id
        self.kind = kind
        self.title = title
        self.description = description
        self.rewardPoints = rewardPoints
    }
}

public struct AllyBeacon: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let playerName: String
    public let roomId: String
    public let roomName: String
    public let x: Double
    public let y: Double
    public let isPanicking: Bool
}

public struct PlayerStats: Codable, Sendable, Equatable {
    public var actionsCount: Int = 0
    public var plantsCount: Int = 0
    public var wipesCount: Int = 0
    public var hauntsCount: Int = 0
    public var searchesFailed: Int = 0
    public var searchesSucceeded: Int = 0
    public var blackmailsSent: Int = 0
    public var photosSnapped: Int = 0
    public var pactsProposed: Int = 0
    public var wasDetective: Bool = false
    public var wasWronglyJailed: Bool = false
    public var objectiveCompleted: Bool = false
    public var bonusCompleted: Bool = false
    public var killsCount: Int = 0
    public var killedRealKiller: Bool = false
    public var betrayedAlly: Bool = false
    public var keptPact: Bool = false
    public var rippedButtonsCount: Int = 0
    public var forgeriesCount: Int = 0
    public var forgeryCaughtCount: Int = 0
    public var ghostPrankPoints: Int = 0
    public var ghostBetWon: Bool = false
    public var linksCreatedCount: Int = 0
    public var redemptionsCount: Int = 0
    public var distractionsTossed: Int = 0

    public init() {}
}

public struct PlayerState: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public var displayName: String
    public var isBot: Bool
    public var isHost: Bool
    public var isConnected: Bool
    public var roleId: String
    public var isKiller: Bool
    public var isDetective: Bool
    public var status: PlayerStatus
    public var x: Double
    public var y: Double
    public var facingAngle: Double
    public var roomId: String
    public var shoeType: ShoeType
    public var stains: Set<VisualStain>
    public var hidingInContainerId: String?
    public var footprintCharge: Int
    public var footprintColorHex: String
    public var lastFootprintPos: Point2D
    public var assignedObjective: SecretObjectiveDef?
    public var objectiveCompleted: Bool
    public var bonusObjective: BonusChallengeDef?
    public var bonusCompleted: Bool
    public var silencedAgainstPlayerIds: Set<String>
    public var lastGhostHauntTime: Double
    public var lastGhostDoorTime: Double
    public var lastGhostPlaneTime: Double
    public var lastGhostScareTime: Double
    public var spookedUntil: Double
    public var fakeShoeType: ShoeType?
    public var fakeFootprintCharge: Int
    public var ghostBet: GhostBet?
    public var lastKillTime: Double
    public var lastDistractionTime: Double
    public var credibility: Int
    public var urgency: ActionUrgency
    public var stress: Double
    public var focus: Double
    public var stats: PlayerStats
    public var score: Int

    public init(
        id: String,
        displayName: String,
        isBot: Bool,
        isHost: Bool,
        roleId: String,
        x: Double,
        y: Double,
        roomId: String,
        shoeType: ShoeType,
        stains: Set<VisualStain>
    ) {
        self.id = id
        self.displayName = displayName
        self.isBot = isBot
        self.isHost = isHost
        self.isConnected = true
        self.roleId = roleId
        self.isKiller = false
        self.isDetective = false
        self.status = .alive
        self.x = x
        self.y = y
        self.facingAngle = 0
        self.roomId = roomId
        self.shoeType = shoeType
        self.stains = stains
        self.hidingInContainerId = nil
        self.footprintCharge = 0
        self.footprintColorHex = "#9E1B1B"
        self.lastFootprintPos = Point2D(x: x, y: y)
        self.objectiveCompleted = false
        self.bonusObjective = nil
        self.bonusCompleted = false
        self.silencedAgainstPlayerIds = []
        self.lastGhostHauntTime = -999
        self.lastGhostDoorTime = -999
        self.lastGhostPlaneTime = -999
        self.lastGhostScareTime = -999
        self.spookedUntil = -999
        self.fakeShoeType = nil
        self.fakeFootprintCharge = 0
        self.ghostBet = nil
        self.lastKillTime = -999
        self.lastDistractionTime = -999
        self.credibility = FactEngine.maxCredibility
        self.urgency = .normal
        self.stress = 0.0
        self.focus = ScarcityEngine.startingFocus
        self.stats = PlayerStats()
        self.score = 0
    }
}

public enum GhostBetKind: String, Codable, Sendable, CaseIterable, Equatable, Identifiable {
    case killerEscapes
    case killerCaught
    case massArrest

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .killerEscapes: return "真凶成功逃脱"
        case .killerCaught: return "真凶落网翻车"
        case .massArrest: return "天亮抓走≥4人"
        }
    }
}

public struct GhostBet: Codable, Sendable, Equatable {
    public let kind: GhostBetKind
    public let placedAt: Double
    public var resolvedWon: Bool?

    public init(kind: GhostBetKind, placedAt: Double, resolvedWon: Bool? = nil) {
        self.kind = kind
        self.placedAt = placedAt
        self.resolvedWon = resolvedWon
    }
}

public struct PaperPlaneEntity: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let senderId: String
    public let senderName: String
    public var x: Double
    public var y: Double
    public let vx: Double
    public let vy: Double
    public let message: String
    public let isTampered: Bool
    public let roomHint: String?
    public let createdAt: Double
    public let expiresAt: Double

    public init(
        id: String,
        senderId: String,
        senderName: String,
        x: Double,
        y: Double,
        vx: Double,
        vy: Double,
        message: String,
        isTampered: Bool = false,
        roomHint: String? = nil,
        createdAt: Double,
        expiresAt: Double
    ) {
        self.id = id
        self.senderId = senderId
        self.senderName = senderName
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
        self.message = message
        self.isTampered = isTampered
        self.roomHint = roomHint
        self.createdAt = createdAt
        self.expiresAt = expiresAt
    }
}

public struct GhostFactOffer: Codable, Sendable, Identifiable, Equatable {
    public let factId: String
    public let subjectName: String
    public let verbLabel: String
    public let trueRoomName: String
    public let fakeRoomOptions: [String]
    public var id: String { factId }
}

public struct GhostRumorNote: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let recipientId: String
    public let senderLabel: String
    public let text: String
    public let isTampered: Bool
    public let roomHint: String?
    public let receivedAt: Double
}

public struct RoundtableEvidenceLink: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let presentedIdA: String
    public let presentedIdB: String
    public let kind: ConflictKind
    public let title: String
    public let detail: String
    public let isContradiction: Bool
    public let creatorId: String
}

public struct TruthChainStep: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let t: Double
    public let timeText: String
    public let emoji: String
    public let summary: String
    public let isContradiction: Bool
}

public struct DoorTugState: Codable, Sendable, Equatable {
    public let doorId: String
    public var ghostId: String
    public var ghostName: String
    public var gripStrength: Double // 0.0 ... 1.0 (ghost pulls up, living bumps down!)
    public var lastUpdateTime: Double
}

public struct SoundRipple: Codable, Sendable, Identifiable, Equatable {
    public let id: Int
    public let x: Double
    public let y: Double
    public let radius: Double
    public let label: String
    public let colorHex: String
    public let createdAt: Double
    public let expiresAt: Double
}

public struct InspectionReveal: Codable, Sendable, Equatable {
    public let seq: Int
    public let presentedId: String
    public let inspectorName: String
    public let itemName: String
    public let mode: String // "bloodTest" or "stickerRip"
    public let result: String // "trueBlood", "fakeBlood", "forgedPhoto", "realPhoto"
    public let headline: String
    public let trueDetail: String?
    public let fakeDetail: String?
    public let timestamp: Double
}

public struct DoorState: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public var isLocked: Bool
    public var lockExpiresAt: Double?
}

public struct PresentedEvidence: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let presenterId: String
    public let targetPlayerId: String?
    public let itemId: String
    public let itemName: String
    public let tags: [String]
    public let slogan: String
    public let relationText: String
    public let linkedPlayerIds: [String]
    public let timestamp: Double
    public var wasObjected: Bool
    public var isPolaroid: Bool
    public var inspectionState: String // "none", "trueBlood", "fakeBlood", "forgedPhoto", "realPhoto"
    public var canTestBlood: Bool
    public var canRipSticker: Bool
    public var displayRoomName: String?
    public var displayActLabel: String?
    public var stickerOffsetX: Double
    public var stickerOffsetY: Double
    public var stickerRotation: Double
    public var targetRoleId: String?

    public init(
        id: String,
        presenterId: String,
        targetPlayerId: String?,
        itemId: String,
        itemName: String,
        tags: [String],
        slogan: String,
        relationText: String,
        linkedPlayerIds: [String],
        timestamp: Double,
        wasObjected: Bool = false,
        isPolaroid: Bool = false,
        inspectionState: String = "none",
        canTestBlood: Bool = false,
        canRipSticker: Bool = false,
        displayRoomName: String? = nil,
        displayActLabel: String? = nil,
        stickerOffsetX: Double = 0,
        stickerOffsetY: Double = 0,
        stickerRotation: Double = 0,
        targetRoleId: String? = nil
    ) {
        self.id = id
        self.presenterId = presenterId
        self.targetPlayerId = targetPlayerId
        self.itemId = itemId
        self.itemName = itemName
        self.tags = tags
        self.slogan = slogan
        self.relationText = relationText
        self.linkedPlayerIds = linkedPlayerIds
        self.timestamp = timestamp
        self.wasObjected = wasObjected
        self.isPolaroid = isPolaroid
        self.inspectionState = inspectionState
        self.canTestBlood = canTestBlood
        self.canRipSticker = canRipSticker
        self.displayRoomName = displayRoomName
        self.displayActLabel = displayActLabel
        self.stickerOffsetX = stickerOffsetX
        self.stickerOffsetY = stickerOffsetY
        self.stickerRotation = stickerRotation
        self.targetRoleId = targetRoleId
    }
}

public struct BlackmailNote: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let fromPlayerId: String
    public let toPlayerId: String
    public let message: String
    public let timestamp: Double
}

/// Physical caught-red-handed leverage card issued when witnessing someone execute a secret task.
public struct LeverageCard: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let holderId: String
    public let targetPlayerId: String
    public let targetPlayerName: String
    public let targetRoleId: String
    public let targetStains: [VisualStain]
    public let objectiveId: String
    public let roomName: String
    public let taskTitle: String
    public let looksSuspiciousBecause: String
    public let clockTimeText: String
    public var isTorn: Bool
    public var isPresented: Bool
    public let createdAt: Double
    public var fakeRoomName: String?
    public var fakeActLabel: String?
    public var stickerOffsetX: Double
    public var stickerOffsetY: Double
    public var stickerRotation: Double
    public var isForged: Bool
    public var stickerTorn: Bool
    public var isBlurry: Bool

    public init(
        id: String,
        holderId: String,
        targetPlayerId: String,
        targetPlayerName: String,
        targetRoleId: String = "",
        targetStains: [VisualStain] = [],
        objectiveId: String,
        roomName: String,
        taskTitle: String,
        looksSuspiciousBecause: String,
        clockTimeText: String,
        isTorn: Bool = false,
        isPresented: Bool = false,
        createdAt: Double,
        fakeRoomName: String? = nil,
        fakeActLabel: String? = nil,
        stickerOffsetX: Double = 0,
        stickerOffsetY: Double = 0,
        stickerRotation: Double = 0,
        isForged: Bool = false,
        stickerTorn: Bool = false,
        isBlurry: Bool = false
    ) {
        self.id = id
        self.holderId = holderId
        self.targetPlayerId = targetPlayerId
        self.targetPlayerName = targetPlayerName
        self.targetRoleId = targetRoleId
        self.targetStains = targetStains
        self.objectiveId = objectiveId
        self.roomName = roomName
        self.taskTitle = taskTitle
        self.looksSuspiciousBecause = looksSuspiciousBecause
        self.clockTimeText = clockTimeText
        self.isTorn = isTorn
        self.isPresented = isPresented
        self.createdAt = createdAt
        self.fakeRoomName = fakeRoomName
        self.fakeActLabel = fakeActLabel
        self.stickerOffsetX = stickerOffsetX
        self.stickerOffsetY = stickerOffsetY
        self.stickerRotation = stickerRotation
        self.isForged = isForged
        self.stickerTorn = stickerTorn
        self.isBlurry = isBlurry
    }
}

public struct BlackmailOffer: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let cardId: String
    public let fromPlayerId: String
    public let fromPlayerName: String
    public let toPlayerId: String
    public let toPlayerName: String
    public let cardSummary: String
    public let demandText: String
    public let demandItemTransfer: Bool
    public let demandSilence: Bool
    public var status: String // "pending", "accepted", "rejected"
    public let createdAt: Double

    public init(
        id: String,
        cardId: String,
        fromPlayerId: String,
        fromPlayerName: String,
        toPlayerId: String,
        toPlayerName: String,
        cardSummary: String,
        demandText: String,
        demandItemTransfer: Bool,
        demandSilence: Bool = false,
        status: String = "pending",
        createdAt: Double
    ) {
        self.id = id
        self.cardId = cardId
        self.fromPlayerId = fromPlayerId
        self.fromPlayerName = fromPlayerName
        self.toPlayerId = toPlayerId
        self.toPlayerName = toPlayerName
        self.cardSummary = cardSummary
        self.demandText = demandText
        self.demandItemTransfer = demandItemTransfer
        self.demandSilence = demandSilence
        self.status = status
        self.createdAt = createdAt
    }
}

/// Secret "plastic alliance" pact between two players: mutual protection or dramatic courtroom betrayal!
public struct SecretPact: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let proposerId: String
    public let proposerName: String
    public let targetId: String
    public let targetName: String
    public var status: String // "pending", "active", "betrayed", "honored", "rejected"
    public var betrayedById: String?
    public let createdAt: Double

    public init(
        id: String,
        proposerId: String,
        proposerName: String,
        targetId: String,
        targetName: String,
        status: String = "pending",
        betrayedById: String? = nil,
        createdAt: Double
    ) {
        self.id = id
        self.proposerId = proposerId
        self.proposerName = proposerName
        self.targetId = targetId
        self.targetName = targetName
        self.status = status
        self.betrayedById = betrayedById
        self.createdAt = createdAt
    }
}

/// 2.5-second dying counterplay window allowing a victim to rip a colored button clue off their attacker!
public struct LastBreathState: Codable, Sendable, Equatable {
    public let victimId: String
    public let attackerId: String
    public let expiresAt: Double
    public var triggered: Bool
}

public struct RoundtableState: Codable, Sendable, Equatable {
    public var callerId: String
    public var isFinalVote: Bool
    public var presented: [PresentedEvidence]
    public var votes: [String: String] // voterId -> targetId or "skip"
    public var suspicionScores: [String: Int] // playerId -> 0...100+
    public var objectedByPlayers: Set<String> // oral rebuttal once per round
    public var lastObjectionBanner: String?
    public var lastObjectionSeq: Int
    public var betrayalBanner: String?
    public var betrayalSeq: Int
    public var inspectionSeq: Int
    public var activeInspection: InspectionReveal?
    public var detectiveSearchUsed: Bool
    public var impeachVotes: Set<String>
    public var searchBannerText: String?
    public var detectedConflicts: [FactConflict]
    public var evidenceLinks: [RoundtableEvidenceLink]
    public var linkedPairIds: Set<String>
    public var lastLinkBanner: String?
    public var lastLinkSeq: Int
    public var forceInspectUsed: Bool
    public var redemptionBanner: String?
    public var redemptionSeq: Int
    public var sharedRumors: [GhostRumorNote]
    public var phaseEndsAt: Double

    public init(callerId: String, isFinalVote: Bool, phaseEndsAt: Double) {
        self.callerId = callerId
        self.isFinalVote = isFinalVote
        self.presented = []
        self.votes = [:]
        self.suspicionScores = [:]
        self.objectedByPlayers = []
        self.lastObjectionBanner = nil
        self.lastObjectionSeq = 0
        self.betrayalBanner = nil
        self.betrayalSeq = 0
        self.inspectionSeq = 0
        self.activeInspection = nil
        self.detectiveSearchUsed = false
        self.impeachVotes = []
        self.searchBannerText = nil
        self.detectedConflicts = []
        self.evidenceLinks = []
        self.linkedPairIds = []
        self.lastLinkBanner = nil
        self.lastLinkSeq = 0
        self.forceInspectUsed = false
        self.redemptionBanner = nil
        self.redemptionSeq = 0
        self.sharedRumors = []
        self.phaseEndsAt = phaseEndsAt
    }
}

public struct SilhouetteBlip: Codable, Sendable, Equatable {
    public let x: Double
    public let y: Double
    public let carryingItem: Bool
    public let facingRight: Bool
}

public struct PlayerView: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let displayName: String
    public let roleId: String
    public let isBot: Bool
    public let isHost: Bool
    public let isDetective: Bool
    public let isKillerRevealed: Bool // only visible to self (if killer) or in replaySummary
    public let status: PlayerStatus
    public let x: Double
    public let y: Double
    public let facingAngle: Double
    public let roomId: String
    public let shoeType: ShoeType
    public let stains: [VisualStain]
    public let isHidden: Bool
    public let isPanicking: Bool // visibly shaking with '!' & sweat when caught mid-task!
    public let hidingInContainerId: String?
    public let score: Int
    public let assignedObjective: SecretObjectiveDef? // only sent to self (or replaySummary)
    public let objectiveCompleted: Bool
    public let bonusObjective: BonusChallengeDef?
    public let bonusCompleted: Bool
    public let silencedAgainstPlayerIds: [String]
    /// What a witness can see while this person is in the middle of their errand. Nil off-screen and for yourself.
    public let visibleAct: String?
    public let carriedItemIds: [String]
    public let fakeShoeType: ShoeType?
    public let fakeFootprintCharge: Int
    public let isSpooked: Bool
    public let ghostBet: GhostBet?
    public let ghostPrankPoints: Int
    public let credibility: Int
    public let urgency: ActionUrgency
    public let stress: Double
    public let traceKinds: [String]
    public let focus: Double
    public let crowdHeat: Double
    public let lineageColorHex: String?
    public let activeChannelProgress: Double?
    public let activeChannelKind: ChannelKind?
}

public struct ObjectiveRevealEntry: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let playerName: String
    public let taskTitle: String
    public let looksSuspiciousBecause: String
    public let completed: Bool
}

/// Dawn police dual-track reckoning verdict for a single player (murder case + secret dirty crimes).
public struct PoliceChargeRecord: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let playerId: String
    public let playerName: String
    public let roleName: String
    public let isKiller: Bool
    public let arrested: Bool
    public let verdictTitle: String   // e.g. "顺带铐走！", "清白脱身！", "凶杀主犯！", "完美脱身！"
    public let charges: [String]      // specific incriminating reasons caught by police
    public let personalScore: Int
    public let personalVictory: Bool
    public let bonusCompleted: Bool

    public init(
        id: String,
        playerId: String,
        playerName: String,
        roleName: String,
        isKiller: Bool,
        arrested: Bool,
        verdictTitle: String,
        charges: [String],
        personalScore: Int = 0,
        personalVictory: Bool = false,
        bonusCompleted: Bool = false
    ) {
        self.id = id
        self.playerId = playerId
        self.playerName = playerName
        self.roleName = roleName
        self.isKiller = isKiller
        self.arrested = arrested
        self.verdictTitle = verdictTitle
        self.charges = charges
        self.personalScore = personalScore
        self.personalVictory = personalVictory
        self.bonusCompleted = bonusCompleted
    }
}

public struct TitleAward: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let playerId: String
    public let playerName: String
    public let roleName: String
    public let title: String
    public let description: String
}

public struct ReplayFrame: Codable, Sendable, Equatable {
    public struct ActorPos: Codable, Sendable, Equatable {
        public let playerId: String
        public let x: Double
        public let y: Double
        public let status: PlayerStatus
        public let roomId: String
    }

    public let t: Double
    public let actors: [ActorPos]
    public let isBlackout: Bool
    public let isLightning: Bool
}

public struct ReplayHighlight: Codable, Sendable, Identifiable, Equatable {
    public let id: Int
    public let t: Double
    public let kind: String
    public let text: String
    public let x: Double
    public let y: Double
}

public struct ReplayLog: Codable, Sendable, Equatable {
    public let matchId: String
    public let scenarioId: String
    public let scenarioTitle: String
    public let durationSec: Double
    public let paceMode: MatchPaceMode
    public let nightModifier: NightModifier
    public let ending: EndingDef
    public let killerPlayerIds: [String]
    public let titles: [TitleAward]
    public let revealedObjectives: [ObjectiveRevealEntry]
    public let policeCharges: [PoliceChargeRecord]
    public let frames: [ReplayFrame]
    public let highlights: [ReplayHighlight]
    public let betrayalCount: Int
    public let truthChain: [TruthChainStep]
    public let causalSummary: [String]

    public init(
        matchId: String,
        scenarioId: String,
        scenarioTitle: String,
        durationSec: Double,
        paceMode: MatchPaceMode,
        nightModifier: NightModifier,
        ending: EndingDef,
        killerPlayerIds: [String],
        titles: [TitleAward],
        revealedObjectives: [ObjectiveRevealEntry],
        policeCharges: [PoliceChargeRecord],
        frames: [ReplayFrame],
        highlights: [ReplayHighlight],
        betrayalCount: Int,
        truthChain: [TruthChainStep] = [],
        causalSummary: [String] = []
    ) {
        self.matchId = matchId
        self.scenarioId = scenarioId
        self.scenarioTitle = scenarioTitle
        self.durationSec = durationSec
        self.paceMode = paceMode
        self.nightModifier = nightModifier
        self.ending = ending
        self.killerPlayerIds = killerPlayerIds
        self.titles = titles
        self.revealedObjectives = revealedObjectives
        self.policeCharges = policeCharges
        self.frames = frames
        self.highlights = highlights
        self.betrayalCount = betrayalCount
        self.truthChain = truthChain
        self.causalSummary = causalSummary
    }
}

public struct ObjectiveGuidance: Codable, Sendable, Equatable {
    public let objectiveId: String
    public let title: String
    public let targetRoomId: String
    public let targetRoomName: String
    public let targetLabel: String
    public let targetX: Double
    public let targetY: Double
    public let actionHint: String // e.g. "按 [F] 擦除痕迹"
}

public struct ActiveTaskProgress: Codable, Sendable, Equatable {
    public let objectiveId: String
    public let title: String
    public let progress: Double // 0.0 ... 1.0
    public let isActivelyChanneling: Bool
    public let isPausedByWitness: Bool
    public let witnessCount: Int
    public let targetX: Double
    public let targetY: Double
}

public struct GameSnapshot: Codable, Sendable, Equatable {
    public let seq: Int
    public let scenarioId: String
    public let phase: MatchPhase
    public let paceMode: MatchPaceMode
    public let currentAct: MatchAct
    public let nightModifier: NightModifier
    public let matchTime: Double
    public let displayedClockTime: Double // affected by clock tampering
    public let remainingPhaseTime: Double
    public let clockOffsetSec: Double
    public let isBlackout: Bool
    public let isLightningFlash: Bool
    public let activeAnnouncement: String?
    public let recipientPlayerId: String
    public let players: [PlayerView]
    public let items: [EvidenceItem]
    public let doors: [DoorState]
    public let decals: [DecalRecord]
    public let silhouettes: [SilhouetteBlip]
    public let allyBeacons: [AllyBeacon]
    public let roundtable: RoundtableState?
    public let privateMessages: [BlackmailNote]
    public let leverageCards: [LeverageCard]
    public let blackmailOffers: [BlackmailOffer]
    public let secretPacts: [SecretPact]
    public let lastBreath: LastBreathState?
    public let detectiveVotes: [String: String]
    public let killerSecretTip: String?
    public let taskGuidance: ObjectiveGuidance?
    public let activeTaskProgress: ActiveTaskProgress?
    public let paperPlanes: [PaperPlaneEntity]
    public let doorTugs: [DoorTugState]
    public let soundRipples: [SoundRipple]
    public let factCount: Int
    public let isEavesdropping: Bool
    public let distractionCooldownRemaining: Double
    public let ghostFactOffer: GhostFactOffer?
    public let ghostRumors: [GhostRumorNote]
    public let entropyValue: Double
    public let entropyPhase: EntropyPhase
    public let observedFacts: [ObservedFact]
    public let contracts: [UniversalContract]
    public let traceSummaryByKey: [String: [String]]
    public let diffusedSignals: [DiffusedSignal]
    public let anchoredTargetId: String?
    public let matchedLineageKeys: [String]
    public let activeChannel: ActionChannelState?
    public let impossibleTransitPlayerIds: [String]
    public let replay: ReplayLog?
    public let feedMessages: [String]
}

public enum GameCommand: Codable, Sendable, Equatable {
    case join(displayName: String)
    case setPaceMode(mode: MatchPaceMode)
    case setNightModifier(modifier: NightModifier?)
    case startMatch(fillWithBots: Bool)
    case voteDetective(targetPlayerId: String)
    case move(dx: Double, dy: Double)
    case setPosition(x: Double, y: Double, facingAngle: Double)
    case toggleDoor(doorId: String, lock: Bool)
    case pickupItem(itemId: String)
    case dropItem(itemId: String)
    case stashItem(itemId: String, containerId: String)
    case takeItemFromContainer(itemId: String, containerId: String)
    case plantItemOnPlayer(itemId: String, targetPlayerId: String)
    case burnItem(itemId: String, fixtureId: String)
    case deliverItem(itemId: String, fixtureId: String)
    case wipeDecal(decalId: Int)
    case wipeSelfBlood
    case toggleHide(containerId: String)
    case swapShoes(fixtureId: String)
    case tamperClock(fixtureId: String)
    case togglePower(fixtureId: String)
    case useFakeBlood(itemId: String)
    case startOrResumeTask
    case cancelTask
    case snapPhoto(targetPlayerId: String?)
    case killPlayer(targetPlayerId: String)
    case ringBell
    case sendBlackmail(targetPlayerId: String, message: String)
    case demandWithLeverage(cardId: String, demandText: String, demandItemTransfer: Bool)
    case demandSilenceWithLeverage(cardId: String, demandText: String)
    case respondBlackmailOffer(offerId: String, accept: Bool)
    case tearLeverageCard(cardId: String)
    case presentLeverageCard(cardId: String, slogan: String)
    case proposePact(targetPlayerId: String)
    case respondPact(pactId: String, accept: Bool)
    case struggleLastBreath
    case presentEvidence(itemId: String, targetPlayerId: String?, slogan: String)
    case objectEvidence(presentedId: String, counterItemId: String?, slogan: String)
    case detectiveSearch(targetPlayerId: String)
    case voteImpeachDetective
    case castVote(targetPlayerId: String) // or "skip"
    case ghostHaunt(fixtureId: String)
    case smearFakeBlood(itemId: String, overApplied: Bool)
    case equipFakeShoeCover(fixtureId: String)
    case tamperPolaroid(cardId: String, fakeRoomName: String?, fakeActLabel: String?, offsetX: Double, offsetY: Double, rotation: Double)
    case inspectEvidence(presentedId: String)
    case tearPolaroidSticker(presentedId: String)
    case ghostTugDoor(doorId: String, hold: Bool)
    case ghostThrowPaperPlane(angle: Double, power: Double, templateIndex: Int)
    case ghostBooNearest
    case placeGhostBet(kind: GhostBetKind)
    case jailVentPass(itemId: String)
    case dragPlantOrDrop(itemId: String, worldX: Double, worldY: Double)
    case scrubDecal(decalId: Int, amount: Double)
    case advanceTaskProgress(delta: Double, sloppy: Bool)
    case snapPhotoAimed(worldX: Double, worldY: Double)
    case linkEvidencePair(presentedIdA: String, presentedIdB: String)
    case forceInspectEvidence(presentedId: String)
    case tossDistraction(worldX: Double, worldY: Double)
    case ghostSendFactPlane(factId: String, useTruth: Bool, chosenRoomName: String, angle: Double, power: Double)
    case shareGhostRumor(rumorId: String)
    case setActionUrgency(urgency: ActionUrgency)
    case proposeContract(counterpartyId: String, stakeItemId: String?, conditionKind: String, targetPlayerId: String)
    case respondContract(contractId: String, accept: Bool)
    case inspectEntityTraces(category: String, entityId: String)
    case scrubEntityTraces(category: String, entityId: String)
    case compareLineage(catA: String, idA: String, catB: String, idB: String)
    case relaySignal(signalId: String, intent: DiffusionIntent, overrideRoomId: String?)
    case startActionChannel(kind: ChannelKind, targetCategory: String, targetId: String)
    case cancelActionChannel
    case setFacing(angle: Double)
    case returnToLobby
}
