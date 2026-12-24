import Foundation

public struct TitleCatalogEntry: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let hint: String
    public let emoji: String

    public init(id: String, title: String, hint: String, emoji: String) {
        self.id = id
        self.title = title
        self.hint = hint
        self.emoji = emoji
    }
}

public struct BountyEntry: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let description: String
    public let xpReward: Int
    public let targetCount: Int
}

public struct ArchivedMatchRecord: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let playedAt: Date
    public let scenarioId: String
    public let scenarioTitle: String
    public let paceModeTitle: String
    public let modifierIcon: String
    public let modifierTitle: String
    public let endingTitle: String
    public let verdictTitle: String
    public let score: Int
    public let personalVictory: Bool
    public let earnedTitles: [String]
    public let betrayalCount: Int
    public var newspaperPath: String?

    public init(
        id: String,
        playedAt: Date,
        scenarioId: String,
        scenarioTitle: String,
        paceModeTitle: String,
        modifierIcon: String,
        modifierTitle: String,
        endingTitle: String,
        verdictTitle: String,
        score: Int,
        personalVictory: Bool,
        earnedTitles: [String],
        betrayalCount: Int,
        newspaperPath: String? = nil
    ) {
        self.id = id
        self.playedAt = playedAt
        self.scenarioId = scenarioId
        self.scenarioTitle = scenarioTitle
        self.paceModeTitle = paceModeTitle
        self.modifierIcon = modifierIcon
        self.modifierTitle = modifierTitle
        self.endingTitle = endingTitle
        self.verdictTitle = verdictTitle
        self.score = score
        self.personalVictory = personalVictory
        self.earnedTitles = earnedTitles
        self.betrayalCount = betrayalCount
        self.newspaperPath = newspaperPath
    }
}

/// Persistent local archive stored as JSON in Application Support so every match builds long-term progression.
public struct PlayerArchive: Codable, Sendable, Equatable {
    public var totalMatches: Int = 0
    public var personalWins: Int = 0
    public var perfectEscapes: Int = 0
    public var wronglyJailed: Int = 0
    public var totalBetrayals: Int = 0
    public var totalBlackmails: Int = 0
    public var totalPhotos: Int = 0
    public var totalObjectivesCompleted: Int = 0
    public var bestScore: Int = 0
    public var currentWinStreak: Int = 0
    public var bestWinStreak: Int = 0
    public var totalXP: Int = 0
    public var titleCounts: [String: Int] = [:]
    public var completedBountyIDs: Set<String> = []
    public var recordedMatchIDs: Set<String> = []
    public var matches: [ArchivedMatchRecord] = []

    public init() {}

    public var unlockedTitleIDs: Set<String> {
        Set(titleCounts.keys)
    }

    public var rankInfo: (title: String, level: Int, progress: Double, nextXP: Int) {
        let tiers: [(String, Int)] = [
            ("见习房客", 0),
            ("可疑常客", 150),
            ("走廊狗仔", 400),
            ("栽赃能手", 800),
            ("影帝级侦探", 1400),
            ("黑松林幕后主使", 2200)
        ]
        var idx = 0
        for (i, tier) in tiers.enumerated() where totalXP >= tier.1 {
            idx = i
        }
        let currentBase = tiers[idx].1
        if idx == tiers.count - 1 {
            return (tiers[idx].0, idx + 1, 1.0, currentBase)
        }
        let nextBase = tiers[idx + 1].1
        let span = max(1, nextBase - currentBase)
        let ratio = min(1.0, max(0.0, Double(totalXP - currentBase) / Double(span)))
        return (tiers[idx].0, idx + 1, ratio, nextBase)
    }

    public static let titleCatalog: [TitleCatalogEntry] = [
        TitleCatalogEntry(id: "oscar_detective", title: "影帝级侦探", hint: "当上真凶并成功抢下侦探徽章", emoji: "🎭"),
        TitleCatalogEntry(id: "vigilante_jailbird", title: "替天行道但还得坐牢", hint: "作为普通宾客绝境手刃真凶", emoji: "⚔️"),
        TitleCatalogEntry(id: "betrayal_master", title: "年度背刺大师", hint: "在圆桌投票反手卖掉血契盟友", emoji: "💔"),
        TitleCatalogEntry(id: "scapegoat_king", title: "冤种天花板", hint: "无辜却被全员投进地下室背锅", emoji: "😭"),
        TitleCatalogEntry(id: "busy_peeper", title: "全屋最忙偷窥狂", hint: "成为全场动作最频繁的人", emoji: "👀"),
        TitleCatalogEntry(id: "dirty_hands", title: "物理栽赃大师", hint: "往容器或别人口袋塞脏物次数最多", emoji: "🧤"),
        TitleCatalogEntry(id: "friendly_fire", title: "精准误伤王", hint: "以侦探身份搜查清白玩家翻车", emoji: "🤡"),
        TitleCatalogEntry(id: "ghost_troll", title: "午夜骚扰鬼", hint: "出局后仍疯狂制造灵异动静", emoji: "👻"),
        TitleCatalogEntry(id: "forger_king", title: "全屋头号P图怪", hint: "涂假血、贴贴纸造假栽赃或被当庭戳穿", emoji: "✂️"),
        TitleCatalogEntry(id: "ghost_menace", title: "午夜最大搅屎棍", hint: "出局后靠拽门、纸飞机和吓人拿满恶作剧分", emoji: "🌪"),
        TitleCatalogEntry(id: "midnight_oracle", title: "午夜预言家", hint: "出局后悄悄下赌注并成功押中结局", emoji: "🔮")
    ]

    public static let bounties: [BountyEntry] = [
        BountyEntry(id: "bounty_first_escape", title: "初次全身而退", description: "累计 1 次个人清白脱身或真凶逃脱", xpReward: 80, targetCount: 1),
        BountyEntry(id: "bounty_betray_once", title: "塑料友情粉碎机", description: "累计完成 1 次圆桌背刺盟友", xpReward: 120, targetCount: 1),
        BountyEntry(id: "bounty_5_matches", title: "山庄常驻夜猫子", description: "累计完成 5 局任意剧本对局", xpReward: 150, targetCount: 5),
        BountyEntry(id: "bounty_3_titles", title: "称号集邮新星", description: "解锁 3 种不同的结算损人称号", xpReward: 140, targetCount: 3),
        BountyEntry(id: "bounty_high_score", title: "满贯操盘手", description: "单局个人得分达到 100 分及以上", xpReward: 160, targetCount: 100)
    ]

    public func bountyProgress(for bounty: BountyEntry) -> Int {
        switch bounty.id {
        case "bounty_first_escape": return min(bounty.targetCount, personalWins)
        case "bounty_betray_once": return min(bounty.targetCount, totalBetrayals)
        case "bounty_5_matches": return min(bounty.targetCount, totalMatches)
        case "bounty_3_titles": return min(bounty.targetCount, unlockedTitleIDs.count)
        case "bounty_high_score": return min(bounty.targetCount, bestScore)
        default: return 0
        }
    }

    /// Records a finished match once for the local player and returns newly unlocked title IDs + XP gained.
    @discardableResult
    public mutating func recordMatch(
        replay: ReplayLog,
        localPlayerId: String,
        newspaperPath: String? = nil
    ) -> (xpGained: Int, newlyUnlockedTitles: [String], newlyCompletedBounties: [String]) {
        guard !recordedMatchIDs.contains(replay.matchId) else {
            return (0, [], [])
        }
        recordedMatchIDs.insert(replay.matchId)

        let myRecord = replay.policeCharges.first { $0.playerId == localPlayerId }
        let myTitles = replay.titles.filter { $0.playerId == localPlayerId }
        let myObj = replay.revealedObjectives.first { $0.id == localPlayerId }

        totalMatches += 1
        let score = myRecord?.personalScore ?? 0
        let won = myRecord?.personalVictory ?? false
        bestScore = max(bestScore, score)

        if won {
            personalWins += 1
            currentWinStreak += 1
            bestWinStreak = max(bestWinStreak, currentWinStreak)
            if myRecord?.arrested == false && myRecord?.isKiller == false {
                perfectEscapes += 1
            }
        } else {
            currentWinStreak = 0
        }
        if myObj?.completed == true {
            totalObjectivesCompleted += 1
        }
        if myTitles.contains(where: { $0.id == "scapegoat_king" }) {
            wronglyJailed += 1
        }
        if myTitles.contains(where: { $0.id == "betrayal_master" }) {
            totalBetrayals += 1
        }

        var newlyUnlocked: [String] = []
        for award in myTitles {
            if titleCounts[award.id] == nil {
                newlyUnlocked.append(award.title)
            }
            titleCounts[award.id, default: 0] += 1
        }

        var xpGained = 35 + min(120, score)
        if won { xpGained += 45 }
        if myRecord?.bonusCompleted == true { xpGained += 25 }
        xpGained += newlyUnlocked.count * 30

        var newBounties: [String] = []
        for b in Self.bounties where !completedBountyIDs.contains(b.id) {
            if bountyProgress(for: b) >= b.targetCount {
                completedBountyIDs.insert(b.id)
                newBounties.append(b.title)
                xpGained += b.xpReward
            }
        }

        totalXP += xpGained

        let entry = ArchivedMatchRecord(
            id: replay.matchId,
            playedAt: Date(),
            scenarioId: replay.scenarioId,
            scenarioTitle: replay.scenarioTitle,
            paceModeTitle: replay.paceMode.displayName,
            modifierIcon: replay.nightModifier.icon,
            modifierTitle: replay.nightModifier.title,
            endingTitle: replay.ending.title,
            verdictTitle: myRecord?.verdictTitle ?? "完成对局",
            score: score,
            personalVictory: won,
            earnedTitles: myTitles.map(\.title),
            betrayalCount: replay.betrayalCount,
            newspaperPath: newspaperPath
        )
        matches.insert(entry, at: 0)
        if matches.count > 20 {
            matches.removeLast(matches.count - 20)
        }
        return (xpGained, newlyUnlocked, newBounties)
    }

    public mutating func attachNewspaperPath(_ path: String, forMatchId matchId: String) {
        if let idx = matches.firstIndex(where: { $0.id == matchId }) {
            matches[idx].newspaperPath = path
        }
    }
}

public enum PlayerArchiveStore {
    public static func defaultDirectoryURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".murderer_detective")
        return base.appendingPathComponent("MurdererDetective", isDirectory: true)
    }

    public static func defaultArchiveURL() -> URL {
        defaultDirectoryURL().appendingPathComponent("archive.json")
    }

    public static func newspapersDirectoryURL() -> URL {
        defaultDirectoryURL().appendingPathComponent("newspapers", isDirectory: true)
    }

    public static func load(from url: URL? = nil) -> PlayerArchive {
        let target = url ?? defaultArchiveURL()
        guard let data = try? Data(contentsOf: target),
              let decoded = try? JSONDecoder().decode(PlayerArchive.self, from: data) else {
            return PlayerArchive()
        }
        return decoded
    }

    public static func save(_ archive: PlayerArchive, to url: URL? = nil) {
        let target = url ?? defaultArchiveURL()
        let dir = target.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(archive) {
            try? data.write(to: target, options: .atomic)
        }
    }
}
