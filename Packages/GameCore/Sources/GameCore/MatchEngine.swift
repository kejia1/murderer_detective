import Foundation

public struct CommandOutcome: Sendable, Equatable {
    public let accepted: Bool
    public let message: String?

    public init(accepted: Bool, message: String? = nil) {
        self.accepted = accepted
        self.message = message
    }
}

/// Authoritative game engine running as a Swift 6 actor to guarantee atomic state transitions.
public actor MatchEngine {
    public let scenario: ScenarioPack
    public let walls: [Segment2D]

    private var seq: Int = 0
    private var phase: MatchPhase = .lobby
    private var paceMode: MatchPaceMode = .classic
    private var configuredModifier: NightModifier? = nil
    private var nightModifier: NightModifier = .classic
    private var currentAct: MatchAct = .act1Quiet
    private var currentMatchId: String = UUID().uuidString
    private var betrayalCount: Int = 0
    private var matchTime: Double = 0
    private var freeRoamStartTime: Double = 0
    private var freeRoamDurationSec: Double = 480
    private var phaseTimer: Double = 0
    private var clockOffsetSec: Double = 0
    private var isBlackout: Bool = false
    private var blackoutEndsAt: Double = 0
    private var lightningTimer: Double = 0
    private var isLightningFlash: Bool = false
    private var pendingLightningTimes: [Double] = []
    private var triggeredEventIDs: Set<String> = []
    private var activeAnnouncement: String?
    private var announcementEndsAt: Double = 0

    private var players: [String: PlayerState] = [:]
    private var playerOrder: [String] = []
    private var items: [String: EvidenceItem] = [:]
    private var doors: [String: DoorState] = [:]
    private var decals: [DecalRecord] = []
    private var nextDecalID: Int = 1
    private let maxDecals: Int = 300

    private var detectiveVotes: [String: String] = [:]
    private var roundtable: RoundtableState?
    private var privateMessages: [BlackmailNote] = []
    private var leverageCards: [LeverageCard] = []
    private var blackmailOffers: [BlackmailOffer] = []
    private var secretPacts: [SecretPact] = []
    private var lastBreathSessions: [String: LastBreathState] = [:]
    private var paperPlanes: [PaperPlaneEntity] = []
    private var doorTugs: [String: DoorTugState] = [:]
    private var soundRipples: [SoundRipple] = []
    private var nextRippleID: Int = 1
    private var worldFacts: [WorldFact] = []
    private var nextFactID: Int = 1
    private var ghostRumors: [GhostRumorNote] = []
    private var entityTraces: [String: [SurfaceTrace]] = [:]
    private var matchEntropy: Double = 10.0
    private var peakEntropy: Double = 10.0
    private var universalContracts: [UniversalContract] = []
    private var contractBreachCount: Int = 0
    private var contractFulfilledCount: Int = 0
    private var traceTransferEvents: Int = 0
    private var entityLineages: [String: [TraceSample]] = [:]
    private var groupDynamics: GroupDynamicsState = GroupDynamicsState()
    private var diffusedSignals: [DiffusedSignal] = []
    private var lastDominoTime: [String: Double] = [:]
    private var dominoTriggerCount: Int = 0
    private var activeActionChannels: [String: ActionChannelState] = [:]
    private var feedMessages: [String] = []
    private let ghostNoteTemplates: [String] = [
        "小心刚跟你擦肩的人，他袖口不干净。",
        "别回那间房，门外有双假脚印在等你。",
        "刚才停电时，我看到有人鬼祟往你那屋钻了！"
    ]

    private var replayFrames: [ReplayFrame] = []
    private var replayHighlights: [ReplayHighlight] = []
    private var lastReplayFrameTime: Double = -10
    private var lastReplay: ReplayLog?
    private var nextHighlightID: Int = 1

    private struct TaskSession: Sendable {
        var objectiveId: String
        var title: String
        var progress: Double
        var durationSec: Double
        var isActivelyChanneling: Bool
        var isPausedByWitness: Bool
        var witnessCount: Int
        var targetX: Double
        var targetY: Double
    }

    private let bonusPool: [BonusChallengeDef] = [
        BonusChallengeDef(id: "b_photo", kind: .snapPhoto, title: "走廊狗仔", description: "用 [C] 拍立得成功抓拍任意1名宾客。", rewardPoints: 35),
        BonusChallengeDef(id: "b_pact", kind: .proposePact, title: "塑料交心", description: "向任意1名宾客发起封口血契。", rewardPoints: 35),
        BonusChallengeDef(id: "b_betray", kind: .betrayAlly, title: "反手背刺", description: "在圆桌亲手把自己的盟友投进地下室（抢分！）。", rewardPoints: 60),
        BonusChallengeDef(id: "b_plant", kind: .plantItem, title: "无痕栽赃", description: "把任意物品塞进容器或别人口袋一次。", rewardPoints: 40),
        BonusChallengeDef(id: "b_blackmail", kind: .blackmailSomeone, title: "精准敲诈", description: "发出任意1次私密勒索或把柄封口交易。", rewardPoints: 40),
        BonusChallengeDef(id: "b_clean", kind: .surviveClean, title: "滴水不漏", description: "完成主任务且天亮时不被警方带走。", rewardPoints: 50)
    ]

    private var botNamesPool = ["老王", "小美", "阿杰", "林琳", "老陈", "阿凯"]
    private let interactRange: Double = 86.0
    private let moveSpeed: Double = 175.0
    private var activeTaskSessions: [String: TaskSession] = [:]
    private let taskChannelDurationSec: Double = 3.5
    private var lastPhotoTime: [String: Double] = [:]

    public init(scenario: ScenarioPack) {
        self.scenario = scenario
        self.walls = VisibilitySystem.buildWallSegments(from: scenario.map)
        let built = Self.buildInitialEntities(from: scenario)
        self.items = built.items
        self.doors = built.doors
        self.decals = built.decals
        self.nextDecalID = built.nextDecalID
    }

    // MARK: - Public Queries

    public func currentPhase() -> MatchPhase { phase }
    public func currentPaceMode() -> MatchPaceMode { paceMode }
    public func currentNightModifier() -> NightModifier { nightModifier }
    public func currentScenario() -> ScenarioPack { scenario }
    public func allPlayerIDs() -> [String] { playerOrder }
    public func playerState(id: String) -> PlayerState? { players[id] }
    public func rawItems() -> [EvidenceItem] { Array(items.values) }
    public func rawDoors() -> [DoorState] { Array(doors.values) }
    public func rawDecals() -> [DecalRecord] { decals }
    public func latestReplay() -> ReplayLog? { lastReplay }

    // Internal helpers for deterministic unit testing
    func overrideAssignedObjective(for playerId: String, objective: SecretObjectiveDef) {
        guard var p = players[playerId] else { return }
        p.assignedObjective = objective
        p.objectiveCompleted = false
        players[playerId] = p
        activeTaskSessions.removeValue(forKey: playerId)
    }

    func teleportForTesting(playerId: String, x: Double, y: Double) {
        guard var p = players[playerId] else { return }
        p.x = x
        p.y = y
        if let room = findRoom(at: Point2D(x: x, y: y)) {
            p.roomId = room.id
        }
        players[playerId] = p
    }

    // MARK: - Connection Management

    @discardableResult
    public func registerPlayer(id: String, displayName: String, isHost: Bool = false, isBot: Bool = false) -> Bool {
        if let existing = players[id] {
            var updated = existing
            updated.isConnected = true
            updated.displayName = displayName
            players[id] = updated
            return true
        }
        guard phase == .lobby else { return false }
        guard playerOrder.count < scenario.meta.maxPlayers else { return false }

        let roleIndex = playerOrder.count % scenario.meta.roles.count
        let role = scenario.meta.roles[roleIndex]
        let spawn = scenario.map.spawnPoints[roleIndex % max(1, scenario.map.spawnPoints.count)]
        let p = PlayerState(
            id: id,
            displayName: displayName,
            isBot: isBot,
            isHost: isHost,
            roleId: role.id,
            x: spawn.x,
            y: spawn.y,
            roomId: spawn.roomId,
            shoeType: role.shoeType,
            stains: Set(role.startingStains)
        )
        players[id] = p
        playerOrder.append(id)
        pushFeed("\(displayName) 进入了山庄大厅（饰演：\(role.title)·\(role.name)）")
        return true
    }

    public func disconnectPlayer(id: String) {
        if phase == .lobby {
            players.removeValue(forKey: id)
            playerOrder.removeAll { $0 == id }
        } else if var p = players[id] {
            p.isConnected = false
            players[id] = p
        }
    }

    // MARK: - Command Handling

    public func handleCommand(_ cmd: GameCommand, from playerId: String) -> CommandOutcome {
        switch cmd {
        case .join(let name):
            let ok = registerPlayer(id: playerId, displayName: name, isHost: playerOrder.isEmpty)
            return CommandOutcome(accepted: ok, message: ok ? "已加入" : "房间已满或对局已开始")

        case .setPaceMode(let mode):
            guard phase == .lobby else { return CommandOutcome(accepted: false, message: "对局中无法切换节奏") }
            paceMode = mode
            return CommandOutcome(accepted: true, message: "已切换节奏：\(mode.displayName)")

        case .setNightModifier(let modifier):
            guard phase == .lobby else { return CommandOutcome(accepted: false, message: "对局中无法切换词条") }
            configuredModifier = modifier
            let desc = modifier.map { "\($0.icon) \($0.title)" } ?? "🎲 每局随机词条"
            return CommandOutcome(accepted: true, message: "已设置变异夜：\(desc)")

        case .startMatch(let fillWithBots):
            return startMatch(requestedBy: playerId, fillWithBots: fillWithBots)

        case .returnToLobby:
            return resetToLobby()

        case .voteDetective(let targetId):
            return handleVoteDetective(voterId: playerId, targetId: targetId)

        case .move(let dx, let dy):
            return handleMove(playerId: playerId, dx: dx, dy: dy)

        case .setPosition(let x, let y, let angle):
            return handleSetPosition(playerId: playerId, x: x, y: y, facingAngle: angle)

        case .toggleDoor(let doorId, let lock):
            return handleToggleDoor(playerId: playerId, doorId: doorId, lock: lock)

        case .pickupItem(let itemId):
            return handlePickupItem(playerId: playerId, itemId: itemId)

        case .dropItem(let itemId):
            return handleDropItem(playerId: playerId, itemId: itemId)

        case .stashItem(let itemId, let containerId):
            return handleStashItem(playerId: playerId, itemId: itemId, containerId: containerId)

        case .takeItemFromContainer(let itemId, let containerId):
            return handleTakeItem(playerId: playerId, itemId: itemId, containerId: containerId)

        case .plantItemOnPlayer(let itemId, let targetId):
            return handlePlantOnPlayer(playerId: playerId, itemId: itemId, targetId: targetId)

        case .burnItem(let itemId, let fixtureId):
            return handleBurnItem(playerId: playerId, itemId: itemId, fixtureId: fixtureId)

        case .deliverItem(let itemId, let fixtureId):
            return handleDeliverItem(playerId: playerId, itemId: itemId, fixtureId: fixtureId)

        case .wipeDecal(let decalId):
            return handleWipeDecal(playerId: playerId, decalId: decalId)

        case .wipeSelfBlood:
            return handleWipeSelfBlood(playerId: playerId)

        case .toggleHide(let containerId):
            return handleToggleHide(playerId: playerId, containerId: containerId)

        case .swapShoes(let fixtureId):
            return handleSwapShoes(playerId: playerId, fixtureId: fixtureId)

        case .tamperClock(let fixtureId):
            return handleTamperClock(playerId: playerId, fixtureId: fixtureId)

        case .togglePower(let fixtureId):
            return handleTogglePower(playerId: playerId, fixtureId: fixtureId)

        case .useFakeBlood(let itemId):
            return handleFakeBlood(playerId: playerId, itemId: itemId)

        case .startOrResumeTask:
            return handleStartOrResumeTask(playerId: playerId)

        case .cancelTask:
            if var s = activeTaskSessions[playerId] {
                s.isActivelyChanneling = false
                s.isPausedByWitness = false
                activeTaskSessions[playerId] = s
            }
            return CommandOutcome(accepted: true)

        case .snapPhoto(let targetId):
            return handleSnapPhoto(playerId: playerId, explicitTargetId: targetId)

        case .killPlayer(let targetId):
            return handleKillPlayer(playerId: playerId, targetId: targetId)

        case .ringBell:
            return handleRingBell(playerId: playerId, isFinalVote: false)

        case .sendBlackmail(let targetId, let message):
            return handleBlackmail(playerId: playerId, targetId: targetId, message: message)

        case .demandWithLeverage(let cardId, let demandText, let demandItemTransfer):
            return handleDemandWithLeverage(playerId: playerId, cardId: cardId, demandText: demandText, demandItemTransfer: demandItemTransfer, demandSilence: false)

        case .demandSilenceWithLeverage(let cardId, let demandText):
            return handleDemandWithLeverage(playerId: playerId, cardId: cardId, demandText: demandText, demandItemTransfer: false, demandSilence: true)

        case .respondBlackmailOffer(let offerId, let accept):
            return handleRespondBlackmailOffer(playerId: playerId, offerId: offerId, accept: accept)

        case .tearLeverageCard(let cardId):
            return handleTearLeverageCard(playerId: playerId, cardId: cardId)

        case .presentLeverageCard(let cardId, let slogan):
            return handlePresentLeverageCard(playerId: playerId, cardId: cardId, slogan: slogan)

        case .proposePact(let targetId):
            return handleProposePact(playerId: playerId, targetId: targetId)

        case .respondPact(let pactId, let accept):
            return handleRespondPact(playerId: playerId, pactId: pactId, accept: accept)

        case .struggleLastBreath:
            return handleStruggleLastBreath(playerId: playerId)

        case .presentEvidence(let itemId, let targetId, let slogan):
            return handlePresentEvidence(playerId: playerId, itemId: itemId, targetId: targetId, slogan: slogan)

        case .objectEvidence(let presentedId, let counterItemId, let slogan):
            return handleObjectEvidence(playerId: playerId, presentedId: presentedId, counterItemId: counterItemId, slogan: slogan)

        case .detectiveSearch(let targetId):
            return handleDetectiveSearch(playerId: playerId, targetId: targetId)

        case .voteImpeachDetective:
            return handleImpeach(playerId: playerId)

        case .castVote(let targetId):
            return handleCastVote(playerId: playerId, targetId: targetId)

        case .ghostHaunt(let fixtureId):
            return handleGhostHaunt(playerId: playerId, fixtureId: fixtureId)

        case .smearFakeBlood(let itemId, let overApplied):
            return handleSmearFakeBlood(playerId: playerId, itemId: itemId, overApplied: overApplied)

        case .equipFakeShoeCover(let fixtureId):
            return handleEquipFakeShoeCover(playerId: playerId, fixtureId: fixtureId)

        case .tamperPolaroid(let cardId, let fakeRoomName, let fakeActLabel, let offsetX, let offsetY, let rotation):
            return handleTamperPolaroid(playerId: playerId, cardId: cardId, fakeRoomName: fakeRoomName, fakeActLabel: fakeActLabel, offsetX: offsetX, offsetY: offsetY, rotation: rotation)

        case .inspectEvidence(let presentedId):
            return handleInspectEvidence(playerId: playerId, presentedId: presentedId)

        case .tearPolaroidSticker(let presentedId):
            return handleTearPolaroidSticker(playerId: playerId, presentedId: presentedId)

        case .ghostTugDoor(let doorId, let hold):
            return handleGhostTugDoor(playerId: playerId, doorId: doorId, hold: hold)

        case .ghostThrowPaperPlane(let angle, let power, let templateIndex):
            return handleGhostThrowPaperPlane(playerId: playerId, angle: angle, power: power, templateIndex: templateIndex)

        case .ghostBooNearest:
            return handleGhostBooNearest(playerId: playerId)

        case .placeGhostBet(let kind):
            return handlePlaceGhostBet(playerId: playerId, kind: kind)

        case .jailVentPass(let itemId):
            return handleJailVentPass(playerId: playerId, itemId: itemId)

        case .dragPlantOrDrop(let itemId, let worldX, let worldY):
            return handleDragPlantOrDrop(playerId: playerId, itemId: itemId, worldX: worldX, worldY: worldY)

        case .scrubDecal(let decalId, let amount):
            return handleScrubDecal(playerId: playerId, decalId: decalId, amount: amount)

        case .advanceTaskProgress(let delta, let sloppy):
            return handleAdvanceTaskProgress(playerId: playerId, delta: delta, sloppy: sloppy)

        case .snapPhotoAimed(let worldX, let worldY):
            return handleSnapPhotoAimed(playerId: playerId, worldX: worldX, worldY: worldY)

        case .linkEvidencePair(let presentedIdA, let presentedIdB):
            return handleLinkEvidencePair(playerId: playerId, presentedIdA: presentedIdA, presentedIdB: presentedIdB)

        case .forceInspectEvidence(let presentedId):
            return handleForceInspectEvidence(playerId: playerId, presentedId: presentedId)

        case .tossDistraction(let worldX, let worldY):
            return handleTossDistraction(playerId: playerId, worldX: worldX, worldY: worldY)

        case .ghostSendFactPlane(let factId, let useTruth, let chosenRoomName, let angle, let power):
            return handleGhostSendFactPlane(playerId: playerId, factId: factId, useTruth: useTruth, chosenRoomName: chosenRoomName, angle: angle, power: power)

        case .shareGhostRumor(let rumorId):
            return handleShareGhostRumor(playerId: playerId, rumorId: rumorId)

        case .setActionUrgency(let urgency):
            return handleSetActionUrgency(playerId: playerId, urgency: urgency)

        case .proposeContract(let counterpartyId, let stakeItemId, let conditionKind, let targetPlayerId):
            return handleProposeContract(playerId: playerId, counterpartyId: counterpartyId, stakeItemId: stakeItemId, conditionKind: conditionKind, targetPlayerId: targetPlayerId)

        case .respondContract(let contractId, let accept):
            return handleRespondContract(playerId: playerId, contractId: contractId, accept: accept)

        case .inspectEntityTraces(let category, let entityId):
            return handleInspectEntityTraces(playerId: playerId, category: category, entityId: entityId)

        case .scrubEntityTraces(let category, let entityId):
            return handleScrubEntityTraces(playerId: playerId, category: category, entityId: entityId)

        case .compareLineage(let catA, let idA, let catB, let idB):
            return handleCompareLineage(playerId: playerId, catA: catA, idA: idA, catB: catB, idB: idB)

        case .relaySignal(let signalId, let intent, let overrideRoomId):
            return handleRelaySignal(playerId: playerId, signalId: signalId, intent: intent, overrideRoomId: overrideRoomId)

        case .startActionChannel(let kind, let targetCategory, let targetId):
            return handleStartActionChannel(playerId: playerId, kind: kind, targetCategory: targetCategory, targetId: targetId)

        case .cancelActionChannel:
            return handleCancelActionChannel(playerId: playerId)

        case .setFacing(let angle):
            return handleSetFacing(playerId: playerId, angle: angle)
        }
    }

    // MARK: - Simulation Tick (20 Hz)

    public func tick(dt: Double) {
        seq += 1
        guard phase != .lobby && phase != .replaySummary else { return }

        matchTime += dt
        if phaseTimer > 0 { phaseTimer = max(0, phaseTimer - dt) }
        if !soundRipples.isEmpty {
            soundRipples.removeAll { matchTime >= $0.expiresAt }
        }
        // Universal entropy cooling + per-player stress + entity surface-trace decay
        if phase == .freeRoam || phase == .roundtable {
            matchEntropy = EntropyEngine.passiveStep(current: matchEntropy, dt: dt)
            let deadPositions = players.values.filter { $0.status == .dead }.map { Point2D(x: $0.x, y: $0.y) }
            for pid in playerOrder {
                guard var pl = players[pid], pl.status == .alive else { continue }
                let nearBody = deadPositions.contains { $0.distance(to: Point2D(x: pl.x, y: pl.y)) <= 135.0 }
                pl.stress = RiskRewardEngine.stepStress(current: pl.stress, urgency: pl.urgency, isBlackout: isBlackout, nearDanger: nearBody, dt: dt)
                pl.focus = ScarcityEngine.stepRecovery(current: pl.focus, urgency: pl.urgency, isBlackout: isBlackout, dt: dt)
                players[pid] = pl
            }
            if !entityTraces.isEmpty {
                var nextTraces: [String: [SurfaceTrace]] = [:]
                for (k, v) in entityTraces {
                    let decayed = ContactTransferEngine.decay(v, dt: dt)
                    if !decayed.isEmpty { nextTraces[k] = decayed }
                }
                entityTraces = nextTraces
            }
            if !entityLineages.isEmpty {
                var nextLineages: [String: [TraceSample]] = [:]
                for (k, samples) in entityLineages {
                    let aged = ForensicLineageEngine.stepFreshness(samples, dt: dt, entropy: matchEntropy)
                    if !aged.isEmpty { nextLineages[k] = aged }
                }
                entityLineages = nextLineages
            }
        }
        // Universal map-agnostic trace decay (footprints & fake trails fade over time unless scrubbed)
        if phase == .freeRoam && !decals.isEmpty {
            let entMod = EntropyEngine.modifiers(for: matchEntropy)
            var remainingDecals: [DecalRecord] = []
            remainingDecals.reserveCapacity(decals.count)
            for var d in decals {
                let rate = SensorySystem.decalDecayPerSecond(kind: d.kind, isFakeFootprint: d.isFakeFootprint) * nightModifier.decalDecayMultiplier * entMod.decalDecayMultiplier
                d.opacity -= rate * dt
                if d.opacity > 0.10 {
                    remainingDecals.append(d)
                }
            }
            decals = remainingDecals
        }

        if let end = announcementEndsAt as Double?, matchTime >= end {
            activeAnnouncement = nil
        }

        // Door lock auto-expirations
        for (id, var door) in doors {
            if let exp = door.lockExpiresAt, matchTime >= exp {
                door.isLocked = false
                door.lockExpiresAt = nil
                doors[id] = door
            }
        }

        // Blackout & Lightning flashes
        if isBlackout {
            if matchTime >= blackoutEndsAt {
                isBlackout = false
                isLightningFlash = false
                pendingLightningTimes.removeAll()
                announce("啪！山庄备用电源恢复，灯光重新亮起！")
            } else {
                if let nextFlash = pendingLightningTimes.first, matchTime >= nextFlash {
                    pendingLightningTimes.removeFirst()
                    isLightningFlash = true
                    lightningTimer = 0.25
                    recordHighlight(kind: "lightning", actor: nil, target: nil, item: nil, x: scenario.map.worldWidth * 0.5, y: scenario.map.worldHeight * 0.5)
                }
                if isLightningFlash {
                    lightningTimer -= dt
                    if lightningTimer <= 0 {
                        isLightningFlash = false
                    }
                }
            }
        }

        // Record replay snapshots every 0.5s
        if matchTime - lastReplayFrameTime >= 0.5 {
            lastReplayFrameTime = matchTime
            recordReplayFrame()
        }

        // Clean up expired last-breath windows
        for (vid, lb) in lastBreathSessions where matchTime >= lb.expiresAt {
            lastBreathSessions.removeValue(forKey: vid)
        }

        // Physical paper plane flight & collision delivery
        if phase == .freeRoam {
            advancePaperPlanes(dt: dt)
            advanceDoorTugs(dt: dt)
            advanceActiveTasks(dt: dt)
            advanceActionChannels(dt: dt)
        }

        switch phase {
        case .introElectDetective:
            if phaseTimer <= 0 {
                finalizeDetectiveElection()
            }

        case .freeRoam:
            updateCurrentActAndTwist()
            checkScheduledEvents()
            if phaseTimer <= 0 {
                announce("警笛声响起！天亮前只剩最后一次圆桌庭审！")
                _ = handleRingBell(playerId: playerOrder.first ?? "", isFinalVote: true, force: true)
            }

        case .roundtable:
            if let rt = roundtable, matchTime >= rt.phaseEndsAt {
                finalizeRoundtableVote()
            }

        case .lobby, .replaySummary:
            break
        }
    }

    // MARK: - Snapshot Generation (Anti-Cheat Visibility Filtered)

    /// Physical tell shown over someone you can see, while they are channeling. Not their task title.
    private func witnessedAct(for actor: PlayerState) -> String? {
        guard actor.status == .alive,
              let session = activeTaskSessions[actor.id],
              session.isActivelyChanneling,
              let phrase = actor.assignedObjective?.looksSuspiciousBecause,
              !phrase.isEmpty else {
            return nil
        }
        return phrase
    }

    public func snapshot(for recipientId: String) -> GameSnapshot {
        let recipient = players[recipientId]
        let isOmniView = (phase == .lobby || phase == .introElectDetective || phase == .roundtable || phase == .replaySummary || recipient?.status == .dead || recipient?.status == .jailed)
        let visionRadius: Double = isBlackout ? (isLightningFlash ? 1800 : 138) : 310
        let origin = recipient.map { Point2D(x: $0.x, y: $0.y) } ?? scenario.map.roundtableAnchor
        let dynWalls = activeWalls()
        let viewerFacing = (isLightningFlash ? nil : recipient?.facingAngle)

        // Visible players
        var playerViews: [PlayerView] = []
        var silhouettes: [SilhouetteBlip] = []

        for pid in playerOrder {
            guard let p = players[pid] else { continue }
            let isSelf = (pid == recipientId)
            let pPos = Point2D(x: p.x, y: p.y)
            let hasLOS: Bool
            if isOmniView || isSelf {
                hasLOS = true
            } else if let face = viewerFacing {
                hasLOS = VisibilitySystem.hasLineOfSight(from: origin, to: pPos, maxRadius: visionRadius, walls: dynWalls, facingAngle: face)
            } else {
                hasLOS = VisibilitySystem.hasLineOfSight(from: origin, to: pPos, maxRadius: visionRadius, walls: dynWalls)
            }
            let carried = items.values.filter { $0.location == .player(playerId: pid) }.map(\.id).sorted()

            if isBlackout && isLightningFlash && !isSelf && p.status == .alive && !isOmniView {
                // During lightning flash reveal anonymous silhouettes only!
                silhouettes.append(SilhouetteBlip(
                    x: p.x,
                    y: p.y,
                    carryingItem: carried.contains(where: { items[$0]?.tags.contains("bloody") == true || items[$0]?.tags.contains("stolenCandidate") == true }),
                    facingRight: cos(p.facingAngle) >= 0
                ))
            }

            if hasLOS || isSelf || p.status != .alive {
                let panicking = (activeTaskSessions[pid]?.isPausedByWitness == true)
                playerViews.append(PlayerView(
                    id: p.id,
                    displayName: p.displayName,
                    roleId: p.roleId,
                    isBot: p.isBot,
                    isHost: p.isHost,
                    isDetective: p.isDetective,
                    isKillerRevealed: (isSelf && p.isKiller) || phase == .replaySummary,
                    status: p.status,
                    x: p.x,
                    y: p.y,
                    facingAngle: p.facingAngle,
                    roomId: p.roomId,
                    shoeType: p.shoeType,
                    stains: Array(p.stains).sorted { $0.rawValue < $1.rawValue },
                    isHidden: p.hidingInContainerId != nil,
                    isPanicking: panicking,
                    hidingInContainerId: isSelf ? p.hidingInContainerId : nil,
                    score: p.score,
                    assignedObjective: (isSelf || phase == .replaySummary) ? p.assignedObjective : nil,
                    objectiveCompleted: p.objectiveCompleted,
                    bonusObjective: (isSelf || phase == .replaySummary) ? p.bonusObjective : nil,
                    bonusCompleted: p.bonusCompleted,
                    silencedAgainstPlayerIds: (isSelf || phase == .replaySummary || phase == .roundtable) ? Array(p.silencedAgainstPlayerIds).sorted() : [],
                    visibleAct: isSelf ? nil : witnessedAct(for: p),
                    carriedItemIds: (isSelf || phase == .replaySummary || (roundtable != nil && items.values.contains { $0.location == .player(playerId: pid) && $0.isEvidenceRevealed })) ? carried : [],
                    fakeShoeType: isSelf ? p.fakeShoeType : nil,
                    fakeFootprintCharge: isSelf ? p.fakeFootprintCharge : 0,
                    isSpooked: p.spookedUntil > matchTime,
                    ghostBet: (isSelf || phase == .replaySummary) ? p.ghostBet : nil,
                    ghostPrankPoints: p.stats.ghostPrankPoints,
                    credibility: p.credibility,
                    urgency: isSelf ? p.urgency : .normal,
                    stress: isSelf ? p.stress : 0.0,
                    traceKinds: (entityTraces[ContactTransferEngine.entityKey(category: "player", id: p.id)] ?? []).map(\.displayName),
                    focus: isSelf ? p.focus : ScarcityEngine.maxFocus,
                    crowdHeat: (phase == .roundtable) ? GroupDynamicsEngine.targetHeat(for: p.id, state: groupDynamics) : 0.0,
                    lineageColorHex: lineageColor(for: ContactTransferEngine.entityKey(category: "player", id: p.id)),
                    activeChannelProgress: (phase == .freeRoam && p.status == .alive) ? activeActionChannels[p.id]?.progress : nil,
                    activeChannelKind: (phase == .freeRoam && p.status == .alive) ? activeActionChannels[p.id]?.kind : nil
                ))
            } else {
                // In roundtable/lobby we always include all players; during freeRoam keep minimal roster entry off-screen hidden
                playerViews.append(PlayerView(
                    id: p.id,
                    displayName: p.displayName,
                    roleId: p.roleId,
                    isBot: p.isBot,
                    isHost: p.isHost,
                    isDetective: p.isDetective,
                    isKillerRevealed: false,
                    status: p.status,
                    x: -999,
                    y: -999,
                    facingAngle: 0,
                    roomId: "unknown",
                    shoeType: p.shoeType,
                    stains: [],
                    isHidden: true,
                    isPanicking: false,
                    hidingInContainerId: nil,
                    score: 0,
                    assignedObjective: nil,
                    objectiveCompleted: false,
                    bonusObjective: nil,
                    bonusCompleted: false,
                    silencedAgainstPlayerIds: [],
                    visibleAct: nil,
                    carriedItemIds: [],
                    fakeShoeType: nil,
                    fakeFootprintCharge: 0,
                    isSpooked: false,
                    ghostBet: nil,
                    ghostPrankPoints: 0,
                    credibility: (phase == .roundtable || phase == .replaySummary) ? p.credibility : FactEngine.maxCredibility,
                    urgency: .normal,
                    stress: 0.0,
                    traceKinds: [],
                    focus: ScarcityEngine.maxFocus,
                    crowdHeat: (phase == .roundtable) ? GroupDynamicsEngine.targetHeat(for: p.id, state: groupDynamics) : 0.0,
                    lineageColorHex: nil,
                    activeChannelProgress: nil,
                    activeChannelKind: nil
                ))
            }
        }

        // Visible items (always include self inventory + revealed evidence + floor items inside LOS)
        let visibleItems: [EvidenceItem] = items.values.filter { item in
            if phase == .replaySummary || phase == .roundtable { return item.isEvidenceRevealed || item.location == .player(playerId: recipientId) || isFloorItem(item) }
            switch item.location {
            case .player(let pid):
                return pid == recipientId || item.isEvidenceRevealed
            case .floor(_, let ix, let iy):
                if isOmniView { return true }
                if let face = viewerFacing {
                    return VisibilitySystem.hasLineOfSight(from: origin, to: Point2D(x: ix, y: iy), maxRadius: visionRadius, walls: dynWalls, facingAngle: face)
                }
                return VisibilitySystem.hasLineOfSight(from: origin, to: Point2D(x: ix, y: iy), maxRadius: visionRadius, walls: dynWalls)
            case .container(let cid):
                guard let c = scenario.map.containers.first(where: { $0.id == cid }) else { return false }
                return isOmniView || origin.distance(to: Point2D(x: c.x, y: c.y)) <= interactRange + 20
            case .destroyed:
                return item.isEvidenceRevealed
            }
        }.sorted { $0.id < $1.id }

        let visibleDecals = decals.filter { d in
            if isOmniView { return true }
            if let face = viewerFacing {
                return VisibilitySystem.hasLineOfSight(from: origin, to: Point2D(x: d.x, y: d.y), maxRadius: visionRadius, walls: dynWalls, facingAngle: face)
            }
            return VisibilitySystem.hasLineOfSight(from: origin, to: Point2D(x: d.x, y: d.y), maxRadius: visionRadius, walls: dynWalls)
        }

        let myNotes = privateMessages.filter { $0.toPlayerId == recipientId || $0.fromPlayerId == recipientId }
        let myLeverageCards = leverageCards.filter { card in
            card.holderId == recipientId || card.isPresented || phase == .replaySummary
        }
        let myOffers = blackmailOffers.filter { $0.fromPlayerId == recipientId || $0.toPlayerId == recipientId }
        let myPacts = secretPacts.filter { $0.proposerId == recipientId || $0.targetId == recipientId || phase == .replaySummary }
        let myAllyBeacons: [AllyBeacon] = myPacts.compactMap { pact -> AllyBeacon? in
            guard pact.status == "active" else { return nil }
            let allyId = (pact.proposerId == recipientId) ? pact.targetId : pact.proposerId
            guard allyId != recipientId, let ally = players[allyId], ally.status == .alive else { return nil }
            let roomName = scenario.map.rooms.first(where: { $0.id == ally.roomId })?.name ?? ally.roomId
            return AllyBeacon(
                id: ally.id,
                playerName: ally.displayName,
                roomId: ally.roomId,
                roomName: roomName,
                x: ally.x,
                y: ally.y,
                isPanicking: activeTaskSessions[ally.id]?.isPausedByWitness == true
            )
        }
        let myLastBreath = lastBreathSessions[recipientId].flatMap { $0.expiresAt > matchTime ? $0 : nil }

        let killerTip: String? = (recipient?.isKiller == true)
            ? "你是真凶！擦血、偷塞凶器、拉闸黑灯行凶——别忘了也可以拉个盟友再反手背刺！"
            : nil

        let myGuidance: ObjectiveGuidance? = (phase == .freeRoam && recipient?.status == .alive) ? resolveGuidance(for: recipientId) : nil
        let myProgress: ActiveTaskProgress? = {
            guard phase == .freeRoam, let s = activeTaskSessions[recipientId], recipient?.objectiveCompleted == false else { return nil }
            return ActiveTaskProgress(
                objectiveId: s.objectiveId,
                title: s.title,
                progress: min(1.0, max(0.0, s.progress)),
                isActivelyChanneling: s.isActivelyChanneling,
                isPausedByWitness: s.isPausedByWitness,
                witnessCount: s.witnessCount,
                targetX: s.targetX,
                targetY: s.targetY
            )
        }()

        let remTime: Double
        if let rt = roundtable, phase == .roundtable {
            remTime = max(0, rt.phaseEndsAt - matchTime)
        } else {
            remTime = phaseTimer
        }

        let eavesdropping = (phase == .freeRoam && recipient?.status == .alive)
            ? SensorySystem.isNearLockedDoor(pos: origin, doorDefs: scenario.map.doors, doorStates: doors)
            : false
        let distractionCD = recipient.map { max(0.0, 12.0 - (matchTime - $0.lastDistractionTime)) } ?? 0.0
        let ghostOffer: GhostFactOffer? = {
            guard phase == .freeRoam, let v = recipient, (v.status == .dead || v.status == .jailed) else { return nil }
            return buildGhostFactOffer()
        }()
        let myRumors: [GhostRumorNote] = ghostRumors.filter { $0.recipientId == recipientId }

        let entMod = EntropyEngine.modifiers(for: matchEntropy)
        let obsFacts: [ObservedFact] = worldFacts.suffix(6).map { fact in
            let fPos: Point2D = {
                if let r = scenario.map.rooms.first(where: { $0.id == fact.roomId }) {
                    let rect = r.worldRect(tileSize: scenario.map.tileSize)
                    return Point2D(x: (rect.minX + rect.maxX) * 0.5, y: (rect.minY + rect.maxY) * 0.5)
                }
                return origin
            }()
            let dist = origin.distance(to: fPos)
            let occ = !isOmniView && SensorySystem.checkAudibility(origin: fPos, listener: origin, radius: 9999, doorDefs: scenario.map.doors, doorStates: doors).throughClosedDoor
            return ObservationEngine.filterFact(
                fact,
                observerId: recipientId,
                distance: dist,
                isOccluded: occ,
                isDark: isBlackout,
                observerStress: recipient?.stress ?? 0,
                observerCredibility: recipient?.credibility ?? FactEngine.maxCredibility,
                entropy: matchEntropy
            )
        }
        let visibleContracts: [UniversalContract] = universalContracts.filter {
            phase == .roundtable || phase == .replaySummary || $0.proposerId == recipientId || $0.counterpartyId == recipientId
        }
        var traceSummary: [String: [String]] = [:]
        let maxTraceViewDist = interactRange * 1.65
        for (k, traces) in entityTraces where !traces.isEmpty {
            let parts = k.split(separator: ":", maxSplits: 1).map(String.init)
            let cat = parts.first ?? ""
            let eid = parts.count > 1 ? parts[1] : k
            let canSee: Bool
            if phase == .replaySummary || isOmniView {
                canSee = true
            } else if phase == .roundtable {
                // In court, only your own traces or revealed/held items & living attendees' visible hands are listed
                canSee = (cat == "player" && eid == recipientId)
                    || (cat == "item" && (items[eid]?.location == .player(playerId: recipientId) || items[eid]?.isEvidenceRevealed == true))
            } else if cat == "player" {
                if eid == recipientId {
                    canSee = true
                } else if let other = players[eid], other.hidingInContainerId == nil {
                    let otherPos = Point2D(x: other.x, y: other.y)
                    let losOK: Bool
                    if let face = viewerFacing {
                        losOK = VisibilitySystem.hasLineOfSight(from: origin, to: otherPos, maxRadius: maxTraceViewDist, walls: dynWalls, facingAngle: face)
                    } else {
                        losOK = VisibilitySystem.hasLineOfSight(from: origin, to: otherPos, maxRadius: maxTraceViewDist, walls: dynWalls)
                    }
                    canSee = origin.distance(to: otherPos) <= maxTraceViewDist && losOK
                } else {
                    canSee = false
                }
            } else if cat == "item", let item = items[eid] {
                switch item.location {
                case .player(let pid):
                    canSee = (pid == recipientId)
                case .floor(_, let ix, let iy):
                    canSee = origin.distance(to: Point2D(x: ix, y: iy)) <= maxTraceViewDist
                default:
                    canSee = false
                }
            } else if let pos = entityWorldPosition(category: cat, entityId: eid) {
                canSee = origin.distance(to: pos) <= maxTraceViewDist
            } else {
                canSee = false
            }
            if canSee {
                traceSummary[k] = traces.map(\.displayName)
            }
        }

        let myKey = ContactTransferEngine.entityKey(category: "player", id: recipientId)
        let visibleKeys = Array(traceSummary.keys)
        var matchedKeys = Set<String>()
        for i in 0..<visibleKeys.count {
            let kA = visibleKeys[i]
            guard let sA = entityLineages[kA], !sA.isEmpty else { continue }
            for j in (i + 1)..<visibleKeys.count {
                let kB = visibleKeys[j]
                guard let sB = entityLineages[kB], !sB.isEmpty else { continue }
                if let match = ForensicLineageEngine.compare(samplesA: sA, samplesB: sB), match.isSameSource {
                    matchedKeys.insert(kA)
                    matchedKeys.insert(kB)
                }
            }
            if kA != myKey, let mine = entityLineages[myKey], !mine.isEmpty,
               let match = ForensicLineageEngine.compare(samplesA: mine, samplesB: sA), match.isSameSource {
                matchedKeys.insert(kA)
                matchedKeys.insert(myKey)
            }
        }
        let visibleSignals = diffusedSignals.suffix(8).filter { sig in
            phase == .roundtable || phase == .replaySummary || sig.chain.contains(recipientId) || sig.originObserverId == recipientId
        }

        return GameSnapshot(
            seq: seq,
            scenarioId: scenario.id,
            phase: phase,
            paceMode: paceMode,
            currentAct: currentAct,
            nightModifier: nightModifier,
            matchTime: matchTime,
            displayedClockTime: matchTime + clockOffsetSec,
            remainingPhaseTime: remTime,
            clockOffsetSec: clockOffsetSec,
            isBlackout: isBlackout,
            isLightningFlash: isLightningFlash,
            activeAnnouncement: activeAnnouncement,
            recipientPlayerId: recipientId,
            players: playerViews,
            items: visibleItems,
            doors: scenario.map.doors.compactMap { doors[$0.id] },
            decals: visibleDecals,
            silhouettes: silhouettes,
            allyBeacons: myAllyBeacons,
            roundtable: roundtable,
            privateMessages: myNotes,
            leverageCards: myLeverageCards,
            blackmailOffers: myOffers,
            secretPacts: myPacts,
            lastBreath: myLastBreath,
            detectiveVotes: detectiveVotes,
            killerSecretTip: killerTip,
            taskGuidance: myGuidance,
            activeTaskProgress: myProgress,
            paperPlanes: paperPlanes,
            doorTugs: Array(doorTugs.values),
            soundRipples: SensorySystem.visibleRipples(
                ripples: soundRipples,
                listenerPos: origin,
                isOmniListener: isOmniView,
                doorDefs: scenario.map.doors,
                doorStates: doors,
                radiusMultiplier: nightModifier.soundRadiusMultiplier * entMod.soundMultiplier,
                isEavesdropping: eavesdropping
            ),
            factCount: worldFacts.count,
            isEavesdropping: eavesdropping,
            distractionCooldownRemaining: distractionCD,
            ghostFactOffer: ghostOffer,
            ghostRumors: myRumors,
            entropyValue: matchEntropy,
            entropyPhase: EntropyEngine.phase(for: matchEntropy),
            observedFacts: obsFacts,
            contracts: visibleContracts,
            traceSummaryByKey: traceSummary,
            diffusedSignals: Array(visibleSignals),
            anchoredTargetId: (phase == .roundtable) ? groupDynamics.anchoredTargetId : nil,
            matchedLineageKeys: Array(matchedKeys).sorted(),
            activeChannel: activeActionChannels[recipientId],
            impossibleTransitPlayerIds: impossibleTransitPlayerIds(),
            replay: phase == .replaySummary ? lastReplay : nil,
            feedMessages: Array(feedMessages.suffix(8))
        )
    }

    // MARK: - Setup & Reset

    private static func buildInitialEntities(from scenario: ScenarioPack) -> (
        items: [String: EvidenceItem],
        doors: [String: DoorState],
        decals: [DecalRecord],
        nextDecalID: Int
    ) {
        var items: [String: EvidenceItem] = [:]
        for def in scenario.meta.items {
            let loc: ItemLocation
            switch def.initialLocation {
            case .floor(let rid, let x, let y):
                loc = .floor(roomId: rid, x: x, y: y)
            case .container(let cid):
                loc = .container(containerId: cid)
            case .playerRole:
                loc = .floor(roomId: scenario.meta.victim.roomId, x: scenario.meta.victim.x, y: scenario.meta.victim.y)
            }
            items[def.id] = EvidenceItem(
                id: def.id,
                name: def.name,
                description: def.description,
                kind: def.kind,
                location: loc,
                tags: Set(def.tags),
                trueOwnerId: def.trueOwnerId,
                lastTouchedBy: nil,
                colorHex: def.colorHex
            )
        }

        var doors: [String: DoorState] = [:]
        for d in scenario.map.doors {
            doors[d.id] = DoorState(id: d.id, isLocked: d.initiallyLocked, lockExpiresAt: nil)
        }

        var decals: [DecalRecord] = []
        var nextID = 1
        for d in scenario.meta.initialDecals {
            decals.append(DecalRecord(
                id: nextID, x: d.x, y: d.y, angle: 0,
                colorHex: d.colorHex, shoeType: d.shoeType, kind: d.kind, opacity: 1.0, createdAt: 0
            ))
            nextID += 1
        }
        return (items, doors, decals, nextID)
    }

    private func resetWorldEntities() {
        let built = Self.buildInitialEntities(from: scenario)
        items = built.items
        doors = built.doors
        decals = built.decals
        nextDecalID = built.nextDecalID
    }

    private func resetToLobby() -> CommandOutcome {
        phase = .lobby
        currentAct = .act1Quiet
        betrayalCount = 0
        matchTime = 0
        freeRoamStartTime = 0
        phaseTimer = 0
        clockOffsetSec = 0
        isBlackout = false
        isLightningFlash = false
        pendingLightningTimes.removeAll()
        triggeredEventIDs.removeAll()
        detectiveVotes.removeAll()
        roundtable = nil
        privateMessages.removeAll()
        leverageCards.removeAll()
        blackmailOffers.removeAll()
        secretPacts.removeAll()
        lastBreathSessions.removeAll()
        paperPlanes.removeAll()
        doorTugs.removeAll()
        lastPhotoTime.removeAll()
        activeTaskSessions.removeAll()
        replayFrames.removeAll()
        replayHighlights.removeAll()
        lastReplay = nil
        lastReplayFrameTime = -10
        resetWorldEntities()

        // Remove bots on return to lobby so fresh humans can join
        let humans = playerOrder.filter { players[$0]?.isBot == false }
        playerOrder = humans
        var kept: [String: PlayerState] = [:]
        for (idx, pid) in humans.enumerated() {
            guard var p = players[pid] else { continue }
            let role = scenario.meta.roles[idx % scenario.meta.roles.count]
            let spawn = scenario.map.spawnPoints[idx % max(1, scenario.map.spawnPoints.count)]
            p.roleId = role.id
            p.isKiller = false
            p.isDetective = false
            p.status = .alive
            p.x = spawn.x
            p.y = spawn.y
            p.roomId = spawn.roomId
            p.shoeType = role.shoeType
            p.stains = Set(role.startingStains)
            p.hidingInContainerId = nil
            p.objectiveCompleted = false
            p.bonusObjective = nil
            p.bonusCompleted = false
            p.silencedAgainstPlayerIds = []
            p.fakeShoeType = nil
            p.fakeFootprintCharge = 0
            p.spookedUntil = -999
            p.ghostBet = nil
            p.lastGhostDoorTime = -999
            p.lastGhostPlaneTime = -999
            p.lastGhostScareTime = -999
            p.lastDistractionTime = -999
            p.credibility = FactEngine.maxCredibility
            p.urgency = .normal
            p.stress = 0.0
            p.focus = ScarcityEngine.startingFocus
            p.score = 0
            p.stats = PlayerStats()
            kept[pid] = p
        }
        players = kept
        soundRipples = []
        worldFacts = []
        nextFactID = 1
        ghostRumors = []
        entityTraces = [:]
        entityLineages = [:]
        groupDynamics = GroupDynamicsState()
        diffusedSignals = []
        lastDominoTime = [:]
        dominoTriggerCount = 0
        activeActionChannels.removeAll()
        matchEntropy = 10.0
        peakEntropy = 10.0
        universalContracts = []
        contractBreachCount = 0
        contractFulfilledCount = 0
        traceTransferEvents = 0
        pushFeed("已返回大厅，等待下一局开始。")
        return CommandOutcome(accepted: true)
    }

    private func startMatch(requestedBy: String, fillWithBots: Bool) -> CommandOutcome {
        guard phase == .lobby else { return CommandOutcome(accepted: false, message: "对局已在进行中") }
        guard !playerOrder.isEmpty else { return CommandOutcome(accepted: false, message: "至少需要 1 名玩家") }

        if fillWithBots {
            var botIdx = 0
            while playerOrder.count < scenario.meta.idealPlayers {
                let botId = "bot_\(botIdx + 1)"
                if players[botId] == nil {
                    let bName = "[AI] \(botNamesPool[botIdx % botNamesPool.count])"
                    registerPlayer(id: botId, displayName: bName, isHost: false, isBot: true)
                }
                botIdx += 1
            }
        }

        guard playerOrder.count >= scenario.meta.minPlayers else {
            return CommandOutcome(accepted: false, message: "人数不足（至少 \(scenario.meta.minPlayers) 人）")
        }

        resetWorldEntities()
        currentMatchId = UUID().uuidString
        nightModifier = configuredModifier ?? (paceMode == .classic ? .classic : (NightModifier.allCases.randomElement() ?? .classic))
        currentAct = .act1Quiet
        betrayalCount = 0
        matchTime = 0
        freeRoamStartTime = 0
        clockOffsetSec = 0
        isBlackout = false
        isLightningFlash = false
        pendingLightningTimes.removeAll()
        triggeredEventIDs.removeAll()
        detectiveVotes.removeAll()
        roundtable = nil
        privateMessages.removeAll()
        leverageCards.removeAll()
        blackmailOffers.removeAll()
        secretPacts.removeAll()
        lastBreathSessions.removeAll()
        lastPhotoTime.removeAll()
        activeTaskSessions.removeAll()
        replayFrames.removeAll()
        replayHighlights.removeAll()
        lastReplay = nil
        lastReplayFrameTime = -10

        // Each person plays one character: that character's own errand, starting in that character's room.
        let shuffledRoles = scenario.meta.roles.shuffled()
        let shuffledBonuses = bonusPool.shuffled()
        for (idx, pid) in playerOrder.enumerated() {
            guard var p = players[pid] else { continue }
            let role = shuffledRoles[idx % shuffledRoles.count]
            p.roleId = role.id
            p.isKiller = false
            p.isDetective = false
            p.status = .alive
            p.x = role.spawnX
            p.y = role.spawnY
            p.roomId = role.spawnRoomId
            p.shoeType = role.shoeType
            p.stains = Set(role.startingStains)
            p.hidingInContainerId = nil
            p.assignedObjective = role.secretObjective
            p.objectiveCompleted = false
            p.bonusObjective = shuffledBonuses[idx % shuffledBonuses.count]
            p.bonusCompleted = false
            p.silencedAgainstPlayerIds = []
            p.footprintCharge = 0
            p.score = 0
            p.stats = PlayerStats()
            players[pid] = p
        }

        // Assign playerRole starting items
        for def in scenario.meta.items {
            if case .playerRole(let rid) = def.initialLocation,
               let owner = players.values.first(where: { $0.roleId == rid }),
               var item = items[def.id] {
                item.location = .player(playerId: owner.id)
                item.lastTouchedBy = owner.id
                items[def.id] = item
            }
        }

        // Modifier: All Knives — every player gets a concealed dagger!
        if nightModifier == .allKnives {
            for pid in playerOrder {
                let knifeId = "modifier_knife_\(pid)"
                items[knifeId] = EvidenceItem(
                    id: knifeId,
                    name: "袖口防身短刀",
                    description: "「全员带刀」变异夜发放：任何人都可以按 [K] 绝境灭口！",
                    kind: "weapon",
                    location: .player(playerId: pid),
                    tags: ["sharp", "incriminating"],
                    trueOwnerId: players[pid]?.roleId,
                    lastTouchedBy: pid,
                    colorHex: "#D0D7DE"
                )
            }
        }

        // Modifier: Fake Blood Party — spawn extra fake blood packs across arbitrary map rooms!
        if nightModifier.extraFakeBloodPacks > 0 {
            let spawnRooms = scenario.map.rooms.filter { !$0.isBasement }.shuffled()
            for idx in 0..<min(nightModifier.extraFakeBloodPacks, spawnRooms.count) {
                let r = spawnRooms[idx]
                let rect = r.worldRect(tileSize: scenario.map.tileSize)
                let packId = "modifier_fakeblood_\(idx)"
                items[packId] = EvidenceItem(
                    id: packId,
                    name: "戏精假血包",
                    description: "「戏精狂欢」词条额外投放：可往任意物品涂抹假血！",
                    kind: "prop",
                    location: .floor(roomId: r.id, x: (rect.minX + rect.maxX) * 0.5 + Double(idx * 18 - 9), y: (rect.minY + rect.maxY) * 0.5),
                    tags: ["fakeBlood"],
                    trueOwnerId: nil,
                    lastTouchedBy: nil,
                    colorHex: "#FF5C8D"
                )
            }
        }

        // Assign Killer(s) randomly & give them subtle bloodSleeve stain initially!
        let killerIDs = Array(playerOrder.shuffled().prefix(scenario.meta.killerCount))
        for kid in killerIDs {
            if var k = players[kid] {
                k.isKiller = true
                k.stains.insert(.bloodSleeve)
                k.footprintCharge = 5
                k.footprintColorHex = "#9E1B1B"
                players[kid] = k
            }
        }

        phase = .introElectDetective
        phaseTimer = (paceMode == .classic) ? scenario.meta.introDurationSec : paceMode.introDurationSec
        let modBanner = nightModifier == .classic ? "" : " · 本局变异夜：\(nightModifier.icon) \(nightModifier.title)"
        announce("雷声炸响！\(scenario.meta.victim.name)倒在血泊中！请推举「主查侦探」\(modBanner)")
        pushFeed("第一幕开始（\(paceMode.displayName)\(modBanner)）：请推举主查侦探。")
        recordReplayFrame()
        return CommandOutcome(accepted: true)
    }

    // MARK: - Action Handlers

    private func handleVoteDetective(voterId: String, targetId: String) -> CommandOutcome {
        guard phase == .introElectDetective else { return CommandOutcome(accepted: false, message: "当前不是推举阶段") }
        guard players[voterId] != nil, players[targetId] != nil else { return CommandOutcome(accepted: false) }
        detectiveVotes[voterId] = targetId
        if detectiveVotes.count >= playerOrder.count {
            finalizeDetectiveElection()
        }
        return CommandOutcome(accepted: true)
    }

    private func finalizeDetectiveElection() {
        var counts: [String: Int] = [:]
        for (_, tid) in detectiveVotes {
            counts[tid, default: 0] += 1
        }
        let maxVotes = counts.values.max() ?? 0
        let tied = counts.filter { $0.value == maxVotes }.map(\.key)
        let chosen = tied.randomElement() ?? playerOrder.randomElement()!

        for pid in playerOrder {
            if var p = players[pid] {
                p.isDetective = (pid == chosen)
                if pid == chosen { p.stats.wasDetective = true }
                players[pid] = p
            }
        }
        phase = .freeRoam
        freeRoamStartTime = matchTime
        freeRoamDurationSec = (paceMode == .classic) ? scenario.meta.matchDurationSec : paceMode.freeRoamDurationSec
        phaseTimer = freeRoamDurationSec
        currentAct = .act1Quiet
        let name = players[chosen]?.displayName ?? "神秘人"
        announce("「\(name)」接过铜徽章成为主查侦探！\(currentAct.displayName) 开始！")
        pushFeed("\(name) 当选为主查侦探（拥有强行搜身权）。")
    }

    private func handleMove(playerId: String, dx: Double, dy: Double) -> CommandOutcome {
        guard phase == .freeRoam else {
            GameLogger.shared.warn("ENGINE", "move被拒(\(playerId)): 当前阶段=\(phase.rawValue)")
            return CommandOutcome(accepted: false, message: "当前阶段不可移动")
        }
        guard var p = players[playerId], p.status == .alive, p.hidingInContainerId == nil else {
            let statusStr = players[playerId]?.status.rawValue ?? "missing"
            let hidingStr = players[playerId]?.hidingInContainerId ?? "nil"
            GameLogger.shared.warn("ENGINE", "move被拒(\(playerId)): status=\(statusStr) hiding=\(hidingStr)")
            return CommandOutcome(accepted: false)
        }
        let len = hypot(dx, dy)
        guard len > 0.001 else { return CommandOutcome(accepted: true) }
        let nx = dx / max(1.0, len)
        let ny = dy / max(1.0, len)
        let speedMultiplier = ((nightModifier == .speedRush) ? 1.2 : 1.0) * RiskRewardEngine.evaluate(urgency: p.urgency, entropy: matchEntropy).speedMultiplier
        let stepDist = moveSpeed * speedMultiplier * 0.05 // 20 Hz step
        let targetX = clamp(p.x + nx * stepDist, min: 36, max: scenario.map.worldWidth - 36)
        let targetY = clamp(p.y + ny * stepDist, min: 36, max: scenario.map.worldHeight - 36)
        let out = applyPlayerPosition(&p, newX: targetX, newY: targetY, facingAngle: atan2(ny, nx))
        if out.accepted {
            evaluateDominoReactions(for: playerId, extraEnvTags: [], targetTags: [])
        }
        return out
    }

    private func handleSetPosition(playerId: String, x: Double, y: Double, facingAngle: Double) -> CommandOutcome {
        guard phase == .freeRoam else { return CommandOutcome(accepted: false) }
        guard var p = players[playerId], p.status == .alive, p.hidingInContainerId == nil else {
            return CommandOutcome(accepted: false)
        }
        // Anti-teleport clamp
        let dist = hypot(x - p.x, y - p.y)
        let maxStep = 28.0
        let finalX: Double
        let finalY: Double
        if dist > maxStep {
            let ratio = maxStep / dist
            finalX = p.x + (x - p.x) * ratio
            finalY = p.y + (y - p.y) * ratio
        } else {
            finalX = x
            finalY = y
        }
        return applyPlayerPosition(&p, newX: finalX, newY: finalY, facingAngle: facingAngle)
    }

    private func applyPlayerPosition(_ p: inout PlayerState, newX: Double, newY: Double, facingAngle: Double) -> CommandOutcome {
        let clampedX = clamp(newX, min: 48, max: scenario.map.worldWidth - 48)
        let clampedY = clamp(newY, min: 48, max: scenario.map.worldHeight - 48)

        // Check locked doors blocking cross-room movement
        let oldPos = Point2D(x: p.x, y: p.y)
        let candidatePos = Point2D(x: clampedX, y: clampedY)
        if !canPassDoorsAndWalls(from: oldPos, to: candidatePos) {
            // Try sliding on X or Y axis
            let tryX = Point2D(x: clampedX, y: p.y)
            let tryY = Point2D(x: p.x, y: clampedY)
            if canPassDoorsAndWalls(from: oldPos, to: tryX) {
                p.x = tryX.x
            } else if canPassDoorsAndWalls(from: oldPos, to: tryY) {
                p.y = tryY.y
            } else {
                p.facingAngle = facingAngle
                players[p.id] = p
                return CommandOutcome(accepted: true)
            }
        } else {
            p.x = clampedX
            p.y = clampedY
        }

        p.facingAngle = facingAngle
        if let room = findRoom(at: Point2D(x: p.x, y: p.y)) {
            p.roomId = room.id
        }

        // Check stepping in blood / powder / wine puddles
        for d in decals where (d.kind == "bloodPool" || d.kind == "powder" || d.kind == "wine") {
            if hypot(p.x - d.x, p.y - d.y) < 22 {
                p.footprintCharge = 6
                p.footprintColorHex = d.colorHex
            }
        }

        // Drop fake shoe-cover footprints when walking (player literally walks the deceptive trail!)
        if p.fakeFootprintCharge > 0 && p.lastFootprintPos.distance(to: Point2D(x: p.x, y: p.y)) >= 28 {
            let fakeShoe = p.fakeShoeType ?? p.shoeType
            let opacity = max(0.24, 0.72 * Double(p.fakeFootprintCharge) / 5.0)
            appendDecal(DecalRecord(
                id: nextDecalID,
                x: p.x,
                y: p.y,
                angle: p.facingAngle,
                colorHex: "#D1495B",
                shoeType: fakeShoe,
                kind: "footprint",
                opacity: opacity,
                createdAt: matchTime,
                isFakeFootprint: true
            ))
            p.fakeFootprintCharge -= 1
            if p.fakeFootprintCharge <= 0 {
                p.fakeShoeType = nil
            }
            p.lastFootprintPos = Point2D(x: p.x, y: p.y)
        } else if p.fakeFootprintCharge <= 0 && p.footprintCharge > 0 && p.lastFootprintPos.distance(to: Point2D(x: p.x, y: p.y)) >= 26 {
            let opacity = max(0.28, Double(p.footprintCharge) / 6.0)
            appendDecal(DecalRecord(
                id: nextDecalID,
                x: p.x,
                y: p.y,
                angle: p.facingAngle,
                colorHex: p.footprintColorHex,
                shoeType: p.shoeType,
                kind: "footprint",
                opacity: opacity,
                createdAt: matchTime
            ))
            p.footprintCharge -= 1
            p.lastFootprintPos = Point2D(x: p.x, y: p.y)
        }

        // Living player bumping against a ghost-tugged door fights the tug-of-war!
        if p.status == .alive {
            for d in scenario.map.doors where doorTugs[d.id] != nil {
                if hypot(clampedX - d.x, clampedY - d.y) <= 52 {
                    if var tug = doorTugs[d.id] {
                        tug.gripStrength -= 0.16
                        if tug.gripStrength <= 0 {
                            doorTugs.removeValue(forKey: d.id)
                            if var ds = doors[d.id] {
                                ds.isLocked = false
                                ds.lockExpiresAt = nil
                                doors[d.id] = ds
                            }
                            announce("🚪 门板被硬生生撞开了！冷风吹过走廊……")
                        } else {
                            doorTugs[d.id] = tug
                        }
                    }
                }
            }
        }

        players[p.id] = p
        return CommandOutcome(accepted: true)
    }

    private func canPassDoorsAndWalls(from a: Point2D, to b: Point2D) -> Bool {
        // Must land inside a room OR inside an unlocked doorway (generous margin so doors never snag)
        let targetRoom = findRoom(at: b)
        let inUnlockedDoor = scenario.map.doors.contains { d in
            let locked = doors[d.id]?.isLocked ?? false
            if locked { return false }
            let halfW = d.isHorizontal ? d.width * 0.58 : d.width * 0.90
            let halfH = d.isHorizontal ? d.height * 0.90 : d.height * 0.58
            return abs(b.x - d.x) <= halfW && abs(b.y - d.y) <= halfH
        }
        if targetRoom == nil && !inUnlockedDoor { return false }

        // Block crossing a locked door segment
        for d in scenario.map.doors {
            if doors[d.id]?.isLocked == true {
                if abs(b.x - d.x) <= d.width * 0.65 && abs(b.y - d.y) <= d.height * 0.85 {
                    return false
                }
            }
        }
        return true
    }

    private func handleToggleDoor(playerId: String, doorId: String, lock: Bool) -> CommandOutcome {
        guard phase == .freeRoam, let p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard let dDef = scenario.map.doors.first(where: { $0.id == doorId }), var dState = doors[doorId] else {
            return CommandOutcome(accepted: false, message: "门不存在")
        }
        guard hypot(p.x - dDef.x, p.y - dDef.y) <= interactRange else {
            return CommandOutcome(accepted: false, message: "离门太远")
        }
        dState.isLocked = lock
        dState.lockExpiresAt = lock ? (matchTime + 15.0) : nil
        doors[doorId] = dState
        let doorRisk = riskProfile(for: p, baseNoiseRadius: lock ? 135 : 105)
        transferContact(catA: "player", idA: playerId, catB: "door", idB: doorId, rate: 0.42 * doorRisk.traceTransferMultiplier)
        emitSoundRipple(
            x: dDef.x,
            y: dDef.y,
            label: p.urgency == .rushed ? "砰!" : (lock ? "咔哒" : "吱呀"),
            radius: doorRisk.effectiveNoiseRadius,
            colorHex: lock ? "#FFD180" : "#B0BEC5",
            duration: 1.3
        )
        if p.urgency == .rushed {
            applyEntropy(.rushedAction)
        }
        evaluateDominoReactions(for: playerId, extraEnvTags: ["contact"], targetTags: lock ? ["lockedDoor"] : [])
        bumpAction(playerId)
        pushFeed("\(p.displayName) \(lock ? "反锁" : "打开")了\(dDef.name)")
        return CommandOutcome(accepted: true)
    }

    private func handlePickupItem(playerId: String, itemId: String) -> CommandOutcome {
        guard phase == .freeRoam, let p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard var item = items[itemId], case .floor(_, let ix, let iy) = item.location else {
            return CommandOutcome(accepted: false, message: "物品不在地上或已被拿走")
        }
        guard hypot(p.x - ix, p.y - iy) <= interactRange else {
            return CommandOutcome(accepted: false, message: "离物品太远")
        }
        item.location = .player(playerId: playerId)
        item.lastTouchedBy = playerId
        items[itemId] = item
        if item.tags.contains("bloody") {
            addStain(.bloodSleeve, to: playerId)
            applyTrace(kind: "blood", intensity: 0.85, sourceActorId: playerId, cat: "item", id: itemId)
        }
        transferContact(catA: "player", idA: playerId, catB: "item", idB: itemId, rate: 0.46 * RiskRewardEngine.evaluate(urgency: p.urgency, entropy: matchEntropy).traceTransferMultiplier)
        bumpAction(playerId)
        recordHighlight(kind: "pickup", actor: p.displayName, target: nil, item: item.name, x: p.x, y: p.y)
        return CommandOutcome(accepted: true, message: "捡起了「\(item.name)」")
    }

    private func handleDropItem(playerId: String, itemId: String) -> CommandOutcome {
        guard phase == .freeRoam, let p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard var item = items[itemId], item.location == .player(playerId: playerId) else {
            return CommandOutcome(accepted: false)
        }
        item.location = .floor(roomId: p.roomId, x: p.x, y: p.y)
        item.lastTouchedBy = playerId
        items[itemId] = item
        let dropRisk = riskProfile(for: p, baseNoiseRadius: 135)
        transferContact(catA: "player", idA: playerId, catB: "item", idB: itemId, rate: 0.36 * dropRisk.traceTransferMultiplier)
        let dropTargetTags = Set((entityTraces[ContactTransferEngine.entityKey(category: "item", id: itemId)] ?? []).map(\.kind)).union(item.tags)
        evaluateDominoReactions(for: playerId, extraEnvTags: ["contact"], targetTags: dropTargetTags)
        emitSoundRipple(x: p.x, y: p.y, label: p.stress >= 65 ? "砰！" : "哐当", radius: dropRisk.effectiveNoiseRadius, colorHex: "#FFAB91")
        if p.urgency == .rushed { applyEntropy(.rushedAction) }
        return CommandOutcome(accepted: true)
    }

    private func handleStashItem(playerId: String, itemId: String, containerId: String) -> CommandOutcome {
        guard phase == .freeRoam, let p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard var item = items[itemId], item.location == .player(playerId: playerId) else {
            return CommandOutcome(accepted: false, message: "你身上没有这件物品")
        }
        guard let c = scenario.map.containers.first(where: { $0.id == containerId }) else {
            return CommandOutcome(accepted: false, message: "容器不存在")
        }
        guard hypot(p.x - c.x, p.y - c.y) <= interactRange else {
            return CommandOutcome(accepted: false, message: "离容器太远")
        }
        item.location = .container(containerId: containerId)
        item.lastTouchedBy = playerId
        items[itemId] = item
        let stashRisk = riskProfile(for: p, baseNoiseRadius: 95)
        transferContact(catA: "player", idA: playerId, catB: "item", idB: itemId, rate: 0.34 * stashRisk.traceTransferMultiplier)
        transferContact(catA: "item", idA: itemId, catB: "container", idB: containerId, rate: 0.40 * stashRisk.traceTransferMultiplier)
        if stashRisk.effectiveNoiseRadius >= 130 {
            emitSoundRipple(x: c.x, y: c.y, label: "咔嗒", radius: stashRisk.effectiveNoiseRadius, colorHex: "#FFD180", duration: 1.2)
        }
        bumpPlant(playerId)
        recordHighlight(kind: "plant", actor: p.displayName, target: c.name, item: item.name, x: c.x, y: c.y)
        checkObjectiveCompletion(for: playerId, action: .stashItemInContainer, itemId: itemId, containerId: containerId)
        checkObjectiveCompletion(for: playerId, action: .plantItemElsewhere, itemId: itemId, containerId: containerId)
        completeBonusIfMatching(for: playerId, kind: .plantItem)
        return CommandOutcome(accepted: true, message: "已把「\(item.name)」塞进\(c.name)")
    }

    private func handleTakeItem(playerId: String, itemId: String, containerId: String) -> CommandOutcome {
        guard phase == .freeRoam, let p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard var item = items[itemId], item.location == .container(containerId: containerId) else {
            return CommandOutcome(accepted: false, message: "容器里没有这件物品")
        }
        guard let c = scenario.map.containers.first(where: { $0.id == containerId }) else {
            return CommandOutcome(accepted: false)
        }
        guard hypot(p.x - c.x, p.y - c.y) <= interactRange else {
            return CommandOutcome(accepted: false, message: "离容器太远")
        }
        item.location = .player(playerId: playerId)
        item.lastTouchedBy = playerId
        items[itemId] = item
        let takeRisk = riskProfile(for: p, baseNoiseRadius: 90)
        transferContact(catA: "player", idA: playerId, catB: "container", idB: containerId, rate: 0.36 * takeRisk.traceTransferMultiplier)
        transferContact(catA: "player", idA: playerId, catB: "item", idB: itemId, rate: 0.40 * takeRisk.traceTransferMultiplier)
        bumpAction(playerId)
        recordHighlight(kind: "pickup", actor: p.displayName, target: c.name, item: item.name, x: c.x, y: c.y)
        return CommandOutcome(accepted: true, message: "从\(c.name)取出了「\(item.name)」")
    }

    private func handlePlantOnPlayer(playerId: String, itemId: String, targetId: String) -> CommandOutcome {
        guard phase == .freeRoam, let actor = players[playerId], let target = players[targetId],
              actor.status == .alive, target.status == .alive, playerId != targetId else {
            return CommandOutcome(accepted: false)
        }
        guard var item = items[itemId], item.location == .player(playerId: playerId) else {
            return CommandOutcome(accepted: false, message: "你身上没有这件物品")
        }
        guard hypot(actor.x - target.x, actor.y - target.y) <= interactRange else {
            return CommandOutcome(accepted: false, message: "离对方太远，够不着口袋")
        }
        guard spendFocus(for: playerId, kind: .plantOrForge) else {
            return CommandOutcome(accepted: false, message: "⚡ 专注度不足，暂时无法偷塞")
        }
        // Atomic pocket plant!
        item.location = .player(playerId: targetId)
        item.lastTouchedBy = playerId
        item.tags.insert("planted")
        items[itemId] = item
        let plantRisk = riskProfile(for: actor, baseNoiseRadius: 85)
        transferContact(catA: "player", idA: playerId, catB: "item", idB: itemId, rate: 0.45 * plantRisk.traceTransferMultiplier)
        transferContact(catA: "item", idA: itemId, catB: "player", idB: targetId, rate: 0.48 * plantRisk.traceTransferMultiplier)
        transferContact(catA: "player", idA: playerId, catB: "player", idB: targetId, rate: 0.25 * plantRisk.traceTransferMultiplier)
        let plantTags = Set((entityTraces[ContactTransferEngine.entityKey(category: "item", id: itemId)] ?? []).map(\.kind)).union(item.tags)
        evaluateDominoReactions(for: playerId, extraEnvTags: ["contact"], targetTags: plantTags)
        bumpPlant(playerId)
        recordHighlight(kind: "plant", actor: actor.displayName, target: "\(target.displayName)的口袋", item: item.name, x: target.x, y: target.y)
        checkObjectiveCompletion(for: playerId, action: .plantItemElsewhere, itemId: itemId)
        completeBonusIfMatching(for: playerId, kind: .plantItem)
        return CommandOutcome(accepted: true, message: "已悄悄把「\(item.name)」塞进\(target.displayName)的口袋！")
    }

    private func handleBurnItem(playerId: String, itemId: String, fixtureId: String) -> CommandOutcome {
        guard phase == .freeRoam, let p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard var item = items[itemId], item.location == .player(playerId: playerId) else {
            return CommandOutcome(accepted: false, message: "你身上没有这件物品")
        }
        guard let f = scenario.map.fixtures.first(where: { $0.id == fixtureId && $0.hasCapability(.destroyStation) }) else {
            return CommandOutcome(accepted: false, message: "这里无法销毁证物")
        }
        guard hypot(p.x - f.x, p.y - f.y) <= interactRange else {
            return CommandOutcome(accepted: false, message: "离壁炉太远")
        }
        item.location = .destroyed
        item.tags.insert("burned")
        item.lastTouchedBy = playerId
        items[itemId] = item
        let burnRisk = riskProfile(for: p, baseNoiseRadius: 155)
        applyTrace(kind: "soot", intensity: 0.88, sourceActorId: playerId, cat: "fixture", id: fixtureId)
        applyTrace(kind: "soot", intensity: 0.72, sourceActorId: playerId, cat: "player", id: playerId)
        transferContact(catA: "player", idA: playerId, catB: "fixture", idB: fixtureId, rate: 0.40 * burnRisk.traceTransferMultiplier)
        emitSoundRipple(x: f.x, y: f.y, label: "噼啪!", radius: burnRisk.effectiveNoiseRadius, colorHex: "#FF8A65", duration: 1.5)
        addStain(.sootSmoke, to: playerId)
        bumpAction(playerId)
        recordHighlight(kind: "burn", actor: p.displayName, target: f.name, item: item.name, x: f.x, y: f.y)
        checkObjectiveCompletion(for: playerId, action: .burnItem, itemId: itemId, fixtureId: fixtureId)
        return CommandOutcome(accepted: true, message: "「\(item.name)」烧成灰了，但你头顶冒起了黑烟！")
    }

    private func handleDeliverItem(playerId: String, itemId: String, fixtureId: String) -> CommandOutcome {
        guard phase == .freeRoam, let p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard let item = items[itemId], item.location == .player(playerId: playerId) else {
            return CommandOutcome(accepted: false)
        }
        guard let f = scenario.map.fixtures.first(where: { $0.id == fixtureId }) else {
            return CommandOutcome(accepted: false)
        }
        guard hypot(p.x - f.x, p.y - f.y) <= interactRange else {
            return CommandOutcome(accepted: false, message: "离目标太远")
        }
        var mutableItem = item
        mutableItem.tags.insert("tampered")
        items[itemId] = mutableItem
        let delRisk = riskProfile(for: p, baseNoiseRadius: 100)
        transferContact(catA: "player", idA: playerId, catB: "item", idB: itemId, rate: 0.35 * delRisk.traceTransferMultiplier)
        transferContact(catA: "item", idA: itemId, catB: "fixture", idB: fixtureId, rate: 0.42 * delRisk.traceTransferMultiplier)
        bumpAction(playerId)
        checkObjectiveCompletion(for: playerId, action: .deliverItemToFixture, itemId: itemId, fixtureId: fixtureId)
        return CommandOutcome(accepted: true, message: "已完成盖印操作！")
    }

    private func handleWipeDecal(playerId: String, decalId: Int) -> CommandOutcome {
        guard phase == .freeRoam, let p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard let idx = decals.firstIndex(where: { $0.id == decalId }) else {
            return CommandOutcome(accepted: false)
        }
        let d = decals[idx]
        guard hypot(p.x - d.x, p.y - d.y) <= interactRange else {
            return CommandOutcome(accepted: false, message: "离污渍太远")
        }
        let wipeRisk = riskProfile(for: p, baseNoiseRadius: 100)
        let traceKind = (d.kind == "bloodPool" || d.kind == "footprint") ? "blood" : "soot"
        applyTrace(kind: traceKind, intensity: 0.38 * wipeRisk.traceTransferMultiplier, sourceActorId: nil, cat: "player", id: playerId)
        if wipeRisk.effectiveNoiseRadius >= 125 {
            emitSoundRipple(x: d.x, y: d.y, label: "刷刷", radius: wipeRisk.effectiveNoiseRadius, colorHex: "#B0BEC5", duration: 1.2)
        }
        decals.remove(at: idx)
        if var mutP = players[playerId] {
            mutP.stats.wipesCount += 1
            mutP.stats.actionsCount += 1
            players[playerId] = mutP
        }
        recordHighlight(kind: "wipe", actor: p.displayName, target: nil, item: nil, x: d.x, y: d.y)
        checkObjectiveCompletion(for: playerId, action: .wipeAnyDecal)
        return CommandOutcome(accepted: true, message: "已擦掉地上的痕迹，手上可能沾到了轻微残留！")
    }

    private func handleWipeSelfBlood(playerId: String) -> CommandOutcome {
        guard phase == .freeRoam, var p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        p.stains.remove(.bloodSleeve)
        p.stains.remove(.sootSmoke)
        p.stats.wipesCount += 1
        p.stats.actionsCount += 1
        players[playerId] = p
        entityTraces.removeValue(forKey: ContactTransferEngine.entityKey(category: "player", id: playerId))
        for (id, var item) in items where item.location == .player(playerId: playerId) {
            if item.tags.contains("bloody") {
                item.tags.remove("bloody")
                item.tags.insert("wiped")
                items[id] = item
            }
        }
        return CommandOutcome(accepted: true, message: "你慌忙擦干净了袖口和凶器上的血迹与残留。")
    }

    private func handleToggleHide(playerId: String, containerId: String) -> CommandOutcome {
        guard phase == .freeRoam, var p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        if p.hidingInContainerId != nil {
            p.hidingInContainerId = nil
            players[playerId] = p
            return CommandOutcome(accepted: true, message: "已钻出躲藏点")
        }
        guard let c = scenario.map.containers.first(where: { $0.id == containerId && $0.canHidePlayer }) else {
            return CommandOutcome(accepted: false, message: "这个容器不能躲人")
        }
        guard hypot(p.x - c.x, p.y - c.y) <= interactRange else {
            return CommandOutcome(accepted: false, message: "离柜子太远")
        }
        p.hidingInContainerId = containerId
        p.x = c.x
        p.y = c.y
        p.stats.actionsCount += 1
        players[playerId] = p
        return CommandOutcome(accepted: true, message: "已躲进\(c.name)")
    }

    private func handleSwapShoes(playerId: String, fixtureId: String) -> CommandOutcome {
        guard phase == .freeRoam, var p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard let f = scenario.map.fixtures.first(where: { $0.id == fixtureId && $0.hasCapability(.disguiseStation) }),
              let rawShoe = f.payload, let newShoe = ShoeType(rawValue: rawShoe) else {
            return CommandOutcome(accepted: false)
        }
        guard hypot(p.x - f.x, p.y - f.y) <= interactRange else {
            return CommandOutcome(accepted: false, message: "离鞋架太远")
        }
        p.shoeType = newShoe
        p.stats.actionsCount += 1
        players[playerId] = p
        transferContact(catA: "player", idA: playerId, catB: "fixture", idB: fixtureId, rate: 0.35 * riskProfile(for: p).traceTransferMultiplier)
        recordHighlight(kind: "swapShoes", actor: p.displayName, target: newShoe.displayName, item: nil, x: f.x, y: f.y)
        checkObjectiveCompletion(for: playerId, action: .swapShoes, fixtureId: fixtureId)
        return CommandOutcome(accepted: true, message: "已换上「\(newShoe.displayName)」，脚印形状已改变！")
    }

    private func handleTamperClock(playerId: String, fixtureId: String) -> CommandOutcome {
        guard phase == .freeRoam, let p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard let f = scenario.map.fixtures.first(where: { $0.id == fixtureId && $0.hasCapability(.clockTamper) }) else {
            return CommandOutcome(accepted: false)
        }
        guard hypot(p.x - f.x, p.y - f.y) <= interactRange else {
            return CommandOutcome(accepted: false, message: "离目标太远")
        }
        clockOffsetSec -= 1800 // -30 min
        let clkRisk = riskProfile(for: p, baseNoiseRadius: 120)
        transferContact(catA: "player", idA: playerId, catB: "fixture", idB: fixtureId, rate: 0.42 * clkRisk.traceTransferMultiplier)
        emitSoundRipple(x: f.x, y: f.y, label: "嘀嗒!", radius: clkRisk.effectiveNoiseRadius, colorHex: "#FFE082", duration: 1.4)
        applyEntropy(.clockTamper)
        bumpAction(playerId)
        recordFact(subject: p, verb: .tamperedTime, roomId: f.roomId, isPublic: true)
        recordHighlight(kind: "tamperClock", actor: p.displayName, target: nil, item: nil, x: f.x, y: f.y)
        checkObjectiveCompletion(for: playerId, action: .tamperClock, fixtureId: fixtureId)
        return CommandOutcome(accepted: true, message: "已将时间拨慢 30 分钟！")
    }

    private func handleTogglePower(playerId: String, fixtureId: String) -> CommandOutcome {
        guard phase == .freeRoam, let p = players[playerId] else {
            return CommandOutcome(accepted: false)
        }
        // Alive players need proximity; jailed/ghosts can tamper cellar fusebox once per cooldown!
        guard let f = scenario.map.fixtures.first(where: { $0.id == fixtureId && $0.hasCapability(.powerSwitch) }) else {
            return CommandOutcome(accepted: false)
        }
        if p.status == .alive && hypot(p.x - f.x, p.y - f.y) > interactRange {
            return CommandOutcome(accepted: false, message: "离电闸箱太远")
        }
        let pwrRisk = riskProfile(for: p, baseNoiseRadius: 160)
        applyTrace(kind: "oil", intensity: 0.35, sourceActorId: playerId, cat: "fixture", id: fixtureId)
        transferContact(catA: "player", idA: playerId, catB: "fixture", idB: fixtureId, rate: 0.40 * pwrRisk.traceTransferMultiplier)
        emitSoundRipple(x: f.x, y: f.y, label: "咔嚓!", radius: pwrRisk.effectiveNoiseRadius, colorHex: "#FFCC80", duration: 1.6)
        if !isBlackout {
            triggerBlackout(duration: 18, headline: "有人偷偷拉断了总电闸！全屋瞬间漆黑！")
            recordFact(subject: p, verb: .triggeredPower, roomId: f.roomId, isPublic: true)
            recordHighlight(kind: "blackout", actor: p.displayName, target: nil, item: nil, x: f.x, y: f.y)
            checkObjectiveCompletion(for: playerId, action: .triggerBlackout, fixtureId: fixtureId)
        } else {
            isBlackout = false
            isLightningFlash = false
            pendingLightningTimes.removeAll()
            announce("电闸已重新合上，灯光恢复！")
        }
        bumpAction(playerId)
        return CommandOutcome(accepted: true)
    }

    private func handleFakeBlood(playerId: String, itemId: String) -> CommandOutcome {
        guard phase == .freeRoam, let p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard var item = items[itemId], item.location == .player(playerId: playerId), item.tags.contains("fakeBlood") else {
            return CommandOutcome(accepted: false)
        }
        item.location = .destroyed
        items[itemId] = item
        appendDecal(DecalRecord(
            id: nextDecalID, x: p.x, y: p.y, angle: 0,
            colorHex: "#C62828", shoeType: .none, kind: "fakeBlood", opacity: 0.95, createdAt: matchTime
        ))
        addStain(.bloodSleeve, to: playerId)
        announce("\(p.roomId) 传来一声惊叫，地上似乎溅了一滩血！")
        return CommandOutcome(accepted: true, message: "假血包已摔爆，快演戏吧！")
    }

    // MARK: - Guided Task Execution & Witness Pause

    public func resolveGuidance(for playerId: String) -> ObjectiveGuidance? {
        guard let p = players[playerId], !p.objectiveCompleted,
              let obj = p.assignedObjective ?? scenario.meta.roles.first(where: { $0.id == p.roleId })?.secretObjective else {
            return nil
        }

        func roomName(_ rid: String) -> String {
            scenario.map.rooms.first(where: { $0.id == rid })?.name ?? rid
        }

        // Helper for locating target item if it's still in a container or on the floor
        func itemGuidance(_ itemId: String, stepPrefix: String) -> ObjectiveGuidance? {
            guard let item = items[itemId] else { return nil }
            switch item.location {
            case .floor(let rid, let ix, let iy):
                return ObjectiveGuidance(
                    objectiveId: obj.id, title: obj.title,
                    targetRoomId: rid, targetRoomName: roomName(rid),
                    targetLabel: item.name, targetX: ix, targetY: iy,
                    actionHint: "\(stepPrefix)按 [F] 拾取「\(item.name)」"
                )
            case .container(let cid):
                guard let c = scenario.map.containers.first(where: { $0.id == cid }) else { return nil }
                return ObjectiveGuidance(
                    objectiveId: obj.id, title: obj.title,
                    targetRoomId: c.roomId, targetRoomName: roomName(c.roomId),
                    targetLabel: c.name, targetX: c.x, targetY: c.y,
                    actionHint: "\(stepPrefix)按 [F] 从\(c.name)取出「\(item.name)」"
                )
            case .player(let pid):
                if pid == playerId { return nil } // already held!
                guard let holder = players[pid] else { return nil }
                return ObjectiveGuidance(
                    objectiveId: obj.id, title: obj.title,
                    targetRoomId: holder.roomId, targetRoomName: roomName(holder.roomId),
                    targetLabel: holder.displayName, targetX: holder.x, targetY: holder.y,
                    actionHint: "「\(item.name)」在 \(holder.displayName) 手里"
                )
            case .destroyed:
                return nil
            }
        }

        switch obj.kind {
        case .wipeAnyDecal:
            let sorted = decals.sorted { hypot($0.x - p.x, $0.y - p.y) < hypot($1.x - p.x, $1.y - p.y) }
            guard let target = sorted.first else { return nil }
            let rid = findRoom(at: Point2D(x: target.x, y: target.y))?.id ?? "study"
            return ObjectiveGuidance(
                objectiveId: obj.id, title: obj.title,
                targetRoomId: rid, targetRoomName: roomName(rid),
                targetLabel: "地上污渍", targetX: target.x, targetY: target.y,
                actionHint: "按 [F] 擦掉痕迹（趁没人）"
            )

        case .tamperClock:
            let f = scenario.map.fixtures.first(where: { $0.id == obj.targetFixtureId }) ?? scenario.map.fixtures.first(where: { $0.hasCapability(.clockTamper) })
            guard let f else { return nil }
            return ObjectiveGuidance(
                objectiveId: obj.id, title: obj.title,
                targetRoomId: f.roomId, targetRoomName: roomName(f.roomId),
                targetLabel: f.name, targetX: f.x, targetY: f.y,
                actionHint: "按 [F] 篡改时间记录（趁没人）"
            )

        case .swapShoes:
            let f = scenario.map.fixtures.first(where: { $0.id == obj.targetFixtureId }) ?? scenario.map.fixtures.first(where: { $0.hasCapability(.disguiseStation) })
            guard let f else { return nil }
            return ObjectiveGuidance(
                objectiveId: obj.id, title: obj.title,
                targetRoomId: f.roomId, targetRoomName: roomName(f.roomId),
                targetLabel: f.name, targetX: f.x, targetY: f.y,
                actionHint: "按 [F] 伪装鞋印（趁没人）"
            )

        case .triggerBlackout:
            let f = scenario.map.fixtures.first(where: { $0.id == obj.targetFixtureId }) ?? scenario.map.fixtures.first(where: { $0.hasCapability(.powerSwitch) })
            guard let f else { return nil }
            return ObjectiveGuidance(
                objectiveId: obj.id, title: obj.title,
                targetRoomId: f.roomId, targetRoomName: roomName(f.roomId),
                targetLabel: f.name, targetX: f.x, targetY: f.y,
                actionHint: "按 [F] 拉断总电闸（趁没人）"
            )

        case .burnItem:
            if let itemId = obj.targetItemId, items[itemId]?.location != .player(playerId: playerId),
               let step1 = itemGuidance(itemId, stepPrefix: "第一步：") {
                return step1
            }
            let f = scenario.map.fixtures.first(where: { $0.id == obj.targetFixtureId }) ?? scenario.map.fixtures.first(where: { $0.hasCapability(.destroyStation) })
            guard let f else { return nil }
            return ObjectiveGuidance(
                objectiveId: obj.id, title: obj.title,
                targetRoomId: f.roomId, targetRoomName: roomName(f.roomId),
                targetLabel: f.name, targetX: f.x, targetY: f.y,
                actionHint: "按 [F] 销毁证物（趁没人）"
            )

        case .stashItemInContainer:
            if let itemId = obj.targetItemId, items[itemId]?.location != .player(playerId: playerId),
               let step1 = itemGuidance(itemId, stepPrefix: "第一步：") {
                return step1
            }
            let c = scenario.map.containers.first(where: { $0.id == obj.targetContainerId }) ?? scenario.map.containers.first
            guard let c else { return nil }
            return ObjectiveGuidance(
                objectiveId: obj.id, title: obj.title,
                targetRoomId: c.roomId, targetRoomName: roomName(c.roomId),
                targetLabel: c.name, targetX: c.x, targetY: c.y,
                actionHint: "按 [F] 塞进\(c.name)（趁没人）"
            )

        case .deliverItemToFixture:
            let f = scenario.map.fixtures.first(where: { $0.id == obj.targetFixtureId }) ?? scenario.map.fixtures.first(where: { $0.hasCapability(.dropOff) })
            guard let f else { return nil }
            return ObjectiveGuidance(
                objectiveId: obj.id, title: obj.title,
                targetRoomId: f.roomId, targetRoomName: roomName(f.roomId),
                targetLabel: f.name, targetX: f.x, targetY: f.y,
                actionHint: "按 [F] 篡改盖印（趁没人）"
            )

        case .plantItemElsewhere:
            let c = scenario.map.containers.first(where: { $0.id == obj.targetContainerId }) ?? scenario.map.containers.first(where: { $0.id == "doctor_bag" }) ?? scenario.map.containers.first
            guard let c else { return nil }
            return ObjectiveGuidance(
                objectiveId: obj.id, title: obj.title,
                targetRoomId: c.roomId, targetRoomName: roomName(c.roomId),
                targetLabel: c.name, targetX: c.x, targetY: c.y,
                actionHint: "按 [F] 偷塞脏证进\(c.name)（趁没人）"
            )
        }
    }

    private func witnessingPlayers(for actor: PlayerState) -> [PlayerState] {
        var result: [PlayerState] = []
        let actorPos = Point2D(x: actor.x, y: actor.y)
        let dynWalls = activeWalls()
        for (pid, other) in players where pid != actor.id && other.status == .alive && other.hidingInContainerId == nil {
            let otherPos = Point2D(x: other.x, y: other.y)
            let maxSight = isBlackout ? 125.0 : 260.0
            let canSee: Bool
            if isLightningFlash && other.roomId == actor.roomId {
                canSee = VisibilitySystem.hasLineOfSight(
                    from: otherPos,
                    to: actorPos,
                    maxRadius: maxSight,
                    walls: dynWalls
                )
            } else {
                canSee = VisibilitySystem.hasLineOfSight(
                    from: otherPos,
                    to: actorPos,
                    maxRadius: maxSight,
                    walls: dynWalls,
                    facingAngle: other.facingAngle
                )
            }
            if canSee {
                result.append(other)
            }
        }
        return result
    }

    private func countWitnesses(for actor: PlayerState) -> Int {
        witnessingPlayers(for: actor).count
    }

    private func issueLeverageCardsIfNeeded(for actor: PlayerState, session: TaskSession, witnesses: [PlayerState]) {
        guard !witnesses.isEmpty else { return }
        let roomName = scenario.map.rooms.first(where: { $0.id == actor.roomId })?.name ?? actor.roomId
        let obj = actor.assignedObjective ?? scenario.meta.roles.first(where: { $0.id == actor.roleId })?.secretObjective
        let suspiciousText = obj?.looksSuspiciousBecause ?? "正在案发现场鬼鬼祟祟"
        let clockText = formatDisplayedClock()

        for witness in witnesses {
            let alreadyHas = leverageCards.contains {
                $0.holderId == witness.id && $0.targetPlayerId == actor.id && $0.objectiveId == session.objectiveId && !$0.isTorn
            }
            guard !alreadyHas else { continue }
            let card = LeverageCard(
                id: "lev_\(UUID().uuidString.prefix(8))",
                holderId: witness.id,
                targetPlayerId: actor.id,
                targetPlayerName: actor.displayName,
                targetRoleId: actor.roleId,
                targetStains: Array(actor.stains),
                objectiveId: session.objectiveId,
                roomName: roomName,
                taskTitle: session.title,
                looksSuspiciousBecause: suspiciousText,
                clockTimeText: clockText,
                createdAt: matchTime
            )
            leverageCards.append(card)
            GameLogger.shared.info("LEVERAGE", "\(witness.displayName) 抓现行拿到 \(actor.displayName) 的把柄卡: \(roomName)·\(suspiciousText)")
            pushFeed("📸 有人在\(roomName)撞见了可疑一幕……")
            recordHighlight(kind: "blackmail", actor: witness.displayName, target: actor.displayName, item: "把柄卡(\(suspiciousText))", x: actor.x, y: actor.y)
        }
    }

    private func formatDisplayedClock() -> String {
        let total = 23 * 60 + 30 + Int((matchTime + clockOffsetSec) / 60.0)
        let hh = ((total / 60) % 24 + 24) % 24
        let mm = ((total % 60) + 60) % 60
        return String(format: "%02d:%02d", hh, mm)
    }

    private func handleStartOrResumeTask(playerId: String) -> CommandOutcome {
        guard phase == .freeRoam, let p = players[playerId], p.status == .alive, p.hidingInContainerId == nil else {
            return CommandOutcome(accepted: false)
        }
        guard let guidance = resolveGuidance(for: playerId) else {
            return CommandOutcome(accepted: false, message: "当前没有可执行的任务目标")
        }
        let dist = hypot(p.x - guidance.targetX, p.y - guidance.targetY)
        guard dist <= interactRange + 24 else {
            return CommandOutcome(accepted: false, message: "请先跟随金色箭头前往「\(guidance.targetRoomName) · \(guidance.targetLabel)」")
        }

        // If step 1 is picking up the target item from floor or container, do it instantly!
        if let obj = p.assignedObjective ?? scenario.meta.roles.first(where: { $0.id == p.roleId })?.secretObjective,
           let itemId = obj.targetItemId,
           let item = items[itemId],
           item.location != .player(playerId: playerId),
           (obj.kind == .burnItem || obj.kind == .stashItemInContainer) {
            switch item.location {
            case .floor:
                return handlePickupItem(playerId: playerId, itemId: itemId)
            case .container(let cid):
                return handleTakeItem(playerId: playerId, itemId: itemId, containerId: cid)
            default:
                break
            }
        }

        let baseDuration = (paceMode == .classic) ? taskChannelDurationSec : paceMode.taskChannelDurationSec
        let effectiveDuration = (nightModifier == .speedRush) ? (baseDuration * 0.7) : baseDuration
        let witnesses = witnessingPlayers(for: p)
        var session = activeTaskSessions[playerId] ?? TaskSession(
            objectiveId: guidance.objectiveId,
            title: guidance.title,
            progress: 0.0,
            durationSec: effectiveDuration,
            isActivelyChanneling: true,
            isPausedByWitness: !witnesses.isEmpty,
            witnessCount: witnesses.count,
            targetX: guidance.targetX,
            targetY: guidance.targetY
        )
        session.durationSec = effectiveDuration
        session.targetX = guidance.targetX
        session.targetY = guidance.targetY
        session.isActivelyChanneling = true
        session.witnessCount = witnesses.count
        session.isPausedByWitness = !witnesses.isEmpty

        if !witnesses.isEmpty {
            activeTaskSessions[playerId] = session
            issueLeverageCardsIfNeeded(for: p, session: session, witnesses: witnesses)
            return CommandOutcome(accepted: true, message: "⚠️ 旁边有人！任务暂停，对方拍下了现场照片！")
        }

        // Tactile tap-mashing boost! Every [F] tap pushes progress immediately!
        session.progress += (nightModifier == .speedRush) ? 0.34 : 0.26
        if session.progress >= 1.0 {
            session.progress = 1.0
            activeTaskSessions[playerId] = session
            executeGuidedTaskCompletion(for: playerId)
            activeTaskSessions.removeValue(forKey: playerId)
            return CommandOutcome(accepted: true, message: "✅ 秘密任务已完成！")
        }

        activeTaskSessions[playerId] = session
        let pct = Int(session.progress * 100)
        return CommandOutcome(accepted: true, message: "快速执行中（\(pct)%）—— 连按 [F] 可加速完成！")
    }

    private func handleSnapPhoto(playerId: String, explicitTargetId: String?) -> CommandOutcome {
        guard phase == .freeRoam, let actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        let photoCD = 8.0 * EntropyEngine.modifiers(for: matchEntropy).cooldownMultiplier
        if let last = lastPhotoTime[playerId], matchTime - last < photoCD {
            return CommandOutcome(accepted: false, message: "相机胶卷装填中（\(Int(ceil(photoCD)))秒冷却）")
        }
        let actorPos = Point2D(x: actor.x, y: actor.y)
        let target: PlayerState?
        if let eid = explicitTargetId, let t = players[eid], t.status == .alive, t.id != playerId {
            target = t
        } else {
            target = players.values
                .filter { $0.id != playerId && $0.status == .alive && $0.hidingInContainerId == nil }
                .filter { VisibilitySystem.hasLineOfSight(from: actorPos, to: Point2D(x: $0.x, y: $0.y), maxRadius: 260, walls: activeWalls(), facingAngle: actor.facingAngle) }
                .min { hypot($0.x - actor.x, $0.y - actor.y) < hypot($1.x - actor.x, $1.y - actor.y) }
        }
        guard let caught = target else {
            return CommandOutcome(accepted: false, message: "视野内没有可抓拍的可疑人物")
        }
        guard spendFocus(for: playerId, kind: .snapPhoto) else {
            return CommandOutcome(accepted: false, message: "⚡ 专注度不足，暂时无法抓拍")
        }

        lastPhotoTime[playerId] = matchTime
        let roomName = scenario.map.rooms.first(where: { $0.id == caught.roomId })?.name ?? caught.roomId
        let reason: String
        if activeTaskSessions[caught.id]?.isActivelyChanneling == true || activeTaskSessions[caught.id]?.isPausedByWitness == true {
            reason = caught.assignedObjective?.looksSuspiciousBecause ?? "正在鬼祟执行秘密操作"
        } else if !caught.stains.isEmpty {
            reason = "身上带着「\(caught.stains.map(\.displayName).joined(separator: "·"))」"
        } else {
            reason = "半夜在「\(roomName)」独自徘徊"
        }

        let card = LeverageCard(
            id: "snap_\(UUID().uuidString.prefix(8))",
            holderId: playerId,
            targetPlayerId: caught.id,
            targetPlayerName: caught.displayName,
            targetRoleId: caught.roleId,
            targetStains: Array(caught.stains),
            objectiveId: "manual_snap_\(seq)",
            roomName: roomName,
            taskTitle: "现场抓拍",
            looksSuspiciousBecause: reason,
            clockTimeText: formatDisplayedClock(),
            createdAt: matchTime
        )
        leverageCards.append(card)
        if var mutActor = players[playerId] {
            mutActor.stats.photosSnapped += 1
            players[playerId] = mutActor
        }
        completeBonusIfMatching(for: playerId, kind: .snapPhoto)
        GameLogger.shared.info("SNAP", "\(actor.displayName) 用 [C] 咔嚓抓拍了 \(caught.displayName)：\(roomName)·\(reason)")
        recordHighlight(kind: "blackmail", actor: actor.displayName, target: caught.displayName, item: "拍立得照片", x: caught.x, y: caught.y)
        return CommandOutcome(accepted: true, message: "📸 咔嚓！拍下了「\(caught.displayName)」在\(roomName)的现场照片！")
    }

    private func advanceActiveTasks(dt: Double) {
        var finishedPlayers: [String] = []
        for (pid, var session) in activeTaskSessions {
            guard session.isActivelyChanneling, let p = players[pid], p.status == .alive, !p.objectiveCompleted else {
                continue
            }
            // If player walked away to dodge suspicion, pause channeling while keeping saved progress!
            if hypot(p.x - session.targetX, p.y - session.targetY) > interactRange + 32 || p.hidingInContainerId != nil {
                session.isActivelyChanneling = false
                session.isPausedByWitness = false
                activeTaskSessions[pid] = session
                continue
            }
            let witnesses = witnessingPlayers(for: p)
            session.witnessCount = witnesses.count
            if !witnesses.isEmpty {
                // Freeze progress & hand every witness a real caught-red-handed LeverageCard!
                session.isPausedByWitness = true
                activeTaskSessions[pid] = session
                issueLeverageCardsIfNeeded(for: p, session: session, witnesses: witnesses)
                continue
            }
            session.isPausedByWitness = false
            session.progress += dt / max(0.5, session.durationSec)
            if session.progress >= 1.0 {
                session.progress = 1.0
                activeTaskSessions[pid] = session
                finishedPlayers.append(pid)
            } else {
                activeTaskSessions[pid] = session
            }
        }

        for pid in finishedPlayers {
            executeGuidedTaskCompletion(for: pid)
            activeTaskSessions.removeValue(forKey: pid)
        }
    }

    private func executeGuidedTaskCompletion(for playerId: String) {
        guard let p = players[playerId], !p.objectiveCompleted,
              let obj = p.assignedObjective ?? scenario.meta.roles.first(where: { $0.id == p.roleId })?.secretObjective else {
            return
        }

        switch obj.kind {
        case .wipeAnyDecal:
            if let d = decals.min(by: { hypot($0.x - p.x, $0.y - p.y) < hypot($1.x - p.x, $1.y - p.y) }) {
                _ = handleWipeDecal(playerId: playerId, decalId: d.id)
            }
        case .tamperClock:
            if let f = scenario.map.fixtures.first(where: { $0.id == obj.targetFixtureId }) ?? scenario.map.fixtures.first(where: { $0.hasCapability(.clockTamper) }) {
                _ = handleTamperClock(playerId: playerId, fixtureId: f.id)
            }
        case .swapShoes:
            if let f = scenario.map.fixtures.first(where: { $0.id == obj.targetFixtureId }) ?? scenario.map.fixtures.first(where: { $0.hasCapability(.disguiseStation) }) {
                _ = handleSwapShoes(playerId: playerId, fixtureId: f.id)
            }
        case .triggerBlackout:
            if let f = scenario.map.fixtures.first(where: { $0.id == obj.targetFixtureId }) ?? scenario.map.fixtures.first(where: { $0.hasCapability(.powerSwitch) }) {
                _ = handleTogglePower(playerId: playerId, fixtureId: f.id)
            }
        case .burnItem:
            let itemId = obj.targetItemId ?? items.values.first(where: { $0.location == .player(playerId: playerId) })?.id
            let fix = scenario.map.fixtures.first(where: { $0.id == obj.targetFixtureId }) ?? scenario.map.fixtures.first(where: { $0.hasCapability(.destroyStation) })
            if let iid = itemId, let fid = fix?.id {
                _ = handleBurnItem(playerId: playerId, itemId: iid, fixtureId: fid)
            }
        case .stashItemInContainer:
            let itemId = obj.targetItemId ?? items.values.first(where: { $0.location == .player(playerId: playerId) })?.id
            let c = scenario.map.containers.first(where: { $0.id == obj.targetContainerId }) ?? scenario.map.containers.first
            if let iid = itemId, let cid = c?.id {
                _ = handleStashItem(playerId: playerId, itemId: iid, containerId: cid)
            }
        case .deliverItemToFixture:
            let itemId = obj.targetItemId ?? items.values.first(where: { $0.location == .player(playerId: playerId) })?.id
            let fix = scenario.map.fixtures.first(where: { $0.id == obj.targetFixtureId }) ?? scenario.map.fixtures.first(where: { $0.hasCapability(.dropOff) })
            if let iid = itemId, let fid = fix?.id {
                _ = handleDeliverItem(playerId: playerId, itemId: iid, fixtureId: fid)
            }
        case .plantItemElsewhere:
            let itemId = obj.targetItemId ?? items.values.first(where: { $0.location == .player(playerId: playerId) })?.id
            let c = scenario.map.containers.first(where: { $0.id == obj.targetContainerId }) ?? scenario.map.containers.first(where: { $0.id == "doctor_bag" }) ?? scenario.map.containers.first
            if let iid = itemId, let cid = c?.id {
                _ = handleStashItem(playerId: playerId, itemId: iid, containerId: cid)
            }
        }
        // Guarantee objective completes once the full stealth timer finishes
        if var updated = players[playerId], !updated.objectiveCompleted {
            updated.objectiveCompleted = true
            updated.stats.objectiveCompleted = true
            updated.score += obj.rewardPoints
            players[playerId] = updated
            recordHighlight(kind: "objectiveComplete", actor: updated.displayName, target: nil, item: obj.title, x: updated.x, y: updated.y)
            pushFeed("你秘密完成了任务：「\(obj.title)」(+\(obj.rewardPoints)分)！")
        }
    }

    private func handleKillPlayer(playerId: String, targetId: String) -> CommandOutcome {
        guard phase == .freeRoam, var actor = players[playerId], var target = players[targetId] else {
            return CommandOutcome(accepted: false)
        }
        guard actor.status == .alive, target.status == .alive, playerId != targetId else {
            return CommandOutcome(accepted: false)
        }

        // Who can silence/kill?
        // 1) Original killer: always (22s cooldown)
        // 2) Ordinary player ("绝境灭口"): when target holds an untorn LeverageCard against them OR actor carries a sharp/weapon item (30s cooldown)
        let holdsLeverageAgainstActor = leverageCards.contains {
            $0.holderId == targetId && $0.targetPlayerId == playerId && !$0.isTorn
        }
        let carriesSharpWeapon = items.values.contains {
            $0.location == .player(playerId: playerId) && ($0.tags.contains("murderWeapon") || $0.tags.contains("sharp") || $0.kind == "weapon")
        }
        guard actor.isKiller || holdsLeverageAgainstActor || carriesSharpWeapon else {
            return CommandOutcome(accepted: false, message: "需为真凶、持有锐器，或对方手握你的把柄卡才可绝境灭口！")
        }

        let killerCD: Double = (nightModifier == .longBlackout) ? 16.0 : 22.0
        let baseCooldown: Double = actor.isKiller ? killerCD : 30.0
        let cooldown: Double = baseCooldown * EntropyEngine.modifiers(for: matchEntropy).cooldownMultiplier
        guard matchTime - actor.lastKillTime >= cooldown else {
            return CommandOutcome(accepted: false, message: "灭口冷却中")
        }
        guard hypot(actor.x - target.x, actor.y - target.y) <= interactRange else {
            return CommandOutcome(accepted: false, message: "离目标太远")
        }

        actor.lastKillTime = matchTime
        actor.stains.insert(.bloodSleeve)
        actor.footprintCharge = 6
        actor.footprintColorHex = "#9E1B1B"
        actor.stats.killsCount += 1
        if !actor.isKiller && target.isKiller {
            actor.stats.killedRealKiller = true
        }
        target.status = .dead
        activeActionChannels.removeValue(forKey: targetId)
        activeActionChannels.removeValue(forKey: playerId)
        players[playerId] = actor
        players[targetId] = target

        // Open a 2.5-second Last-Breath Counterplay window for the dying victim!
        lastBreathSessions[targetId] = LastBreathState(
            victimId: targetId,
            attackerId: playerId,
            expiresAt: matchTime + 2.5,
            triggered: false
        )

        // Silence destroys any untorn LeverageCards the victim held against the attacker!
        var destroyedCards = 0
        for i in leverageCards.indices {
            if leverageCards[i].holderId == targetId && leverageCards[i].targetPlayerId == playerId && !leverageCards[i].isTorn {
                leverageCards[i].isTorn = true
                destroyedCards += 1
            }
        }

        appendDecal(DecalRecord(
            id: nextDecalID, x: target.x, y: target.y, angle: 0,
            colorHex: "#9E1B1B", shoeType: .none, kind: "bloodPool", opacity: 1.0, createdAt: matchTime
        ))
        let killRisk = riskProfile(for: actor, baseNoiseRadius: 170)
        applyTrace(kind: "blood", intensity: 0.95, sourceActorId: playerId, cat: "player", id: playerId)
        applyTrace(kind: "blood", intensity: 0.95, sourceActorId: playerId, cat: "player", id: targetId)
        transferContact(catA: "player", idA: playerId, catB: "player", idB: targetId, rate: 0.55 * killRisk.traceTransferMultiplier)
        emitSoundRipple(x: target.x, y: target.y, label: "闷响!", radius: killRisk.effectiveNoiseRadius, colorHex: "#EF5350", duration: 1.8)
        applyEntropy(.kill)
        recordHighlight(kind: "kill", actor: actor.displayName, target: target.displayName, item: actor.isKiller ? "真凶行凶" : "绝境灭口", x: target.x, y: target.y)
        GameLogger.shared.info("KILL", "\(actor.displayName)(isKiller=\(actor.isKiller)) 灭口了 \(target.displayName)(isKiller=\(target.isKiller)) 销毁把柄=\(destroyedCards)")
        pushFeed("有人倒下了……赶快查找线索或摇铃开会！")

        // Do NOT spoil if an ordinary player killed the real killer!
        // Only auto-conclude if <= 1 living player remains.
        let aliveCount = players.values.filter { $0.status == .alive }.count
        if aliveCount <= 1 {
            let winner = players.values.contains(where: { $0.isKiller && $0.status == .alive }) ? "killer" : "nobody"
            concludeMatch(winner: winner)
            return CommandOutcome(accepted: true, message: "屋里只剩最后一名幸存者，天亮警察破门而入！")
        }

        if !actor.isKiller {
            let extra = destroyedCards > 0 ? "把柄卡已染血作废！" : ""
            return CommandOutcome(accepted: true, message: "已绝境灭口 \(target.displayName)！\(extra)你身上已沾血，天亮将被按重罪追责！")
        }
        return CommandOutcome(accepted: true, message: "已解决 \(target.displayName)！快擦脚印！")
    }

    private func handleRingBell(playerId: String, isFinalVote: Bool, force: Bool = false) -> CommandOutcome {
        guard phase == .freeRoam else { return CommandOutcome(accepted: false) }
        if !force {
            guard let p = players[playerId], p.status == .alive else { return CommandOutcome(accepted: false) }
        }
        phase = .roundtable
        activeActionChannels.removeAll()
        groupDynamics = GroupDynamicsState()
        let rtDuration = (paceMode == .classic) ? scenario.meta.roundtableDurationSec : paceMode.roundtableDurationSec
        roundtable = RoundtableState(
            callerId: playerId,
            isFinalVote: isFinalVote,
            phaseEndsAt: matchTime + rtDuration
        )
        roundtable?.detectedConflicts = mergedConflicts()
        let callerName = players[playerId]?.displayName ?? "系统"
        announce(isFinalVote ? "天亮倒计时！最后一次圆桌庭审开始！" : "\(callerName) 摇响铜铃！全员集合圆桌对质！")
        pushFeed("圆桌庭审开始：可拍桌甩出证物、豪赌搜身或投票。")
        return CommandOutcome(accepted: true)
    }

    private func handleBlackmail(playerId: String, targetId: String, message: String) -> CommandOutcome {
        guard let actor = players[playerId], let target = players[targetId], playerId != targetId else {
            return CommandOutcome(accepted: false)
        }
        let clean = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return CommandOutcome(accepted: false) }
        let note = BlackmailNote(
            id: UUID().uuidString,
            fromPlayerId: playerId,
            toPlayerId: targetId,
            message: String(clean.prefix(80)),
            timestamp: matchTime
        )
        privateMessages.append(note)
        if var mutActor = players[playerId] {
            mutActor.stats.blackmailsSent += 1
            players[playerId] = mutActor
        }
        completeBonusIfMatching(for: playerId, kind: .blackmailSomeone)
        recordHighlight(kind: "blackmail", actor: actor.displayName, target: target.displayName, item: nil, x: actor.x, y: actor.y)
        return CommandOutcome(accepted: true, message: "私密勒索已送达 \(target.displayName)")
    }

    // MARK: - Secret Plastic Alliance Pact & Betrayal

    private func handleProposePact(playerId: String, targetId: String) -> CommandOutcome {
        guard phase == .freeRoam, let actor = players[playerId], let target = players[targetId],
              actor.status == .alive, target.status == .alive, playerId != targetId else {
            return CommandOutcome(accepted: false, message: "当前无法发起结盟")
        }
        let exists = secretPacts.contains {
            ($0.proposerId == playerId && $0.targetId == targetId || $0.proposerId == targetId && $0.targetId == playerId) &&
            ($0.status == "pending" || $0.status == "active")
        }
        guard !exists else {
            return CommandOutcome(accepted: false, message: "你们之间已有待处理或生效中的血契")
        }
        let pact = SecretPact(
            id: "pact_\(UUID().uuidString.prefix(8))",
            proposerId: playerId,
            proposerName: actor.displayName,
            targetId: targetId,
            targetName: target.displayName,
            status: "pending",
            createdAt: matchTime
        )
        secretPacts.append(pact)
        if var mutActor = players[playerId] {
            mutActor.stats.pactsProposed += 1
            players[playerId] = mutActor
        }
        completeBonusIfMatching(for: playerId, kind: .proposePact)
        GameLogger.shared.info("PACT", "\(actor.displayName) 向 \(target.displayName) 发起塑料同盟血契")
        return CommandOutcome(accepted: true, message: "🤝 已向 \(target.displayName) 发起封口血契！结盟后共享盟友雷达，守约各+30分！")
    }

    private func handleRespondPact(playerId: String, pactId: String, accept: Bool) -> CommandOutcome {
        guard let idx = secretPacts.firstIndex(where: { $0.id == pactId }),
              secretPacts[idx].targetId == playerId,
              secretPacts[idx].status == "pending" else {
            return CommandOutcome(accepted: false, message: "血契邀请已失效")
        }
        var pact = secretPacts[idx]
        if accept {
            pact.status = "active"
            secretPacts[idx] = pact
            GameLogger.shared.info("PACT", "\(pact.targetName) 与 \(pact.proposerName) 签署了封口血契！")
            recordHighlight(kind: "blackmail", actor: pact.proposerName, target: pact.targetName, item: "封口血契", x: players[playerId]?.x ?? 0, y: players[playerId]?.y ?? 0)
            return CommandOutcome(accepted: true, message: "🤝 血契生效！圆桌互保各+30分且免1项轻罪——但小心对方背刺！")
        } else {
            pact.status = "rejected"
            secretPacts[idx] = pact
            return CommandOutcome(accepted: true, message: "你拒绝了 \(pact.proposerName) 的结盟邀请。")
        }
    }

    // MARK: - Victim 2.5s Last-Breath Counterplay

    private func handleStruggleLastBreath(playerId: String) -> CommandOutcome {
        guard var lb = lastBreathSessions[playerId], !lb.triggered, matchTime <= lb.expiresAt else {
            return CommandOutcome(accepted: false, message: "临终反抗窗口已过")
        }
        guard let victim = players[playerId], let attacker = players[lb.attackerId] else {
            return CommandOutcome(accepted: false)
        }
        lb.triggered = true
        lastBreathSessions[playerId] = lb

        let attackerRole = scenario.meta.roles.first(where: { $0.id == attacker.roleId })
        let roleLabel = attackerRole.map { "\($0.title)同款" } ?? "神秘"
        let colorHex = attackerRole?.colorHex ?? "#FFD54F"
        let btnId = "ripped_button_\(UUID().uuidString.prefix(6))"
        let buttonItem = EvidenceItem(
            id: btnId,
            name: "沾血衣扣（\(roleLabel)色）",
            description: "死者咽气前拼死扯下的衣扣，颜色与「\(attackerRole?.name ?? "神秘宾客")」的衣物高度吻合！",
            kind: "clue",
            location: .floor(roomId: victim.roomId, x: victim.x + 12, y: victim.y - 8),
            tags: ["bloody", "buttonClue", "incriminating"],
            trueOwnerId: attacker.roleId,
            lastTouchedBy: playerId,
            colorHex: colorHex,
            isEvidenceRevealed: true
        )
        items[btnId] = buttonItem

        var mutVictim = victim
        mutVictim.stats.rippedButtonsCount += 1
        players[playerId] = mutVictim

        announce("🩸 临终反杀！倒下的 \(victim.displayName) 在咽气前拼死扯下了行凶者的一颗「\(roleLabel)色衣扣」！")
        GameLogger.shared.info("LASTBREATH", "\(victim.displayName) 临终扯下了 \(attacker.displayName)(\(roleLabel)) 的纽扣！")
        recordHighlight(kind: "pickup", actor: victim.displayName, target: "尸体旁", item: buttonItem.name, x: victim.x, y: victim.y)
        return CommandOutcome(accepted: true, message: "🩸 反杀成功！你扯下了行凶者的一颗沾血衣扣掉在地上！")
    }

    private func handleDemandWithLeverage(
        playerId: String,
        cardId: String,
        demandText: String,
        demandItemTransfer: Bool,
        demandSilence: Bool = false
    ) -> CommandOutcome {
        guard let idx = leverageCards.firstIndex(where: { $0.id == cardId }),
              leverageCards[idx].holderId == playerId,
              !leverageCards[idx].isTorn else {
            return CommandOutcome(accepted: false, message: "把柄卡无效或已撕毁")
        }
        let card = leverageCards[idx]
        guard let holder = players[playerId], let target = players[card.targetPlayerId] else {
            return CommandOutcome(accepted: false)
        }
        let text = demandText.trimmingCharacters(in: .whitespacesAndNewlines)
        let defaultMsg = demandSilence
            ? "答应圆桌不投我，我就当场撕掉把柄卡！"
            : "交出你身上的一件物品，我就当场撕掉把柄卡！"
        let offer = BlackmailOffer(
            id: "off_\(UUID().uuidString.prefix(8))",
            cardId: card.id,
            fromPlayerId: playerId,
            fromPlayerName: holder.displayName,
            toPlayerId: target.id,
            toPlayerName: target.displayName,
            cardSummary: "[\(card.clockTimeText) \(card.roomName)] \(card.looksSuspiciousBecause)",
            demandText: text.isEmpty ? defaultMsg : String(text.prefix(80)),
            demandItemTransfer: demandItemTransfer,
            demandSilence: demandSilence,
            status: "pending",
            createdAt: matchTime
        )
        blackmailOffers.append(offer)
        var mutHolder = holder
        mutHolder.stats.blackmailsSent += 1
        players[playerId] = mutHolder
        completeBonusIfMatching(for: playerId, kind: .blackmailSomeone)
        GameLogger.shared.info("LEVERAGE", "\(holder.displayName) 用把柄卡敲诈 \(target.displayName)(silence=\(demandSilence)): \(offer.demandText)")
        return CommandOutcome(accepted: true, message: demandSilence ? "已向 \(target.displayName) 发出「封口禁票」勒索！" : "已向 \(target.displayName) 发起把柄交易！")
    }

    private func handleRespondBlackmailOffer(playerId: String, offerId: String, accept: Bool) -> CommandOutcome {
        guard let oIdx = blackmailOffers.firstIndex(where: { $0.id == offerId }),
              blackmailOffers[oIdx].toPlayerId == playerId,
              blackmailOffers[oIdx].status == "pending" else {
            return CommandOutcome(accepted: false, message: "勒索交易已失效")
        }
        var offer = blackmailOffers[oIdx]
        if accept {
            offer.status = "accepted"
            blackmailOffers[oIdx] = offer
            // Tear the leverage card!
            if let cIdx = leverageCards.firstIndex(where: { $0.id == offer.cardId }) {
                leverageCards[cIdx].isTorn = true
            }
            // Optionally transfer 1 item from target -> blackmailer atomically
            var transferredName: String? = nil
            if offer.demandItemTransfer,
               let victimItem = items.values.first(where: { $0.location == .player(playerId: playerId) }) {
                var moved = victimItem
                moved.location = .player(playerId: offer.fromPlayerId)
                moved.lastTouchedBy = playerId
                items[victimItem.id] = moved
                transferredName = victimItem.name
            }
            // Optionally silence victim from voting against blackmailer in roundtable!
            var silenceSuffix = ""
            if offer.demandSilence, var mutedPlayer = players[playerId] {
                mutedPlayer.silencedAgainstPlayerIds.insert(offer.fromPlayerId)
                players[playerId] = mutedPlayer
                silenceSuffix = "，并承诺圆桌绝不投 \(offer.fromPlayerName)"
            }
            GameLogger.shared.info("LEVERAGE", "\(offer.toPlayerName) 接受勒索交易，把柄卡已撕毁，转移物品=\(transferredName ?? "无") silence=\(offer.demandSilence)")
            recordHighlight(kind: "blackmail", actor: offer.fromPlayerName, target: offer.toPlayerName, item: transferredName ?? (offer.demandSilence ? "封口禁票协议" : "封口协议"), x: players[playerId]?.x ?? 0, y: players[playerId]?.y ?? 0)
            let suffix = transferredName.map { "，交出了「\($0)」" } ?? ""
            return CommandOutcome(accepted: true, message: "🤝 交易达成\(suffix)\(silenceSuffix)，对方把柄卡已当场撕毁！")
        } else {
            offer.status = "rejected"
            blackmailOffers[oIdx] = offer
            GameLogger.shared.info("LEVERAGE", "\(offer.toPlayerName) 硬刚拒绝了 \(offer.fromPlayerName) 的勒索！")
            return CommandOutcome(accepted: true, message: "你硬刚拒绝了交易！小心对方在圆桌甩出把柄卡！")
        }
    }

    private func handleTearLeverageCard(playerId: String, cardId: String) -> CommandOutcome {
        guard let idx = leverageCards.firstIndex(where: { $0.id == cardId }),
              leverageCards[idx].holderId == playerId,
              !leverageCards[idx].isTorn else {
            return CommandOutcome(accepted: false, message: "无法撕毁该把柄卡")
        }
        leverageCards[idx].isTorn = true
        let tName = leverageCards[idx].targetPlayerName
        GameLogger.shared.info("LEVERAGE", "持有者 \(playerId) 主动撕毁了 \(tName) 的把柄卡")
        return CommandOutcome(accepted: true, message: "你当场撕毁了 \(tName) 的把柄卡！")
    }

    private func handlePresentLeverageCard(playerId: String, cardId: String, slogan: String) -> CommandOutcome {
        guard phase == .roundtable, var rt = roundtable, let actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false, message: "只能在圆桌庭审时拍桌亮把柄卡")
        }
        guard let idx = leverageCards.firstIndex(where: { $0.id == cardId }),
              leverageCards[idx].holderId == playerId,
              !leverageCards[idx].isTorn else {
            return CommandOutcome(accepted: false, message: "把柄卡无效或已经被撕毁！")
        }
        leverageCards[idx].isPresented = true
        let card = leverageCards[idx]
        let shout = slogan.isEmpty ? "我抓了他个现行！" : slogan
        let displayRoom = card.stickerTorn ? card.roomName : (card.fakeRoomName ?? card.roomName)
        let displayAct = card.stickerTorn ? card.looksSuspiciousBecause : (card.fakeActLabel ?? card.looksSuspiciousBecause)
        let relation = "目击咬住 \(card.targetPlayerName)：[\(card.clockTimeText) \(displayRoom)] 有人撞见这个人\(displayAct)。"
        let entry = PresentedEvidence(
            id: UUID().uuidString,
            presenterId: playerId,
            targetPlayerId: card.targetPlayerId,
            itemId: card.id,
            itemName: "抓现行把柄卡：\(displayAct)",
            tags: ["目击铁证", card.clockTimeText, displayRoom],
            slogan: shout,
            relationText: relation,
            linkedPlayerIds: [card.targetPlayerId],
            timestamp: matchTime,
            isPolaroid: true,
            canRipSticker: card.isForged || !card.stickerTorn,
            displayRoomName: displayRoom,
            displayActLabel: displayAct,
            stickerOffsetX: card.stickerTorn ? 0 : card.stickerOffsetX,
            stickerOffsetY: card.stickerTorn ? 0 : card.stickerOffsetY,
            stickerRotation: card.stickerTorn ? 0 : card.stickerRotation,
            targetRoleId: card.targetRoleId
        )
        rt.presented.append(entry)
        let weight = FactEngine.credibilityWeight(for: actor.credibility)
        let boosted = Int((38.0 * weight).rounded())
        rt.suspicionScores[card.targetPlayerId, default: 0] = min(100, rt.suspicionScores[card.targetPlayerId, default: 0] + boosted)
        if let target = players[card.targetPlayerId] {
            recordFact(subject: target, verb: .snappedPhoto, itemId: card.id, itemName: displayAct, roomId: roomIdForName(displayRoom), isForged: card.isForged && !card.stickerTorn, isPublic: true)
        }
        rt.detectedConflicts = mergedConflicts()
        roundtable = rt
        announce("📸 \(actor.displayName) 拍桌甩出把柄卡：「[\(card.clockTimeText) \(displayRoom)] 撞见 \(card.targetPlayerName) \(displayAct)！」")
        recordHighlight(kind: "present", actor: actor.displayName, target: card.targetPlayerName, item: "抓现行把柄卡", x: scenario.map.roundtableAnchor.x, y: scenario.map.roundtableAnchor.y)
        return CommandOutcome(accepted: true, message: "已拍桌甩出抓现行把柄卡！")
    }

    private func handlePresentEvidence(playerId: String, itemId: String, targetId: String?, slogan: String) -> CommandOutcome {
        guard phase == .roundtable, var rt = roundtable, let actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard var item = items[itemId] else { return CommandOutcome(accepted: false) }
        // Must hold the item or have already revealed it
        guard item.location == .player(playerId: playerId) || item.isEvidenceRevealed else {
            return CommandOutcome(accepted: false, message: "你手里没有这件证物")
        }
        item.isEvidenceRevealed = true
        items[itemId] = item

        let shout = slogan.isEmpty ? (scenario.dialogues.roundtablePrompts.randomElement() ?? "看这个！") : slogan
        let people = playerOrder.compactMap { pid -> CourtPerson? in
            guard let p = players[pid] else { return nil }
            return CourtPerson(player: p)
        }
        let briefing = EvidenceRelations.briefing(item: item, scenario: scenario, people: people)
        let targetPerson = targetId.flatMap { tid in people.first(where: { $0.id == tid }) }
        let targetLabel = targetPerson.map { EvidenceRelations.label($0, scenario: scenario) }
        let best = targetId.map { briefing.bestStrength(for: $0) } ?? 0
        let strongLabels = briefing.strongPlayerIds.compactMap { pid in
            people.first(where: { $0.id == pid }).map { EvidenceRelations.label($0, scenario: scenario) }
        }
        let fit = EvidenceRelations.accusationFit(
            itemName: item.name,
            targetLabel: targetLabel,
            bestStrength: best,
            strongLabels: strongLabels
        )
        let entry = PresentedEvidence(
            id: UUID().uuidString,
            presenterId: playerId,
            targetPlayerId: targetId,
            itemId: item.id,
            itemName: item.name,
            tags: Array(item.tags).sorted(),
            slogan: shout,
            relationText: briefing.headline + " " + fit,
            linkedPlayerIds: briefing.strongPlayerIds,
            timestamp: matchTime,
            canTestBlood: item.tags.contains("bloody") || item.hasFakeBlood
        )
        rt.presented.append(entry)
        let weight = FactEngine.credibilityWeight(for: actor.credibility)
        if let tid = targetId {
            let baseDelta = EvidenceRelations.suspicionDelta(bestStrength: best, tags: item.tags)
            let entBoost = EntropyEngine.modifiers(for: matchEntropy).suspicionGainMultiplier
            let scaledBase = max(1, Int((Double(baseDelta) * weight * entBoost).rounded()))
            let impact = GroupDynamicsEngine.evaluateAccusation(
                baseDelta: scaledBase,
                accuserId: playerId,
                accuserCredibility: actor.credibility,
                targetId: tid,
                state: groupDynamics
            )
            groupDynamics = impact.updatedState
            rt.suspicionScores[tid, default: 0] = min(100, rt.suspicionScores[tid, default: 0] + impact.effectiveDelta)
            if let targetP = players[tid] {
                recordFact(subject: targetP, verb: .accused, itemId: item.id, itemName: item.name, roomId: targetP.roomId, tags: item.tags, isForged: item.hasFakeBlood, isPublic: true)
            }
            settleContractBreaches(ContractEngine.evaluateAccusationBreaches(contracts: universalContracts, accuserId: playerId, targetId: tid))
        }
        let prevConflictCount = rt.detectedConflicts.count
        rt.detectedConflicts = mergedConflicts()
        if rt.detectedConflicts.count > prevConflictCount {
            applyEntropy(.conflictDetected)
        }
        roundtable = rt

        let targetName = targetLabel ?? "全场"
        announce("💥 \(actor.displayName) 拍桌亮出【\(item.name)】指控 \(targetName)。\(fit)")
        recordHighlight(kind: "present", actor: actor.displayName, target: targetName, item: item.name, x: scenario.map.roundtableAnchor.x, y: scenario.map.roundtableAnchor.y)
        return CommandOutcome(accepted: true)
    }

    private func handleObjectEvidence(playerId: String, presentedId: String, counterItemId: String?, slogan: String) -> CommandOutcome {
        guard phase == .roundtable, var rt = roundtable, let actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false, message: "当前无法发起反对")
        }
        guard let idx = rt.presented.firstIndex(where: { $0.id == presentedId }) else {
            return CommandOutcome(accepted: false, message: "找不到该指控")
        }
        guard !rt.presented[idx].wasObjected else {
            return CommandOutcome(accepted: false, message: "这条指控已经被反驳过了！")
        }
        let accuserId = rt.presented[idx].presenterId
        guard accuserId != playerId else {
            return CommandOutcome(accepted: false, message: "不能反对你自己拍的证据")
        }

        // Check counter item or once-per-round fierce oral rebuttal
        var usedItemName: String? = nil
        if let cid = counterItemId, var cItem = items[cid], cItem.location == .player(playerId: playerId) {
            cItem.isEvidenceRevealed = true
            items[cid] = cItem
            usedItemName = cItem.name
        } else {
            guard !rt.objectedByPlayers.contains(playerId) else {
                return CommandOutcome(accepted: false, message: "本轮口头反对已用完，请选用反证物品！")
            }
            rt.objectedByPlayers.insert(playerId)
        }

        rt.presented[idx].wasObjected = true
        let clearedTargetId = rt.presented[idx].targetPlayerId ?? playerId
        let objWeight = FactEngine.credibilityWeight(for: actor.credibility)
        let reduction = max(8, Int((Double(usedItemName != nil ? 30 : 18) * objWeight).rounded()))
        let rebound = max(6, Int((16.0 * objWeight).rounded()))
        rt.suspicionScores[clearedTargetId] = max(0, (rt.suspicionScores[clearedTargetId] ?? 0) - reduction)
        rt.suspicionScores[accuserId, default: 0] = min(100, rt.suspicionScores[accuserId, default: 0] + rebound)
        if usedItemName != nil {
            crackCredibility(for: accuserId)
        }
        settleContractBreaches(ContractEngine.evaluateObjectionBreaches(contracts: universalContracts, objectorId: playerId, presenterId: accuserId))

        let accuserName = players[accuserId]?.displayName ?? "对方"
        let shout = slogan.isEmpty ? "反对！你撒谎！" : slogan
        let banner = usedItemName.map { "⚡️ 反对！\(actor.displayName) 甩出「\($0)」：「\(shout)」—— 嫌疑反弹给 \(accuserName)！" }
            ?? "⚡️ 反对！\(actor.displayName) 当庭怒怼：「\(shout)」—— 嫌疑反弹给 \(accuserName)！"
        rt.lastObjectionBanner = banner
        rt.lastObjectionSeq += 1
        roundtable = rt

        announce(banner)
        GameLogger.shared.info("COURT", "\(actor.displayName) 反对 \(accuserName) 的指控 (反证=\(usedItemName ?? "口头反击"))")
        recordHighlight(kind: "present", actor: actor.displayName, target: accuserName, item: usedItemName ?? "当庭反对", x: scenario.map.roundtableAnchor.x, y: scenario.map.roundtableAnchor.y)
        return CommandOutcome(accepted: true, message: "⚡️ 反对成功！对方逻辑被当场震碎！")
    }

    private func handleDetectiveSearch(playerId: String, targetId: String) -> CommandOutcome {
        guard phase == .roundtable, var rt = roundtable, var detective = players[playerId], let target = players[targetId] else {
            return CommandOutcome(accepted: false)
        }
        guard detective.isDetective, !rt.detectiveSearchUsed, playerId != targetId, detective.status == .alive else {
            return CommandOutcome(accepted: false, message: "无搜身权或本轮已使用")
        }
        guard detective.credibility > 0 else {
            return CommandOutcome(accepted: false, message: "📣 信用破产！处于「狼来了」状态无法发起搜身豪赌，先拼出铁证洗白吧！")
        }
        rt.detectiveSearchUsed = true

        let targetItems = items.values.filter { $0.location == .player(playerId: targetId) }
        let dirtyItem = targetItems.first { $0.tags.contains("bloody") || $0.tags.contains("murderWeapon") || $0.tags.contains("incriminating") || $0.tags.contains("stolenCandidate") }

        if let found = dirtyItem {
            var revealed = found
            revealed.isEvidenceRevealed = true
            items[found.id] = revealed
            detective.stats.searchesSucceeded += 1
            players[playerId] = detective
            rt.suspicionScores[targetId, default: 0] = min(100, rt.suspicionScores[targetId, default: 0] + 45)
            rt.searchBannerText = "🔍 搜身大成功！在 \(target.displayName) 身上搜出【\(found.name)】！"
            announce(rt.searchBannerText!)
            recordHighlight(kind: "searchHit", actor: detective.displayName, target: target.displayName, item: found.name, x: scenario.map.roundtableAnchor.x, y: scenario.map.roundtableAnchor.y)
        } else {
            // Detective loses badge + clown nose + cracks credibility!
            detective.isDetective = false
            detective.stains.insert(.clownNose)
            detective.stats.searchesFailed += 1
            detective.credibility = max(0, detective.credibility - 1)
            players[playerId] = detective
            rt.searchBannerText = "🤡 翻车社死！\(target.displayName) 身上清白无物，侦探徽章与信用徽章同时碎裂！"
            announce(rt.searchBannerText!)
            recordHighlight(kind: "searchFail", actor: detective.displayName, target: target.displayName, item: nil, x: scenario.map.roundtableAnchor.x, y: scenario.map.roundtableAnchor.y)
        }

        transferContact(catA: "player", idA: playerId, catB: "player", idB: targetId, rate: 0.28)
        roundtable = rt
        return CommandOutcome(accepted: true)
    }

    private func handleImpeach(playerId: String) -> CommandOutcome {
        guard phase == .roundtable, var rt = roundtable, let p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        rt.impeachVotes.insert(playerId)
        let aliveCount = players.values.filter { $0.status == .alive }.count
        if rt.impeachVotes.count >= max(2, (aliveCount + 1) / 2) {
            for pid in playerOrder {
                if var pl = players[pid], pl.isDetective {
                    pl.isDetective = false
                    pl.stains.insert(.clownNose)
                    players[pid] = pl
                    announce("弹劾通过！\(pl.displayName) 的侦探徽章被当场剥夺！")
                }
            }
        }
        roundtable = rt
        return CommandOutcome(accepted: true)
    }

    private func handleCastVote(playerId: String, targetId: String) -> CommandOutcome {
        guard phase == .roundtable, var rt = roundtable, let voter = players[playerId], voter.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        if targetId != "skip" && players[targetId] == nil {
            return CommandOutcome(accepted: false)
        }
        // Enforce Polaroid silence deal: cannot vote out someone you promised silence to!
        if targetId != "skip" && voter.silencedAgainstPlayerIds.contains(targetId) {
            let holderName = players[targetId]?.displayName ?? "对方"
            return CommandOutcome(accepted: false, message: "🤐 你已签下封口协议，本局不能投票指控 \(holderName)！")
        }
        rt.votes[playerId] = targetId
        let breachedVoteIds = ContractEngine.evaluateVoteBreaches(contracts: universalContracts, voterId: playerId, votedTargetId: targetId)
        settleContractBreaches(breachedVoteIds)
        for fid in ContractEngine.evaluateVoteFulfilled(contracts: universalContracts, voterId: playerId, votedTargetId: targetId) {
            if let idx = universalContracts.firstIndex(where: { $0.id == fid }) {
                universalContracts[idx].status = .fulfilled
                contractFulfilledCount += 1
            }
        }

        // Check for dramatic PLASTIC ALLIANCE BETRAYAL with point steal!
        if targetId != "skip" {
            for idx in secretPacts.indices where secretPacts[idx].status == "active" {
                let p = secretPacts[idx]
                let isPair = (p.proposerId == playerId && p.targetId == targetId) || (p.targetId == playerId && p.proposerId == targetId)
                if isPair {
                    secretPacts[idx].status = "betrayed"
                    secretPacts[idx].betrayedById = playerId
                    betrayalCount += 1
                    let stealAmount = (nightModifier == .doubleTrouble) ? 50 : 35
                    var stolen = stealAmount
                    if var ally = players[targetId] {
                        stolen = min(stealAmount, max(0, ally.score))
                        ally.score = max(0, ally.score - stolen)
                        players[targetId] = ally
                    }
                    var traitor = voter
                    traitor.stats.betrayedAlly = true
                    traitor.score += max(stealAmount, stolen)
                    players[playerId] = traitor
                    completeBonusIfMatching(for: playerId, kind: .betrayAlly)
                    let allyName = players[targetId]?.displayName ?? "盟友"
                    let msg = "💔 塑料同盟当场背刺！\(voter.displayName) 反手把盟友 \(allyName) 投了，夺走 \(max(stealAmount, stolen)) 分！！"
                    rt.betrayalBanner = msg
                    rt.betrayalSeq += 1
                    announce(msg)
                    pushFeed(msg)
                    GameLogger.shared.info("PACT", msg)
                    recordHighlight(kind: "betrayal", actor: voter.displayName, target: allyName, item: "背刺夺走\(max(stealAmount, stolen))分", x: scenario.map.roundtableAnchor.x, y: scenario.map.roundtableAnchor.y)
                }
            }
        }

        roundtable = rt

        let aliveCount = players.values.filter { $0.status == .alive }.count
        if rt.votes.count >= aliveCount {
            finalizeRoundtableVote()
        }
        return CommandOutcome(accepted: true)
    }

    private func finalizeRoundtableVote() {
        guard let rt = roundtable else { return }
        var counts: [String: Int] = [:]
        for (_, t) in rt.votes {
            counts[t, default: 0] += 1
        }
        let sorted = counts.sorted { $0.value > $1.value }
        let topTarget: String?
        if let first = sorted.first, first.key != "skip" {
            if sorted.count >= 2 && sorted[1].value == first.value {
                let tiedIds = sorted.filter { $0.value == first.value && $0.key != "skip" }.map(\.key)
                let zeroCredIds = tiedIds.filter { (players[$0]?.credibility ?? FactEngine.maxCredibility) == 0 }
                let trustedIds = tiedIds.filter { (players[$0]?.credibility ?? FactEngine.maxCredibility) > 0 }
                if zeroCredIds.count == 1 && !trustedIds.isEmpty, let unluckyId = zeroCredIds.first {
                    topTarget = unluckyId
                    if let name = players[unluckyId]?.displayName {
                        pushFeed("📣 信用破产！\(name) 在平票中被直接判定劣势出局！")
                    }
                } else {
                    topTarget = nil // tie
                }
            } else {
                topTarget = first.key
            }
        } else {
            topTarget = nil
        }

        if let jailedId = topTarget, var victim = players[jailedId] {
            victim.status = .jailed
            if !victim.isKiller { victim.stats.wasWronglyJailed = true }
            if let cellar = scenario.map.rooms.first(where: { $0.isBasement }) {
                let rect = cellar.worldRect(tileSize: scenario.map.tileSize)
                victim.x = (rect.minX + rect.maxX) * 0.5
                victim.y = (rect.minY + rect.maxY) * 0.5
                victim.roomId = cellar.id
            }
            players[jailedId] = victim
            recordHighlight(kind: "voteOut", actor: nil, target: victim.displayName, item: nil, x: scenario.map.roundtableAnchor.x, y: scenario.map.roundtableAnchor.y)
            announce("投票结果：\(victim.displayName) 被五花大绑关进了地下室！")

            if victim.isKiller {
                concludeMatch(winner: "innocents")
                return
            } else if rt.isFinalVote {
                concludeMatch(winner: "killer")
                return
            }
        } else {
            applyEntropy(.voteSplit)
            announce("无人被投出！\(rt.isFinalVote ? "天亮了，警察破门而入！" : "继续回到山庄调查！")")
            if rt.isFinalVote {
                concludeMatch(winner: "nobody")
                return
            }
        }

        // Settle unbreached round-scoped promises (doNotAccuse / doNotObject) as fulfilled!
        for idx in universalContracts.indices where universalContracts[idx].status == .active {
            switch universalContracts[idx].condition {
            case .doNotAccuse, .doNotObject:
                universalContracts[idx].status = .fulfilled
                contractFulfilledCount += 1
            case .voteFor:
                break
            }
        }

        roundtable = nil
        phase = .freeRoam
        let elapsed = max(0, matchTime - freeRoamStartTime)
        phaseTimer = max(45.0, freeRoamDurationSec - elapsed)
    }

    private func handleGhostHaunt(playerId: String, fixtureId: String) -> CommandOutcome {
        guard phase == .freeRoam, var p = players[playerId], (p.status == .dead || p.status == .jailed) else {
            return CommandOutcome(accepted: false)
        }
        guard matchTime - p.lastGhostHauntTime >= 15.0 else {
            return CommandOutcome(accepted: false, message: "鬼魂搞事冷却中")
        }
        guard let f = scenario.map.fixtures.first(where: { $0.id == fixtureId }) else {
            return CommandOutcome(accepted: false)
        }
        p.lastGhostHauntTime = matchTime
        p.stats.hauntsCount += 1
        p.stats.ghostPrankPoints += 8
        players[playerId] = p
        announce("👻 「\(f.name)」突然发出诡异的响动！")
        recordHighlight(kind: "ghostHaunt", actor: p.displayName, target: f.name, item: nil, x: f.x, y: f.y)
        return CommandOutcome(accepted: true, message: "已制造灵异动静！（恶作剧+8）")
    }

    // MARK: - Tactile Forgery, Inspection & Ghost Mischief

    private func handleSmearFakeBlood(playerId: String, itemId: String, overApplied: Bool) -> CommandOutcome {
        guard phase == .freeRoam, var p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false, message: "当前无法涂抹假血")
        }
        guard var item = items[itemId], item.location == .player(playerId: playerId) else {
            return CommandOutcome(accepted: false, message: "这件物品不在你口袋里")
        }
        guard !item.tags.contains("murderWeapon") else {
            return CommandOutcome(accepted: false, message: "真凶器已经沾满真血了")
        }
        guard spendFocus(for: playerId, kind: .plantOrForge) else {
            return CommandOutcome(accepted: false, message: "⚡ 专注度不足，暂时无法伪造假血")
        }
        if let updated = players[playerId] { p = updated }
        item.hasFakeBlood = true
        item.forgedByPlayerId = playerId
        item.tags.insert("bloody")
        item.tags.insert("fakeBloodSmeared")
        items[itemId] = item

        p.stats.forgeriesCount += 1
        p.stats.actionsCount += 1
        if overApplied {
            p.stains.insert(.syrupHand)
            appendDecal(DecalRecord(
                id: nextDecalID,
                x: p.x,
                y: p.y,
                angle: p.facingAngle,
                colorHex: "#FF5C8D",
                shoeType: .none,
                kind: "fakeBlood",
                opacity: 0.85,
                createdAt: matchTime
            ))
        }
        players[playerId] = p
        applyTrace(kind: "fakeBlood", intensity: 0.90, sourceActorId: playerId, cat: "item", id: itemId)
        applyTrace(kind: "fakeBlood", intensity: overApplied ? 0.72 : 0.45, sourceActorId: playerId, cat: "player", id: playerId)
        evaluateDominoReactions(for: playerId, extraEnvTags: ["contact"], targetTags: ["fakeBlood"])
        matchEntropy = EntropyEngine.applyEvent(.forgery, to: matchEntropy)
        recordHighlight(kind: "plant", actor: p.displayName, target: "假血浆", item: item.name, x: p.x, y: p.y)
        let msg = overApplied
            ? "噗嗤！假血挤爆了！「\(item.name)」变成假凶器，但你手心沾了糖浆破绽！"
            : "已悄悄给「\(item.name)」涂上逼真假血！快塞进死对头口袋！"
        return CommandOutcome(accepted: true, message: msg)
    }

    private func handleEquipFakeShoeCover(playerId: String, fixtureId: String) -> CommandOutcome {
        guard phase == .freeRoam, var p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard let f = scenario.map.fixtures.first(where: { $0.id == fixtureId && $0.hasCapability(.disguiseStation) }),
              let rawShoe = f.payload, let fakeShoe = ShoeType(rawValue: rawShoe) else {
            return CommandOutcome(accepted: false, message: "找不到伪装点")
        }
        guard hypot(p.x - f.x, p.y - f.y) <= interactRange else {
            return CommandOutcome(accepted: false, message: "离鞋架太远")
        }
        p.fakeShoeType = fakeShoe
        p.fakeFootprintCharge = 5
        p.lastFootprintPos = Point2D(x: p.x, y: p.y)
        p.stats.forgeriesCount += 1
        p.stats.actionsCount += 1
        players[playerId] = p
        recordHighlight(kind: "swapShoes", actor: p.displayName, target: "假\(fakeShoe.displayName)套", item: nil, x: f.x, y: f.y)
        return CommandOutcome(accepted: true, message: "套上假「\(fakeShoe.displayName)」鞋套！接下来 5 步会亲手踩出假脚印！")
    }

    private func handleTamperPolaroid(
        playerId: String,
        cardId: String,
        fakeRoomName: String?,
        fakeActLabel: String?,
        offsetX: Double,
        offsetY: Double,
        rotation: Double
    ) -> CommandOutcome {
        guard phase == .freeRoam || phase == .roundtable, var p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard let idx = leverageCards.firstIndex(where: { $0.id == cardId && $0.holderId == playerId && !$0.isTorn }) else {
            return CommandOutcome(accepted: false, message: "拍立得照片无效或已撕毁")
        }
        let changedRoom = (fakeRoomName?.isEmpty == false && fakeRoomName != leverageCards[idx].roomName) ? fakeRoomName : nil
        let changedAct = (fakeActLabel?.isEmpty == false && fakeActLabel != leverageCards[idx].looksSuspiciousBecause) ? fakeActLabel : nil
        guard changedRoom != nil || changedAct != nil else {
            return CommandOutcome(accepted: false, message: "请至少把一张假贴纸盖到照片上！")
        }
        guard spendFocus(for: playerId, kind: .plantOrForge) else {
            return CommandOutcome(accepted: false, message: "⚡ 专注度不足，暂时无法篡改照片")
        }
        if let updated = players[playerId] { p = updated }
        leverageCards[idx].fakeRoomName = changedRoom
        leverageCards[idx].fakeActLabel = changedAct
        leverageCards[idx].stickerOffsetX = clamp(offsetX, min: -38, max: 38)
        leverageCards[idx].stickerOffsetY = clamp(offsetY, min: -28, max: 28)
        leverageCards[idx].stickerRotation = clamp(rotation, min: -28, max: 28)
        leverageCards[idx].isForged = true
        leverageCards[idx].stickerTorn = false

        p.stats.forgeriesCount += 1
        p.stats.actionsCount += 1
        let sloppy = abs(offsetX) > 10 || abs(offsetY) > 10 || abs(rotation) > 8
        if sloppy || Int.random(in: 0..<100) < 45 {
            p.stains.insert(.inkSmudge)
        }
        applyEntropy(.forgery)
        players[playerId] = p
        let msg = sloppy
            ? "✂️ 贴纸粘好了——但好像歪了一点露出原字，圆桌小心被人撕穿！"
            : "✂️ 已将假贴纸严丝合缝贴上照片！快去圆桌带节奏！"
        return CommandOutcome(accepted: true, message: msg)
    }

    private func handleInspectEvidence(playerId: String, presentedId: String) -> CommandOutcome {
        guard phase == .roundtable, var rt = roundtable, let inspector = players[playerId], inspector.status == .alive else {
            return CommandOutcome(accepted: false, message: "只能在圆桌验真伪")
        }
        guard let idx = rt.presented.firstIndex(where: { $0.id == presentedId }) else {
            return CommandOutcome(accepted: false, message: "找不到该证物")
        }
        guard rt.presented[idx].canTestBlood && rt.presented[idx].inspectionState == "none" else {
            return CommandOutcome(accepted: false, message: "这件证物无法再做血迹检测")
        }
        let itemId = rt.presented[idx].itemId
        let accuserId = rt.presented[idx].presenterId
        let targetId = rt.presented[idx].targetPlayerId
        let itemName = rt.presented[idx].itemName
        let isFake = items[itemId]?.hasFakeBlood == true

        rt.inspectionSeq += 1
        if isFake {
            rt.presented[idx].inspectionState = "fakeBlood"
            rt.presented[idx].wasObjected = true
            rt.suspicionScores[accuserId, default: 0] = min(100, rt.suspicionScores[accuserId, default: 0] + 32)
            if let tid = targetId {
                rt.suspicionScores[tid, default: 0] = max(0, rt.suspicionScores[tid, default: 0] - 26)
                let backlash = GroupDynamicsEngine.evaluateBacklash(clearedTargetId: tid, state: groupDynamics)
                for instId in backlash.instigatorIds {
                    rt.suspicionScores[instId, default: 0] = min(100, rt.suspicionScores[instId, default: 0] + backlash.suspicionPenalty)
                }
            }
            if var inspMut = players[playerId] {
                inspMut.focus = ScarcityEngine.refundForDeduction(current: inspMut.focus)
                players[playerId] = inspMut
            }
            addStain(.clownNose, to: accuserId)
            crackCredibility(for: accuserId)
            let forgerId = items[itemId]?.forgedByPlayerId ?? accuserId
            if var f = players[forgerId] {
                f.stats.forgeryCaughtCount += 1
                f.score = max(0, f.score - 20)
                players[forgerId] = f
            }
            if let accuser = players[accuserId] {
                recordFact(subject: accuser, verb: .bloodTested, itemId: itemId, itemName: itemName, roomId: accuser.roomId, isForged: true, isPublic: true)
            }
            applyEntropy(.forgeryExposed)
            rt.activeInspection = InspectionReveal(
                seq: rt.inspectionSeq,
                presentedId: presentedId,
                inspectorName: inspector.displayName,
                itemName: itemName,
                mode: "bloodTest",
                result: "fakeBlood",
                headline: "🧪 试纸变亮粉！竟是舞台假血糖浆！",
                trueDetail: "检出玉米糖浆与色素",
                fakeDetail: "甩证人当场社死！",
                timestamp: matchTime
            )
            announce("🧪 惊天反转！\(inspector.displayName) 当庭测出「\(itemName)」竟然是假血糖浆！甩证人社死变小丑！")
            recordHighlight(kind: "searchFail", actor: inspector.displayName, target: players[accuserId]?.displayName, item: itemName, x: scenario.map.roundtableAnchor.x, y: scenario.map.roundtableAnchor.y)
        } else {
            rt.presented[idx].inspectionState = "trueBlood"
            if let tid = targetId {
                rt.suspicionScores[tid, default: 0] = min(100, rt.suspicionScores[tid, default: 0] + 22)
            }
            rt.activeInspection = InspectionReveal(
                seq: rt.inspectionSeq,
                presentedId: presentedId,
                inspectorName: inspector.displayName,
                itemName: itemName,
                mode: "bloodTest",
                result: "trueBlood",
                headline: "🩸 试纸转暗红！确凿真血实锤！",
                trueDetail: "检测到真实人类血红蛋白",
                fakeDetail: nil,
                timestamp: matchTime
            )
            announce("🩸 试纸变暗红！「\(itemName)」竟是真的凶案血迹！全场倒吸一口冷气！")
        }
        roundtable = rt
        return CommandOutcome(accepted: true)
    }

    private func handleTearPolaroidSticker(playerId: String, presentedId: String) -> CommandOutcome {
        guard phase == .roundtable, var rt = roundtable, let inspector = players[playerId], inspector.status == .alive else {
            return CommandOutcome(accepted: false, message: "只能在圆桌撕胶带")
        }
        guard let idx = rt.presented.firstIndex(where: { $0.id == presentedId }), rt.presented[idx].isPolaroid else {
            return CommandOutcome(accepted: false, message: "这不是拍立得照片")
        }
        guard rt.presented[idx].canRipSticker && rt.presented[idx].inspectionState == "none" else {
            return CommandOutcome(accepted: false, message: "贴纸已经撕过了")
        }
        let cardId = rt.presented[idx].itemId
        guard let cardIdx = leverageCards.firstIndex(where: { $0.id == cardId }) else {
            return CommandOutcome(accepted: false, message: "找不到原始底片")
        }
        let card = leverageCards[cardIdx]
        leverageCards[cardIdx].stickerTorn = true
        let accuserId = rt.presented[idx].presenterId
        let targetId = rt.presented[idx].targetPlayerId

        rt.presented[idx].canRipSticker = false
        rt.presented[idx].displayRoomName = card.roomName
        rt.presented[idx].displayActLabel = card.looksSuspiciousBecause
        rt.presented[idx].stickerOffsetX = 0
        rt.presented[idx].stickerOffsetY = 0
        rt.presented[idx].stickerRotation = 0
        rt.inspectionSeq += 1

        if card.isForged {
            rt.presented[idx].inspectionState = "forgedPhoto"
            rt.presented[idx].wasObjected = true
            rt.suspicionScores[accuserId, default: 0] = min(100, rt.suspicionScores[accuserId, default: 0] + 30)
            if let tid = targetId {
                rt.suspicionScores[tid, default: 0] = max(0, rt.suspicionScores[tid, default: 0] - 24)
                let backlash = GroupDynamicsEngine.evaluateBacklash(clearedTargetId: tid, state: groupDynamics)
                for instId in backlash.instigatorIds {
                    rt.suspicionScores[instId, default: 0] = min(100, rt.suspicionScores[instId, default: 0] + backlash.suspicionPenalty)
                }
            }
            if var inspMut = players[playerId] {
                inspMut.focus = ScarcityEngine.refundForDeduction(current: inspMut.focus)
                players[playerId] = inspMut
            }
            addStain(.clownNose, to: accuserId)
            crackCredibility(for: accuserId)
            if var f = players[accuserId] {
                f.stats.forgeryCaughtCount += 1
                f.score = max(0, f.score - 20)
                players[accuserId] = f
            }
            if let accuser = players[accuserId] {
                recordFact(subject: accuser, verb: .stickerRipped, itemId: cardId, itemName: "抓拍照片", roomId: roomIdForName(card.roomName), isForged: true, isPublic: true)
            }
            applyEntropy(.forgeryExposed)
            rt.activeInspection = InspectionReveal(
                seq: rt.inspectionSeq,
                presentedId: presentedId,
                inspectorName: inspector.displayName,
                itemName: "抓拍照片",
                mode: "stickerRip",
                result: "forgedPhoto",
                headline: "❌ 刺啦！撕出真底片，竟是假贴纸 P 图！",
                trueDetail: "真底片：[\(card.roomName)] \(card.looksSuspiciousBecause)",
                fakeDetail: "伪造内容：[\(card.fakeRoomName ?? card.roomName)] \(card.fakeActLabel ?? card.looksSuspiciousBecause)",
                timestamp: matchTime
            )
            announce("✂️ 哗啦！\(inspector.displayName) 当庭撕掉假贴纸，暴露了 \(players[accuserId]?.displayName ?? "对方") 竟在用 P 图栽赃！")
        } else {
            rt.presented[idx].inspectionState = "realPhoto"
            if let tid = targetId {
                rt.suspicionScores[tid, default: 0] = min(100, rt.suspicionScores[tid, default: 0] + 18)
            }
            rt.activeInspection = InspectionReveal(
                seq: rt.inspectionSeq,
                presentedId: presentedId,
                inspectorName: inspector.displayName,
                itemName: "抓拍照片",
                mode: "stickerRip",
                result: "realPhoto",
                headline: "📸 原片无贴纸，确实是真抓拍！",
                trueDetail: "原片实录：[\(card.roomName)] \(card.looksSuspiciousBecause)",
                fakeDetail: nil,
                timestamp: matchTime
            )
            announce("📸 原片无造假痕迹！\(card.targetPlayerName) 在圆桌更加百口莫辩！")
        }
        roundtable = rt
        return CommandOutcome(accepted: true)
    }

    private func handleGhostTugDoor(playerId: String, doorId: String, hold: Bool) -> CommandOutcome {
        guard phase == .freeRoam, var p = players[playerId], (p.status == .dead || p.status == .jailed) else {
            return CommandOutcome(accepted: false)
        }
        guard let dDef = scenario.map.doors.first(where: { $0.id == doorId }) else {
            return CommandOutcome(accepted: false, message: "门不存在")
        }
        if !hold {
            if doorTugs[doorId]?.ghostId == playerId {
                doorTugs.removeValue(forKey: doorId)
                if var ds = doors[doorId] {
                    ds.isLocked = false
                    ds.lockExpiresAt = nil
                    doors[doorId] = ds
                }
            }
            return CommandOutcome(accepted: true)
        }
        guard matchTime - p.lastGhostDoorTime >= 4.0 || doorTugs[doorId]?.ghostId == playerId else {
            return CommandOutcome(accepted: false, message: "拽门冷却中")
        }
        if var tug = doorTugs[doorId], tug.ghostId == playerId {
            tug.gripStrength = min(1.0, tug.gripStrength + 0.25)
            tug.lastUpdateTime = matchTime
            doorTugs[doorId] = tug
        } else {
            doorTugs[doorId] = DoorTugState(
                doorId: doorId,
                ghostId: playerId,
                ghostName: p.displayName,
                gripStrength: 0.78,
                lastUpdateTime: matchTime
            )
            p.lastGhostDoorTime = matchTime
            p.stats.ghostPrankPoints += 6
            players[playerId] = p
            announce("🚪 「\(dDef.name)」的门把手突然被一股怪力死死拽住！")
            emitSoundRipple(x: dDef.x, y: dDef.y, label: "门响!", radius: 170, colorHex: "#FF80AB", duration: 1.8)
        }
        if var ds = doors[doorId] {
            ds.isLocked = true
            ds.lockExpiresAt = matchTime + 2.6
            doors[doorId] = ds
        }
        return CommandOutcome(accepted: true, message: "👻 正在死拽「\(dDef.name)」！活人撞门才能挣开！")
    }

    private func handleGhostThrowPaperPlane(playerId: String, angle: Double, power: Double, templateIndex: Int) -> CommandOutcome {
        guard phase == .freeRoam, var p = players[playerId], (p.status == .dead || p.status == .jailed) else {
            return CommandOutcome(accepted: false)
        }
        guard matchTime - p.lastGhostPlaneTime >= 10.0 else {
            return CommandOutcome(accepted: false, message: "折纸飞机冷却中")
        }
        let msg = ghostNoteTemplates[abs(templateIndex) % ghostNoteTemplates.count]
        let clampedPower = clamp(power, min: 0.25, max: 1.0)
        let speed = 220.0 + clampedPower * 240.0
        let plane = PaperPlaneEntity(
            id: UUID().uuidString,
            senderId: playerId,
            senderName: "匿名鬼影",
            x: p.x,
            y: p.y,
            vx: cos(angle) * speed,
            vy: sin(angle) * speed,
            message: msg,
            createdAt: matchTime,
            expiresAt: matchTime + 4.2
        )
        paperPlanes.append(plane)
        p.lastGhostPlaneTime = matchTime
        p.stats.ghostPrankPoints += 10
        players[playerId] = p
        emitSoundRipple(x: p.x, y: p.y, label: "嗖!", radius: 115, colorHex: "#CE93D8", duration: 1.1)
        return CommandOutcome(accepted: true, message: "✈️ 幽灵纸飞机已甩出！撞到谁就贴谁脸上！")
    }

    private func handleGhostBooNearest(playerId: String) -> CommandOutcome {
        guard phase == .freeRoam, var p = players[playerId], (p.status == .dead || p.status == .jailed) else {
            return CommandOutcome(accepted: false)
        }
        guard matchTime - p.lastGhostScareTime >= 14.0 else {
            return CommandOutcome(accepted: false, message: "蓄力吓人冷却中")
        }
        guard let target = players.values
            .filter({ $0.status == .alive && hypot($0.x - p.x, $0.y - p.y) <= 145 })
            .min(by: { hypot($0.x - p.x, $0.y - p.y) < hypot($1.x - p.x, $1.y - p.y) }) else {
            return CommandOutcome(accepted: false, message: "附近没有活人可以贴脸吓唬")
        }
        var t = target
        t.spookedUntil = matchTime + 2.2
        players[t.id] = t
        if var sess = activeTaskSessions[t.id] {
            sess.isActivelyChanneling = false
            activeTaskSessions[t.id] = sess
        }
        p.lastGhostScareTime = matchTime
        p.stats.ghostPrankPoints += 22
        p.stats.hauntsCount += 1
        players[playerId] = p
        announce("👻 「哈——！」\(t.displayName) 在角落被冷不丁吓得手一抖！")
        emitSoundRipple(x: t.x, y: t.y, label: "啊——!", radius: 210, colorHex: "#EA80FC", duration: 2.0)
        recordHighlight(kind: "ghostHaunt", actor: p.displayName, target: t.displayName, item: "贴脸惊吓", x: t.x, y: t.y)
        return CommandOutcome(accepted: true, message: "👻 吓到 \(t.displayName) 手滑打断！（恶作剧+22）")
    }

    private func handlePlaceGhostBet(playerId: String, kind: GhostBetKind) -> CommandOutcome {
        guard var p = players[playerId], (p.status == .dead || p.status == .jailed) else {
            return CommandOutcome(accepted: false, message: "只有出局或禁闭玩家才能下幽灵赌注")
        }
        p.ghostBet = GhostBet(kind: kind, placedAt: matchTime)
        players[playerId] = p
        return CommandOutcome(accepted: true, message: "🔮 已押注「\(kind.title)」，押中结算加40分并解锁预言家称号！")
    }

    private func handleJailVentPass(playerId: String, itemId: String) -> CommandOutcome {
        guard phase == .freeRoam, var p = players[playerId], p.status == .jailed else {
            return CommandOutcome(accepted: false, message: "只有被关禁闭的冤种才能走通风口扔物品")
        }
        guard var item = items[itemId], item.location == .player(playerId: playerId) else {
            return CommandOutcome(accepted: false, message: "口袋里没有这件物品")
        }
        let ventDestRoomId = scenario.map.fixtures.first(where: { $0.hasCapability(.ventPass) })?.payload ?? scenario.map.rooms.first?.id ?? p.roomId
        let spawn = scenario.map.spawnPoints.first(where: { $0.roomId == ventDestRoomId })
        let targetPos = spawn.map { Point2D(x: $0.x, y: $0.y) } ?? scenario.map.roundtableAnchor
        item.location = .floor(roomId: ventDestRoomId, x: targetPos.x + Double.random(in: -26...26), y: targetPos.y + Double.random(in: -26...26))
        items[itemId] = item
        p.stats.ghostPrankPoints += 12
        players[playerId] = p
        let roomName = scenario.map.rooms.first(where: { $0.id == ventDestRoomId })?.name ?? "大厅"
        announce("🕳 「哐当！」\(roomName) 的通风口突然掉出一件神秘东西……")
        return CommandOutcome(accepted: true, message: "已从通风口把「\(item.name)」偷偷丢进\(roomName)！")
    }

    private func advancePaperPlanes(dt: Double) {
        var remaining: [PaperPlaneEntity] = []
        for var plane in paperPlanes {
            if matchTime >= plane.expiresAt { continue }
            plane.x += plane.vx * dt
            plane.y += plane.vy * dt
            if plane.x < 0 || plane.x > scenario.map.worldWidth || plane.y < 0 || plane.y > scenario.map.worldHeight {
                continue
            }
            if let hit = players.values.first(where: { $0.status == .alive && $0.id != plane.senderId && hypot($0.x - plane.x, $0.y - plane.y) <= 28 }) {
                privateMessages.append(BlackmailNote(
                    id: UUID().uuidString,
                    fromPlayerId: plane.senderId,
                    toPlayerId: hit.id,
                    message: "✈️ [幽灵纸飞机] \(plane.message)",
                    timestamp: matchTime
                ))
                ghostRumors.append(GhostRumorNote(
                    id: UUID().uuidString,
                    recipientId: hit.id,
                    senderLabel: plane.senderName,
                    text: plane.message,
                    isTampered: plane.isTampered,
                    roomHint: plane.roomHint,
                    receivedAt: matchTime
                ))
                if ghostRumors.count > 24 {
                    ghostRumors.removeFirst(ghostRumors.count - 24)
                }
                if var sender = players[plane.senderId] {
                    sender.stats.ghostPrankPoints += 15
                    players[plane.senderId] = sender
                }
                pushFeed("✈️ 一只不知从哪飞来的纸飞机砸中了 \(hit.displayName)！")
                continue
            }
            remaining.append(plane)
        }
        paperPlanes = remaining
    }

    private func advanceDoorTugs(dt: Double) {
        for (doorId, var tug) in doorTugs {
            if matchTime - tug.lastUpdateTime > 1.3 {
                tug.gripStrength -= dt * 0.65
            } else {
                tug.gripStrength = min(1.0, tug.gripStrength + dt * 0.12)
            }
            if tug.gripStrength <= 0 {
                doorTugs.removeValue(forKey: doorId)
                if var ds = doors[doorId] {
                    ds.isLocked = false
                    ds.lockExpiresAt = nil
                    doors[doorId] = ds
                }
            } else {
                doorTugs[doorId] = tug
            }
        }
    }

    // MARK: - Universal Core Helpers (4D Facts, Credibility Economy, Pair Linking)

    private func roomIdForName(_ name: String) -> String {
        scenario.map.rooms.first(where: { $0.name == name })?.id ?? "unknown"
    }

    private func recordFact(
        subject: PlayerState,
        verb: FactVerb,
        itemId: String? = nil,
        itemName: String? = nil,
        roomId: String,
        tags: Set<String> = [],
        isForged: Bool = false,
        isPublic: Bool = false
    ) {
        let rName = scenario.map.rooms.first(where: { $0.id == roomId })?.name ?? roomId
        let newFact = WorldFact(
            id: "f_\(nextFactID)",
            subjectPlayerId: subject.id,
            subjectName: subject.displayName,
            verb: verb,
            itemId: itemId,
            itemName: itemName,
            roomId: roomId,
            roomName: rName,
            displayedClockSec: matchTime + clockOffsetSec,
            realClockSec: matchTime,
            tags: tags,
            isForged: isForged,
            isPublic: isPublic
        )
        worldFacts.append(newFact)
        if isPublic || verb == .killed || verb == .tamperedTime || verb == .triggeredPower {
            let seededObs = ObservationEngine.filterFact(
                newFact,
                observerId: subject.id,
                distance: 140,
                isOccluded: false,
                isDark: isBlackout,
                observerStress: subject.stress,
                observerCredibility: subject.credibility,
                entropy: matchEntropy
            )
            diffusedSignals.append(InformationDiffusionEngine.seed(from: seededObs, fact: newFact, observerId: subject.id))
            if diffusedSignals.count > 40 {
                diffusedSignals.removeFirst(diffusedSignals.count - 40)
            }
        }
        nextFactID += 1
        if worldFacts.count > 120 {
            worldFacts.removeFirst(worldFacts.count - 120)
        }
    }

    private func crackCredibility(for playerId: String) {
        guard var p = players[playerId] else { return }
        p.credibility = max(0, p.credibility - 1)
        players[playerId] = p
    }

    private func restoreCredibility(for playerId: String) {
        guard var p = players[playerId] else { return }
        p.credibility = min(FactEngine.maxCredibility, p.credibility + 1)
        players[playerId] = p
    }

    private func handleLinkEvidencePair(playerId: String, presentedIdA: String, presentedIdB: String) -> CommandOutcome {
        guard phase == .roundtable, var rt = roundtable, let actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false, message: "只能在圆桌拼证物")
        }
        guard presentedIdA != presentedIdB,
              let evA = rt.presented.first(where: { $0.id == presentedIdA }),
              let evB = rt.presented.first(where: { $0.id == presentedIdB }) else {
            return CommandOutcome(accepted: false, message: "找不到可关联的两件证物")
        }
        let pairKey = [presentedIdA, presentedIdB].sorted().joined(separator: "|")
        guard !rt.linkedPairIds.contains(pairKey) else {
            return CommandOutcome(accepted: false, message: "这两件证物已经连线过了")
        }
        guard let conflict = FactEngine.evaluatePresentedPair(
            evA: evA,
            evB: evB,
            items: items,
            players: players,
            clockOffsetSec: clockOffsetSec
        ) else {
            return CommandOutcome(accepted: false, message: "这两件证物暂时拼不出明显关联")
        }

        rt.linkedPairIds.insert(pairKey)
        rt.evidenceLinks.append(RoundtableEvidenceLink(
            id: conflict.id,
            presentedIdA: presentedIdA,
            presentedIdB: presentedIdB,
            kind: conflict.kind,
            title: conflict.title,
            detail: conflict.detail,
            isContradiction: conflict.isContradiction,
            creatorId: playerId
        ))
        if !rt.detectedConflicts.contains(where: { $0.id == conflict.id }) {
            rt.detectedConflicts.insert(conflict, at: 0)
        }
        let weight = FactEngine.credibilityWeight(for: actor.credibility)
        let boost = max(10, Int((Double(conflict.suspicionBoost) * weight).rounded()))
        for pid in conflict.implicatedPlayerIds {
            rt.suspicionScores[pid, default: 0] = min(100, rt.suspicionScores[pid, default: 0] + boost)
        }
        let wasZeroCred = (actor.credibility == 0)
        restoreCredibility(for: playerId)
        if var updatedActor = players[playerId] {
            updatedActor.focus = ScarcityEngine.refundForDeduction(current: updatedActor.focus, amount: 26.0)
            updatedActor.stats.linksCreatedCount += 1
            if wasZeroCred {
                updatedActor.stats.redemptionsCount += 1
                updatedActor.score += 35
                updatedActor.stains.remove(.clownNose)
                rt.redemptionBanner = "✨ 绝地洗白！\(updatedActor.displayName) 在信用破产时用铁证逆转口碑！（+35分）"
                rt.redemptionSeq += 1
            }
            players[playerId] = updatedActor
        }
        rt.lastLinkBanner = "\(conflict.title) \(conflict.detail)"
        rt.lastLinkSeq += 1
        roundtable = rt
        applyEntropy(.evidenceLinked)
        if conflict.isContradiction {
            applyEntropy(.conflictDetected)
        }
        announce(wasZeroCred ? (rt.redemptionBanner ?? conflict.title) : "\(conflict.title) \(actor.displayName) 拼出关键链条：\(conflict.detail)")
        recordHighlight(kind: "present", actor: actor.displayName, target: conflict.implicatedPlayerIds.first.flatMap { players[$0]?.displayName }, item: conflict.title, x: scenario.map.roundtableAnchor.x, y: scenario.map.roundtableAnchor.y)
        return CommandOutcome(accepted: true, message: conflict.title)
    }

    private func handleForceInspectEvidence(playerId: String, presentedId: String) -> CommandOutcome {
        guard phase == .roundtable, let rt = roundtable, let actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false, message: "只能在圆桌行使强验权")
        }
        guard actor.credibility >= FactEngine.maxCredibility else {
            return CommandOutcome(accepted: false, message: "需要满星（3★）金字招牌才能强制验真")
        }
        guard !rt.forceInspectUsed else {
            return CommandOutcome(accepted: false, message: "本轮金字招牌强验权已使用")
        }
        guard let ev = rt.presented.first(where: { $0.id == presentedId }) else {
            return CommandOutcome(accepted: false, message: "找不到目标证物")
        }
        guard spendFocus(for: playerId, kind: .forceInspect) else {
            return CommandOutcome(accepted: false, message: "⚡ 专注度不足，暂时无法强制验真")
        }
        let outcome: CommandOutcome
        if ev.canTestBlood && ev.inspectionState == "none" {
            outcome = handleInspectEvidence(playerId: playerId, presentedId: presentedId)
        } else if ev.canRipSticker && ev.inspectionState == "none" {
            outcome = handleTearPolaroidSticker(playerId: playerId, presentedId: presentedId)
        } else {
            return CommandOutcome(accepted: false, message: "这件证物已经验明真伪或无需检验")
        }
        if outcome.accepted, var updatedRT = roundtable {
            updatedRT.forceInspectUsed = true
            roundtable = updatedRT
            announce("👑 金字招牌！\(actor.displayName) 凭满星信用强制当庭验真【\(ev.itemName)】！")
        }
        return outcome
    }

    private func handleTossDistraction(playerId: String, worldX: Double, worldY: Double) -> CommandOutcome {
        guard phase == .freeRoam, var p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false, message: "当前无法掷石引开")
        }
        let distCD = 12.0 * EntropyEngine.modifiers(for: matchEntropy).cooldownMultiplier
        guard matchTime - p.lastDistractionTime >= distCD else {
            return CommandOutcome(accepted: false, message: "掷石引开冷却中")
        }
        guard spendFocus(for: playerId, kind: .distraction) else {
            return CommandOutcome(accepted: false, message: "⚡ 专注度不足，暂时无法掷石引开")
        }
        if let updated = players[playerId] { p = updated }
        let dx = worldX - p.x
        let dy = worldY - p.y
        let dist = hypot(dx, dy)
        let maxThrow = 220.0
        let tx: Double
        let ty: Double
        if dist < 12.0 {
            tx = clamp(p.x + cos(p.facingAngle) * 140.0, min: 40, max: scenario.map.worldWidth - 40)
            ty = clamp(p.y + sin(p.facingAngle) * 140.0, min: 40, max: scenario.map.worldHeight - 40)
        } else if dist > maxThrow {
            let ratio = maxThrow / dist
            tx = clamp(p.x + dx * ratio, min: 40, max: scenario.map.worldWidth - 40)
            ty = clamp(p.y + dy * ratio, min: 40, max: scenario.map.worldHeight - 40)
        } else {
            tx = clamp(worldX, min: 40, max: scenario.map.worldWidth - 40)
            ty = clamp(worldY, min: 40, max: scenario.map.worldHeight - 40)
        }
        p.lastDistractionTime = matchTime
        p.stats.distractionsTossed += 1
        p.stats.actionsCount += 1
        players[playerId] = p
        let throwRisk = riskProfile(for: p, baseNoiseRadius: 220)
        emitSoundRipple(x: tx, y: ty, label: "哐当!", radius: throwRisk.effectiveNoiseRadius, colorHex: "#80DEEA", duration: 2.0)
        applyEntropy(.distraction)
        recordFact(subject: p, verb: .dropped, itemId: "distraction_pebble", itemName: "小杂物", roomId: findRoom(at: Point2D(x: tx, y: ty))?.id ?? p.roomId, isPublic: false)
        return CommandOutcome(accepted: true, message: "🪨 已朝远处掷出小杂物，制造了一声「哐当！」")
    }

    private func buildGhostFactOffer() -> GhostFactOffer? {
        let interestingVerbs: Set<FactVerb> = [.tamperedTime, .triggeredPower, .bloodTested, .stickerRipped, .killed, .accused, .snappedPhoto, .dropped]
        guard let fact = worldFacts.reversed().first(where: { interestingVerbs.contains($0.verb) }) ?? worldFacts.last else {
            return nil
        }
        let verbLabel: String
        switch fact.verb {
        case .tamperedTime: verbLabel = "动过时间机关"
        case .triggeredPower: verbLabel = "拉过电闸"
        case .bloodTested: verbLabel = "验出假血"
        case .stickerRipped: verbLabel = "撕开伪造贴纸"
        case .killed: verbLabel = "下了黑手"
        case .accused: verbLabel = "亮出证物指控他人"
        case .snappedPhoto: verbLabel = "留下可疑抓拍"
        case .dropped: verbLabel = "弄出异常动静"
        default: verbLabel = "留下可疑痕迹"
        }
        let fakes = scenario.map.rooms.map(\.name).filter { $0 != fact.roomName }.prefix(4)
        return GhostFactOffer(
            factId: fact.id,
            subjectName: fact.subjectName,
            verbLabel: verbLabel,
            trueRoomName: fact.roomName,
            fakeRoomOptions: Array(fakes)
        )
    }

    private func handleGhostSendFactPlane(
        playerId: String,
        factId: String,
        useTruth: Bool,
        chosenRoomName: String,
        angle: Double,
        power: Double
    ) -> CommandOutcome {
        guard phase == .freeRoam, var p = players[playerId], (p.status == .dead || p.status == .jailed) else {
            return CommandOutcome(accepted: false)
        }
        guard matchTime - p.lastGhostPlaneTime >= 10.0 else {
            return CommandOutcome(accepted: false, message: "折纸飞机冷却中")
        }
        guard let offer = buildGhostFactOffer() else {
            return handleGhostThrowPaperPlane(playerId: playerId, angle: angle, power: power, templateIndex: 0)
        }
        let pickedRoom = useTruth ? offer.trueRoomName : (chosenRoomName.isEmpty ? (offer.fakeRoomOptions.first ?? offer.trueRoomName) : chosenRoomName)
        let isTampered = (!useTruth && pickedRoom != offer.trueRoomName)
        let message = "线报：刚才有人在「\(pickedRoom)」\(offer.verbLabel)！"
        let clampedPower = clamp(power, min: 0.25, max: 1.0)
        let speed = 230.0 + clampedPower * 250.0
        let plane = PaperPlaneEntity(
            id: UUID().uuidString,
            senderId: playerId,
            senderName: isTampered ? "谜语鬼影" : "知情鬼影",
            x: p.x,
            y: p.y,
            vx: cos(angle) * speed,
            vy: sin(angle) * speed,
            message: message,
            isTampered: isTampered,
            roomHint: pickedRoom,
            createdAt: matchTime,
            expiresAt: matchTime + 4.8
        )
        paperPlanes.append(plane)
        p.lastGhostPlaneTime = matchTime
        p.stats.ghostPrankPoints += isTampered ? 20 : 12
        players[playerId] = p
        emitSoundRipple(x: p.x, y: p.y, label: "嗖!", radius: 120, colorHex: "#CE93D8", duration: 1.1)
        return CommandOutcome(accepted: true, message: isTampered ? "😈 已把改过房间的半真半假纸飞机射出！" : "👻 已射出真实线报纸飞机！")
    }

    private func handleShareGhostRumor(playerId: String, rumorId: String) -> CommandOutcome {
        guard phase == .roundtable, var rt = roundtable, let actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false, message: "只能在圆桌摊开幽灵字条")
        }
        guard let rumor = ghostRumors.first(where: { $0.id == rumorId && $0.recipientId == playerId }) else {
            return CommandOutcome(accepted: false, message: "找不到这张字条")
        }
        guard !rt.sharedRumors.contains(where: { $0.id == rumorId }) else {
            return CommandOutcome(accepted: false, message: "这张字条已经摊在桌上了")
        }
        rt.sharedRumors.append(rumor)
        roundtable = rt
        announce("✈️ \(actor.displayName) 把收到的幽灵字条拍上圆桌：「\(rumor.text)」")
        return CommandOutcome(accepted: true, message: "已摊开幽灵字条")
    }

    private func buildTruthChain() -> [TruthChainStep] {
        var steps: [TruthChainStep] = []
        let fmt: (Double) -> String = { sec in
            let s = max(0, Int(sec.rounded()))
            return String(format: "%d:%02d", s / 60, s % 60)
        }
        let noteworthy = worldFacts.filter {
            $0.verb == .tamperedTime || $0.verb == .triggeredPower || $0.verb == .bloodTested ||
            $0.verb == .stickerRipped || $0.verb == .killed || $0.verb == .accused || $0.verb == .snappedPhoto
        }
        for f in noteworthy.prefix(8) {
            let emoji: String
            let text: String
            switch f.verb {
            case .tamperedTime:
                emoji = "⏱"
                text = "\(f.subjectName) 在「\(f.roomName)」篡改了时间"
            case .triggeredPower:
                emoji = "⚡️"
                text = "\(f.subjectName) 在「\(f.roomName)」拉动了电闸"
            case .bloodTested:
                emoji = "🧪"
                text = "圆桌验出「\(f.itemName ?? "证物")」竟是假血！"
            case .stickerRipped:
                emoji = "✂️"
                text = "圆桌撕破了「\(f.itemName ?? "拍立得")」伪造贴纸！"
            case .killed:
                emoji = "🔪"
                text = "\(f.subjectName) 在「\(f.roomName)」下手灭口"
            case .snappedPhoto:
                emoji = "📸"
                text = "拍到 \(f.subjectName) 在「\(f.roomName)」留下异常抓拍"
            case .accused:
                emoji = "💥"
                text = "圆桌有人亮出「\(f.itemName ?? "证物")」指控 \(f.subjectName)"
            default:
                emoji = "📌"
                text = "\(f.subjectName) 在「\(f.roomName)」留下关键痕迹"
            }
            steps.append(TruthChainStep(
                id: f.id,
                t: f.realClockSec,
                timeText: fmt(f.realClockSec),
                emoji: emoji,
                summary: text,
                isContradiction: f.isForged || f.verb == .bloodTested || f.verb == .stickerRipped
            ))
        }
        return steps
    }

    // MARK: - Universal Abstract Mechanics Helpers (Transfer, Risk-Reward, Entropy, Contracts)

    private func applyEntropy(_ event: EntropyEvent) {
        matchEntropy = EntropyEngine.applyEvent(event, to: matchEntropy)
        peakEntropy = max(peakEntropy, matchEntropy)
    }

    private func riskProfile(for player: PlayerState, baseDuration: Double = 1.0, baseNoiseRadius: Double = 120.0) -> ActionRiskOutcome {
        let base = RiskRewardEngine.evaluate(baseDuration: baseDuration, baseNoiseRadius: baseNoiseRadius, urgency: player.urgency, entropy: matchEntropy)
        guard player.stress >= 65 else { return base }
        return ActionRiskOutcome(
            effectiveDuration: base.effectiveDuration,
            speedMultiplier: base.speedMultiplier,
            effectiveNoiseRadius: base.effectiveNoiseRadius * 1.25,
            traceTransferMultiplier: base.traceTransferMultiplier * 1.18,
            stressDelta: base.stressDelta,
            entropyDelta: base.entropyDelta
        )
    }

    private func lineageColor(for entityKey: String) -> String? {
        guard let top = entityLineages[entityKey]?.first else { return nil }
        switch top.kind {
        case "blood": return "#EF5350"
        case "fakeBlood": return "#F48FB1"
        case "soot": return "#90A4AE"
        case "oil": return "#FFB74D"
        case "powder": return "#80DEEA"
        default: return "#CE93D8"
        }
    }

    private func spendFocus(for playerId: String, kind: FocusCostKind) -> Bool {
        guard var p = players[playerId] else { return false }
        guard let remaining = ScarcityEngine.spend(current: p.focus, kind: kind, entropy: matchEntropy) else {
            return false
        }
        p.focus = remaining
        players[playerId] = p
        return true
    }

    private func evaluateDominoReactions(for playerId: String, extraEnvTags: Set<String>, targetTags: Set<String>) {
        guard phase == .freeRoam, var actor = players[playerId], actor.status == .alive else { return }
        if let last = lastDominoTime[playerId], matchTime - last < 2.2 { return }
        let actorKey = ContactTransferEngine.entityKey(category: "player", id: playerId)
        let actorTags = Set((entityTraces[actorKey] ?? []).map(\.kind))
        var envTags = extraEnvTags
        if isBlackout { envTags.insert("dark") }
        let roomPeers = players.values.filter { $0.id != playerId && $0.status == .alive && $0.roomId == actor.roomId }.count
        if roomPeers >= 2 { envTags.insert("crowded") }

        let triggers = DominoReactionEngine.evaluate(
            actorTags: actorTags,
            environmentTags: envTags,
            targetTags: targetTags,
            urgency: actor.urgency,
            stress: actor.stress,
            entropy: matchEntropy
        )
        guard !triggers.isEmpty else { return }
        lastDominoTime[playerId] = matchTime
        for tr in triggers {
            dominoTriggerCount += 1
            emitSoundRipple(x: actor.x, y: actor.y, label: tr.soundLabel, radius: tr.soundRadius, colorHex: tr.colorHex, duration: 1.6)
            matchEntropy = EntropyEngine.clampEntropy(matchEntropy + tr.entropyDelta)
            peakEntropy = max(peakEntropy, matchEntropy)
            actor.stress = max(0.0, min(100.0, actor.stress + tr.stressDelta))
            players[playerId] = actor
            if let tk = tr.traceKind {
                applyTrace(kind: tk, intensity: tr.traceIntensity, sourceActorId: playerId, cat: "player", id: playerId)
            }
            if tr.damagesDoor,
               let nearDoor = scenario.map.doors.min(by: { hypot($0.x - actor.x, $0.y - actor.y) < hypot($1.x - actor.x, $1.y - actor.y) }),
               var dState = doors[nearDoor.id], dState.isLocked {
                dState.isLocked = false
                dState.lockExpiresAt = nil
                doors[nearDoor.id] = dState
            }
        }
    }

    private func applyTrace(kind: String, intensity: Double, sourceActorId: String?, cat: String, id: String) {
        let key = ContactTransferEngine.entityKey(category: cat, id: id)
        entityTraces[key] = ContactTransferEngine.apply(kind: kind, intensity: intensity, sourceActorId: sourceActorId, now: matchTime, to: entityTraces[key] ?? [])
        let lid = "lin_\(sourceActorId ?? "env")_\(kind)_\(Int((matchTime / 20.0).rounded()))"
        let sample = ForensicLineageEngine.makeSample(lineageId: lid, kind: kind, originActorId: sourceActorId, purity: 1.0, now: matchTime)
        entityLineages[key] = ForensicLineageEngine.layerSample(sample, onto: entityLineages[key] ?? [])
    }

    private func transferContact(catA: String, idA: String, catB: String, idB: String, rate: Double = 0.42) {
        let keyA = ContactTransferEngine.entityKey(category: catA, id: idA)
        let keyB = ContactTransferEngine.entityKey(category: catB, id: idB)
        let res = ContactTransferEngine.transfer(tracesA: entityTraces[keyA] ?? [], tracesB: entityTraces[keyB] ?? [], transferRate: rate, now: matchTime)
        if !res.transferredKinds.isEmpty {
            traceTransferEvents += 1
            // Mirror top lineage fingerprint across contacted entities for same-source forensic matching
            if let topA = entityLineages[keyA]?.first {
                entityLineages[keyB] = ForensicLineageEngine.layerSample(topA, onto: entityLineages[keyB] ?? [])
            }
            if let topB = entityLineages[keyB]?.first {
                entityLineages[keyA] = ForensicLineageEngine.layerSample(topB, onto: entityLineages[keyA] ?? [])
            }
        }
        if res.updatedA.isEmpty { entityTraces.removeValue(forKey: keyA) } else { entityTraces[keyA] = res.updatedA }
        if res.updatedB.isEmpty { entityTraces.removeValue(forKey: keyB) } else { entityTraces[keyB] = res.updatedB }
    }

    private func handleCompareLineage(playerId: String, catA: String, idA: String, catB: String, idB: String) -> CommandOutcome {
        guard let actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false, message: "当前无法比对")
        }
        guard !(catA == catB && idA == idB) else {
            return CommandOutcome(accepted: false, message: "请选择两个不同对象进行同源比对")
        }
        guard canReachEntity(actor: actor, category: catA, entityId: idA, allowInRoundtable: true),
              canReachEntity(actor: actor, category: catB, entityId: idB, allowInRoundtable: true) else {
            return CommandOutcome(accepted: false, message: "距离过远无法比对")
        }
        guard spendFocus(for: playerId, kind: .lineageCompare) else {
            return CommandOutcome(accepted: false, message: "⚡ 专注度不足")
        }
        let sA = entityLineages[ContactTransferEngine.entityKey(category: catA, id: idA)] ?? []
        let sB = entityLineages[ContactTransferEngine.entityKey(category: catB, id: idB)] ?? []
        guard let match = ForensicLineageEngine.compare(samplesA: sA, samplesB: sB), match.isSameSource else {
            return CommandOutcome(accepted: true, message: "🔬 未发现同源残留")
        }
        if var mutP = players[playerId] {
            mutP.focus = ScarcityEngine.refundForDeduction(current: mutP.focus, amount: 18.0)
            players[playerId] = mutP
        }
        let pct = Int((match.similarity * 100).rounded())
        let tag = match.hasHiddenLayer ? "（疑似被假血覆盖）" : (match.isContaminated ? "（样本轻微污染）" : "")
        pushFeed("🧬 同源匹配 \(pct)%\(tag)！")
        return CommandOutcome(accepted: true, message: "🧬 同源匹配 \(pct)%\(tag)")
    }

    private func handleRelaySignal(playerId: String, signalId: String, intent: DiffusionIntent, overrideRoomId: String?) -> CommandOutcome {
        guard let actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard let sig = diffusedSignals.first(where: { $0.id == signalId }) else {
            return CommandOutcome(accepted: false, message: "未找到可传播的信号")
        }
        guard spendFocus(for: playerId, kind: .relaySignal) else {
            return CommandOutcome(accepted: false, message: "⚡ 专注度不足")
        }
        let relayed = InformationDiffusionEngine.relay(sig, via: playerId, intent: intent, entropy: matchEntropy, overrideRoomId: overrideRoomId)
        diffusedSignals.append(relayed)
        if diffusedSignals.contains(where: { $0.id != relayed.id && InformationDiffusionEngine.isForkContradiction($0, relayed) }) {
            applyEntropy(.conflictDetected)
        }
        if intent == .spin {
            applyEntropy(.forgery)
        }
        return CommandOutcome(accepted: true, message: "📡 信号已扩散（第 \(relayed.hopCount) 跳）")
    }

    // MARK: - Dynamic LOS, Spatiotemporal Solver & Action Channeling

    private func activeWalls() -> [Segment2D] {
        VisibilitySystem.dynamicWallSegments(staticWalls: walls, doors: scenario.map.doors, doorStates: doors)
    }

    private func lockedDoorIds() -> Set<String> {
        Set(doors.values.filter(\.isLocked).map(\.id))
    }

    private func mergedConflicts() -> [FactConflict] {
        var conflicts = FactEngine.analyzePublicConflicts(facts: worldFacts, doors: scenario.map.doors, clockOffsetSec: clockOffsetSec)
        let spatial = SpatiotemporalEngine.impossibleTransitConflicts(
            facts: worldFacts,
            map: scenario.map,
            lockedDoorIds: lockedDoorIds(),
            moveSpeed: moveSpeed
        )
        for c in spatial where !conflicts.contains(where: { $0.id == c.id }) {
            conflicts.insert(c, at: 0)
        }
        return conflicts
    }

    private func impossibleTransitPlayerIds() -> [String] {
        guard phase == .roundtable || phase == .replaySummary else { return [] }
        let checks = SpatiotemporalEngine.evaluateTransits(
            facts: worldFacts,
            map: scenario.map,
            lockedDoorIds: lockedDoorIds(),
            moveSpeed: moveSpeed
        )
        return Array(Set(checks.filter(\.isImpossible).map(\.playerId))).sorted()
    }

    private func validateActionChannelStart(
        actor: PlayerState,
        kind: ChannelKind,
        targetCategory: String,
        targetId: String
    ) -> String? {
        switch kind {
        case .scrubTrace:
            guard canReachEntity(actor: actor, category: targetCategory, entityId: targetId, allowInRoundtable: false) else {
                return "离目标太远，无法擦净表面残留"
            }
            let key = ContactTransferEngine.entityKey(category: targetCategory, id: targetId)
            guard let existing = entityTraces[key], !existing.isEmpty else {
                return "表面已经很干净了"
            }
            guard ScarcityEngine.spend(current: actor.focus, kind: .scrubTrace, entropy: matchEntropy) != nil else {
                return "⚡ 专注度不足，暂时无法擦净残留"
            }
        case .compareLineage:
            let partsA = targetCategory.split(separator: ":", maxSplits: 1).map(String.init)
            let partsB = targetId.split(separator: ":", maxSplits: 1).map(String.init)
            guard partsA.count == 2, partsB.count == 2 else {
                return "比对目标无效"
            }
            guard !(partsA[0] == partsB[0] && partsA[1] == partsB[1]) else {
                return "请选择两个不同对象进行同源比对"
            }
            guard canReachEntity(actor: actor, category: partsA[0], entityId: partsA[1], allowInRoundtable: false),
                  canReachEntity(actor: actor, category: partsB[0], entityId: partsB[1], allowInRoundtable: false) else {
                return "距离过远无法比对"
            }
            guard ScarcityEngine.spend(current: actor.focus, kind: .lineageCompare, entropy: matchEntropy) != nil else {
                return "⚡ 专注度不足"
            }
        case .smearFakeBlood:
            guard let item = items[targetId], item.location == .player(playerId: actor.id) else {
                return "这件物品不在你口袋里"
            }
            guard !item.tags.contains("murderWeapon") else {
                return "真凶器已经沾满真血了"
            }
            guard ScarcityEngine.spend(current: actor.focus, kind: .plantOrForge, entropy: matchEntropy) != nil else {
                return "⚡ 专注度不足，暂时无法伪造假血"
            }
        case .plantItem:
            guard let target = players[targetId], target.status == .alive, target.id != actor.id else {
                return "目标无效"
            }
            guard let item = items[targetCategory], item.location == .player(playerId: actor.id) else {
                return "你身上没有这件物品"
            }
            guard hypot(actor.x - target.x, actor.y - target.y) <= interactRange else {
                return "离对方太远，够不着口袋"
            }
            guard ScarcityEngine.spend(current: actor.focus, kind: .plantOrForge, entropy: matchEntropy) != nil else {
                return "⚡ 专注度不足，暂时无法偷塞"
            }
        case .tamperPolaroid:
            guard leverageCards.contains(where: { $0.id == targetId && $0.holderId == actor.id && !$0.isTorn }) else {
                return "拍立得照片无效或已撕毁"
            }
            guard ScarcityEngine.spend(current: actor.focus, kind: .plantOrForge, entropy: matchEntropy) != nil else {
                return "⚡ 专注度不足"
            }
        }
        return nil
    }

    private func handleStartActionChannel(playerId: String, kind: ChannelKind, targetCategory: String, targetId: String) -> CommandOutcome {
        guard phase == .freeRoam, let actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false, message: "当前无法执行蓄力操作")
        }
        if let active = activeActionChannels[playerId],
           active.kind == kind,
           active.targetCategory == targetCategory,
           active.targetId == targetId {
            return CommandOutcome(accepted: true)
        }
        if let reason = validateActionChannelStart(actor: actor, kind: kind, targetCategory: targetCategory, targetId: targetId) {
            return CommandOutcome(accepted: false, message: reason)
        }
        let state = ActionChannelEngine.start(
            kind: kind,
            targetCategory: targetCategory,
            targetId: targetId,
            x: actor.x,
            y: actor.y,
            urgency: actor.urgency,
            focus: actor.focus,
            entropy: matchEntropy,
            now: matchTime
        )
        activeActionChannels[playerId] = state
        return CommandOutcome(accepted: true)
    }

    private func handleSetFacing(playerId: String, angle: Double) -> CommandOutcome {
        guard phase == .freeRoam, var actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard angle.isFinite else { return CommandOutcome(accepted: false) }
        actor.facingAngle = angle
        players[playerId] = actor
        return CommandOutcome(accepted: true)
    }

    private func handleCancelActionChannel(playerId: String) -> CommandOutcome {
        guard let existing = activeActionChannels.removeValue(forKey: playerId), let actor = players[playerId] else {
            return CommandOutcome(accepted: false)
        }
        let outcome = ActionChannelEngine.evaluateInterrupt(for: existing, urgency: actor.urgency)
        applyChannelInterrupt(playerId: playerId, channel: existing, outcome: outcome)
        return CommandOutcome(accepted: true)
    }

    private func applyChannelInterrupt(playerId: String, channel: ActionChannelState, outcome: ChannelInterruptOutcome) {
        guard var actor = players[playerId] else { return }
        actor.stress = min(100.0, actor.stress + outcome.stressDelta)
        players[playerId] = actor
        if outcome.emitsNoise {
            emitSoundRipple(x: actor.x, y: actor.y, label: outcome.soundLabel, radius: outcome.noiseRadius, colorHex: "#FFAB91", duration: 1.3)
        }
        if outcome.leavesResidue {
            let residueKind: String = (channel.kind == .smearFakeBlood) ? "fakeBlood" : "smudge"
            applyTrace(kind: residueKind, intensity: 0.42, sourceActorId: playerId, cat: "player", id: playerId)
        }
    }

    private func advanceActionChannels(dt: Double) {
        guard !activeActionChannels.isEmpty else { return }
        var toRemove: [String] = []
        var completed: [(String, ActionChannelState)] = []
        var interrupted: [(String, ActionChannelState, ChannelInterruptOutcome)] = []
        for (pid, ch) in activeActionChannels {
            guard let actor = players[pid], actor.status == .alive else {
                toRemove.append(pid)
                continue
            }
            let movedFar = hypot(actor.x - ch.targetX, actor.y - ch.targetY) > 22.0
            let stepped = ActionChannelEngine.step(ch, dt: dt, actorMovedFar: movedFar, urgency: actor.urgency)
            if let outcome = stepped.interrupt {
                interrupted.append((pid, ch, outcome))
                toRemove.append(pid)
            } else if stepped.completed {
                completed.append((pid, stepped.state))
                toRemove.append(pid)
            } else {
                activeActionChannels[pid] = stepped.state
            }
        }
        for pid in toRemove { activeActionChannels.removeValue(forKey: pid) }
        for (pid, ch, outcome) in interrupted {
            applyChannelInterrupt(playerId: pid, channel: ch, outcome: outcome)
        }
        for (pid, ch) in completed {
            switch ch.kind {
            case .scrubTrace:
                _ = handleScrubEntityTraces(playerId: pid, category: ch.targetCategory, entityId: ch.targetId)
            case .compareLineage:
                let partsA = ch.targetCategory.split(separator: ":", maxSplits: 1).map(String.init)
                let partsB = ch.targetId.split(separator: ":", maxSplits: 1).map(String.init)
                if partsA.count == 2, partsB.count == 2 {
                    _ = handleCompareLineage(playerId: pid, catA: partsA[0], idA: partsA[1], catB: partsB[0], idB: partsB[1])
                }
            case .smearFakeBlood:
                let over = (ch.targetCategory == "over")
                _ = handleSmearFakeBlood(playerId: pid, itemId: ch.targetId, overApplied: over)
            case .plantItem:
                _ = handlePlantOnPlayer(playerId: pid, itemId: ch.targetCategory, targetId: ch.targetId)
            case .tamperPolaroid:
                _ = handleTamperPolaroid(playerId: pid, cardId: ch.targetId, fakeRoomName: ch.targetCategory.isEmpty ? nil : ch.targetCategory, fakeActLabel: nil, offsetX: 0, offsetY: 0, rotation: 0)
            }
        }
    }

    private func entityWorldPosition(category: String, entityId: String) -> Point2D? {
        switch category {
        case "player":
            guard let p = players[entityId] else { return nil }
            return Point2D(x: p.x, y: p.y)
        case "door":
            guard let d = scenario.map.doors.first(where: { $0.id == entityId }) else { return nil }
            return Point2D(x: d.x, y: d.y)
        case "item":
            guard let item = items[entityId] else { return nil }
            switch item.location {
            case .floor(_, let x, let y):
                return Point2D(x: x, y: y)
            case .player(let pid):
                guard let holder = players[pid] else { return nil }
                return Point2D(x: holder.x, y: holder.y)
            case .container(let cid):
                guard let c = scenario.map.containers.first(where: { $0.id == cid }) else { return nil }
                return Point2D(x: c.x, y: c.y)
            case .destroyed:
                return nil
            }
        case "container":
            guard let c = scenario.map.containers.first(where: { $0.id == entityId }) else { return nil }
            return Point2D(x: c.x, y: c.y)
        case "fixture":
            guard let f = scenario.map.fixtures.first(where: { $0.id == entityId }) else { return nil }
            return Point2D(x: f.x, y: f.y)
        default:
            return nil
        }
    }

    private func canReachEntity(actor: PlayerState, category: String, entityId: String, allowInRoundtable: Bool) -> Bool {
        if category == "player" && entityId == actor.id { return true }
        if category == "item", items[entityId]?.location == .player(playerId: actor.id) { return true }
        if phase == .roundtable {
            return allowInRoundtable && (category == "player" || (category == "item" && items[entityId]?.isEvidenceRevealed == true))
        }
        guard phase == .freeRoam, let pos = entityWorldPosition(category: category, entityId: entityId) else {
            return false
        }
        return hypot(actor.x - pos.x, actor.y - pos.y) <= interactRange + 24.0
    }

    private func handleInspectEntityTraces(playerId: String, category: String, entityId: String) -> CommandOutcome {
        guard let actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false, message: "当前无法查验残留")
        }
        guard canReachEntity(actor: actor, category: category, entityId: entityId, allowInRoundtable: true) else {
            return CommandOutcome(accepted: false, message: "离目标太远，无法近距离查验残留")
        }
        guard spendFocus(for: playerId, kind: .inspectTrace) else {
            return CommandOutcome(accepted: false, message: "⚡ 专注度不足，暂时无法查验残留")
        }
        let key = ContactTransferEngine.entityKey(category: category, id: entityId)
        let traces = entityTraces[key] ?? []
        evaluateDominoReactions(for: playerId, extraEnvTags: ["contact"], targetTags: Set(traces.map(\.kind)))
        let targetName: String
        switch category {
        case "player":
            targetName = players[entityId]?.displayName ?? "目标"
        case "door":
            targetName = scenario.map.doors.first(where: { $0.id == entityId })?.name ?? "门把手"
        case "item":
            targetName = items[entityId]?.name ?? "物证"
        case "container":
            targetName = scenario.map.containers.first(where: { $0.id == entityId })?.name ?? "容器"
        case "fixture":
            targetName = scenario.map.fixtures.first(where: { $0.id == entityId })?.name ?? "设施"
        default:
            targetName = entityId
        }
        if traces.isEmpty {
            return CommandOutcome(accepted: true, message: "🔎 查验「\(targetName)」：表面干净，未发现异常残留。")
        }
        let summary = traces.map { "\($0.displayName)(\(Int(($0.intensity * 100).rounded()))%)" }.joined(separator: "、")
        pushFeed("🔎 \(actor.displayName) 在「\(targetName)」发现残留：\(summary)")
        return CommandOutcome(accepted: true, message: "🔎 在「\(targetName)」检出残留：\(summary)")
    }

    private func handleScrubEntityTraces(playerId: String, category: String, entityId: String) -> CommandOutcome {
        guard let actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false, message: "当前无法擦除残留")
        }
        guard canReachEntity(actor: actor, category: category, entityId: entityId, allowInRoundtable: false) else {
            return CommandOutcome(accepted: false, message: "离目标太远，无法擦净表面残留")
        }
        let key = ContactTransferEngine.entityKey(category: category, id: entityId)
        guard let existing = entityTraces[key], !existing.isEmpty else {
            return CommandOutcome(accepted: true, message: "表面已经很干净了。")
        }
        guard spendFocus(for: playerId, kind: .scrubTrace) else {
            return CommandOutcome(accepted: false, message: "⚡ 专注度不足，暂时无法擦净残留")
        }
        let scrubRisk = riskProfile(for: actor, baseNoiseRadius: 105)
        if !(category == "player" && entityId == playerId), let top = existing.first {
            applyTrace(kind: top.kind, intensity: min(0.35, top.intensity * 0.30 * scrubRisk.traceTransferMultiplier), sourceActorId: top.sourceActorId, cat: "player", id: playerId)
        }
        evaluateDominoReactions(for: playerId, extraEnvTags: ["contact"], targetTags: Set(existing.map(\.kind)))
        entityTraces.removeValue(forKey: key)
        entityLineages.removeValue(forKey: key)
        if phase == .freeRoam {
            emitSoundRipple(x: actor.x, y: actor.y, label: "刷刷", radius: scrubRisk.effectiveNoiseRadius, colorHex: "#B0BEC5", duration: 1.2)
            recordFact(subject: actor, verb: .wipedTrace, roomId: actor.roomId, isPublic: false)
        }
        bumpAction(playerId)
        return CommandOutcome(accepted: true, message: "🧼 已擦净表面残留痕迹。")
    }

    private func handleSetActionUrgency(playerId: String, urgency: ActionUrgency) -> CommandOutcome {
        guard var p = players[playerId], p.status == .alive else { return CommandOutcome(accepted: false) }
        p.urgency = urgency
        if urgency == .rushed {
            applyEntropy(.rushedAction)
        }
        players[playerId] = p
        return CommandOutcome(accepted: true, message: "\(urgency.icon) 已切换姿态：\(urgency.displayName)")
    }

    private func handleProposeContract(playerId: String, counterpartyId: String, stakeItemId: String?, conditionKind: String, targetPlayerId: String) -> CommandOutcome {
        guard playerId != counterpartyId,
              let proposer = players[playerId],
              let counterparty = players[counterpartyId],
              let target = players[targetPlayerId],
              proposer.status == .alive,
              counterparty.status == .alive else {
            return CommandOutcome(accepted: false, message: "契约对象无效")
        }
        let chip: ContractChip
        if let sid = stakeItemId, !sid.isEmpty {
            guard let item = items[sid], item.location == .player(playerId: playerId) else {
                return CommandOutcome(accepted: false, message: "你身上没有这件可抵押物证")
            }
            let alreadyStaked = universalContracts.contains { c in
                (c.status == .proposed || c.status == .active) && {
                    if case .item(let stakedId, _) = c.collateral { return stakedId == sid }
                    return false
                }()
            }
            guard !alreadyStaked else {
                return CommandOutcome(accepted: false, message: "这件物证已在其他契约中抵押")
            }
            chip = .item(itemId: sid, label: item.name)
        } else {
            guard proposer.credibility > 0 else {
                return CommandOutcome(accepted: false, message: "📣 你已信用破产（0★），无法再抵押信用星，请改押随身物证！")
            }
            chip = .credibilityStar
        }
        let condition: ContractCondition
        switch conditionKind {
        case "doNotAccuse": condition = .doNotAccuse(playerId: target.id, label: target.displayName)
        case "doNotObject": condition = .doNotObject(playerId: target.id, label: target.displayName)
        default: condition = .voteFor(targetPlayerId: target.id, label: target.displayName)
        }
        let duplicate = universalContracts.contains {
            ($0.status == .proposed || $0.status == .active)
                && $0.proposerId == proposer.id
                && $0.counterpartyId == counterparty.id
                && $0.condition == condition
        }
        guard !duplicate else {
            return CommandOutcome(accepted: false, message: "你与对方已存在相同的契约承诺")
        }
        let contract = UniversalContract(
            id: "ct_\(UUID().uuidString.prefix(8))",
            proposerId: proposer.id,
            proposerName: proposer.displayName,
            counterpartyId: counterparty.id,
            counterpartyName: counterparty.displayName,
            collateral: chip,
            condition: condition,
            status: .proposed,
            createdAt: matchTime
        )
        universalContracts.append(contract)
        pushFeed("📜 \(proposer.displayName) 向 \(counterparty.displayName) 发起抵押契约：\(chip == .credibilityStar ? "1★信用" : "物证") · \(condition.summary)")
        return CommandOutcome(accepted: true, message: "已发出抵押契约")
    }

    private func handleRespondContract(playerId: String, contractId: String, accept: Bool) -> CommandOutcome {
        guard let idx = universalContracts.firstIndex(where: { $0.id == contractId && $0.counterpartyId == playerId && $0.status == .proposed }) else {
            return CommandOutcome(accepted: false, message: "找不到待签署的契约")
        }
        universalContracts[idx].status = accept ? .active : .cancelled
        let c = universalContracts[idx]
        pushFeed(accept ? "🤝 \(c.counterpartyName) 签下了与 \(c.proposerName) 的抵押契约！" : "💨 \(c.counterpartyName) 拒绝了契约")
        return CommandOutcome(accepted: true)
    }

    private func settleContractBreaches(_ breachedIds: [String]) {
        for bid in breachedIds {
            guard let idx = universalContracts.firstIndex(where: { $0.id == bid && $0.status == .active }) else { continue }
            universalContracts[idx].status = .breached
            contractBreachCount += 1
            let c = universalContracts[idx]
            switch c.collateral {
            case .item(let itemId, let label):
                if var item = items[itemId], item.location == .player(playerId: c.proposerId) {
                    item.location = .player(playerId: c.counterpartyId)
                    items[itemId] = item
                }
                announce("⚖️ 契约违约！\(c.proposerName) 违背承诺，抵押物【\(label)】自动归 \(c.counterpartyName)！")
            case .credibilityStar:
                crackCredibility(for: c.proposerId)
                announce("⚖️ 契约违约！\(c.proposerName) 违背承诺，自动碎掉 1 颗信用星！")
            }
            applyEntropy(.contractBreach)
        }
    }

    private func buildCausalSummary() -> [String] {
        let peakPhase = EntropyEngine.phase(for: peakEntropy)
        let dirtyCount = entityTraces.values.filter { !$0.isEmpty }.count
        let blurredCount = worldFacts.filter { fact in
            let obs = ObservationEngine.filterFact(
                fact,
                observerId: "summary_probe",
                distance: 280,
                isOccluded: false,
                isDark: false,
                observerStress: peakEntropy * 0.4,
                observerCredibility: 2,
                entropy: peakEntropy
            )
            return obs.isBlurred
        }.count
        return [
            "🌡 局势峰值熵值：\(Int(peakEntropy.rounded()))（\(peakPhase.icon) \(peakPhase.displayName)）",
            "🧬 实体接触转移：累计 \(traceTransferEvents) 次 · 连锁反应 \(dominoTriggerCount) 次 · 残留 \(dirtyCount) 处",
            "🌫 认知失真度：全夜 \(worldFacts.count) 条客观事实中，约 \(blurredCount) 条产生模糊偏差 · 传播信号 \(diffusedSignals.count) 条",
            "📜 契约博弈：履约 \(contractFulfilledCount) 份 · 违约 \(contractBreachCount) 份（活跃待结 \(universalContracts.filter { $0.status == .active }.count) 份）"
        ]
    }

    // MARK: - Diegetic Direct-Manipulation Handlers

    private func emitSoundRipple(
        x: Double,
        y: Double,
        label: String,
        radius: Double = 140,
        colorHex: String = "#FFD54F",
        duration: Double = 1.6
    ) {
        soundRipples.append(SoundRipple(
            id: nextRippleID,
            x: x,
            y: y,
            radius: radius,
            label: label,
            colorHex: colorHex,
            createdAt: matchTime,
            expiresAt: matchTime + duration
        ))
        nextRippleID += 1
        if soundRipples.count > 16 {
            soundRipples.removeFirst(soundRipples.count - 16)
        }
    }

    private func handleDragPlantOrDrop(playerId: String, itemId: String, worldX: Double, worldY: Double) -> CommandOutcome {
        guard phase == .freeRoam, let actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard var item = items[itemId], item.location == .player(playerId: playerId) else {
            return CommandOutcome(accepted: false, message: "口袋里没有这件物品")
        }
        // Check if dragged directly onto a destroyStation (fireplace/incinerator) or dropOff fixture!
        if let fixture = scenario.map.fixtures
            .filter({ ($0.hasCapability(.destroyStation) || $0.hasCapability(.dropOff)) && hypot($0.x - worldX, $0.y - worldY) <= 68 })
            .min(by: { hypot($0.x - worldX, $0.y - worldY) < hypot($1.x - worldX, $1.y - worldY) }) {
            if hypot(actor.x - fixture.x, actor.y - fixture.y) <= interactRange + 36 {
                if fixture.hasCapability(.destroyStation) {
                    return handleBurnItem(playerId: playerId, itemId: itemId, fixtureId: fixture.id)
                } else {
                    return handleDeliverItem(playerId: playerId, itemId: itemId, fixtureId: fixture.id)
                }
            }
        }
        // Check if dragged directly onto an alive player within reach!
        if let target = players.values
            .filter({ $0.id != playerId && $0.status == .alive && $0.hidingInContainerId == nil })
            .filter({ hypot($0.x - worldX, $0.y - worldY) <= 58 })
            .min(by: { hypot($0.x - worldX, $0.y - worldY) < hypot($1.x - worldX, $1.y - worldY) }) {
            if hypot(actor.x - target.x, actor.y - target.y) <= interactRange + 32 {
                guard spendFocus(for: playerId, kind: .plantOrForge) else {
                    return CommandOutcome(accepted: false, message: "⚡ 专注度不足，暂时无法偷塞")
                }
                item.location = .player(playerId: target.id)
                item.lastTouchedBy = playerId
                item.tags.insert("planted")
                items[itemId] = item
                let dragRisk = riskProfile(for: actor, baseNoiseRadius: 85)
                transferContact(catA: "player", idA: playerId, catB: "item", idB: itemId, rate: 0.42 * dragRisk.traceTransferMultiplier)
                transferContact(catA: "item", idA: itemId, catB: "player", idB: target.id, rate: 0.45 * dragRisk.traceTransferMultiplier)
                let plantTags = Set((entityTraces[ContactTransferEngine.entityKey(category: "item", id: itemId)] ?? []).map(\.kind)).union(item.tags)
                evaluateDominoReactions(for: playerId, extraEnvTags: ["contact"], targetTags: plantTags)
                bumpPlant(playerId)
                recordHighlight(kind: "plant", actor: actor.displayName, target: "\(target.displayName)的口袋", item: item.name, x: target.x, y: target.y)
                checkObjectiveCompletion(for: playerId, action: .plantItemElsewhere, itemId: itemId)
                completeBonusIfMatching(for: playerId, kind: .plantItem)
                return CommandOutcome(accepted: true, message: "偷偷塞进了 \(target.displayName) 的口袋！")
            }
        }
        // Missed target or dropped on floor -> toss slightly toward cursor & clang loudly!
        let dx = worldX - actor.x
        let dy = worldY - actor.y
        let dist = hypot(dx, dy)
        let tossDist = min(105.0, dist)
        let nx = dist > 1 ? dx / dist : 0
        let ny = dist > 1 ? dy / dist : 0
        let dropX = clamp(actor.x + nx * tossDist, min: 30, max: scenario.map.worldWidth - 30)
        let dropY = clamp(actor.y + ny * tossDist, min: 30, max: scenario.map.worldHeight - 30)
        let dropRoom = findRoom(at: Point2D(x: dropX, y: dropY))?.id ?? actor.roomId
        item.location = .floor(roomId: dropRoom, x: dropX, y: dropY)
        item.lastTouchedBy = playerId
        items[itemId] = item
        transferContact(catA: "player", idA: playerId, catB: "item", idB: itemId, rate: 0.30)
        let dropTags = Set((entityTraces[ContactTransferEngine.entityKey(category: "item", id: itemId)] ?? []).map(\.kind)).union(item.tags)
        evaluateDominoReactions(for: playerId, extraEnvTags: ["contact"], targetTags: dropTags)
        emitSoundRipple(x: dropX, y: dropY, label: "哐当!", radius: 175, colorHex: "#FFAB91", duration: 1.9)
        return CommandOutcome(accepted: true, message: "手滑了！「\(item.name)」哐当掉在脚边！")
    }

    private func handleScrubDecal(playerId: String, decalId: Int, amount: Double) -> CommandOutcome {
        guard phase == .freeRoam, let p = players[playerId], p.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        guard let idx = decals.firstIndex(where: { $0.id == decalId }) else {
            return CommandOutcome(accepted: false)
        }
        let d = decals[idx]
        guard hypot(p.x - d.x, p.y - d.y) <= interactRange + 26 else {
            return CommandOutcome(accepted: false, message: "离污渍太远")
        }
        let scrubRisk = riskProfile(for: p, baseNoiseRadius: 95)
        let step = clamp(amount * scrubRisk.speedMultiplier, min: 0.06, max: 0.65)
        decals[idx].opacity -= step
        if decals[idx].opacity <= 0.14 {
            let traceKind = (d.kind == "bloodPool" || d.kind == "footprint") ? "blood" : "soot"
            applyTrace(kind: traceKind, intensity: 0.36 * scrubRisk.traceTransferMultiplier, sourceActorId: nil, cat: "player", id: playerId)
            decals.remove(at: idx)
            if var mutP = players[playerId] {
                mutP.stats.wipesCount += 1
                mutP.stats.actionsCount += 1
                players[playerId] = mutP
            }
            recordHighlight(kind: "wipe", actor: p.displayName, target: nil, item: nil, x: d.x, y: d.y)
            checkObjectiveCompletion(for: playerId, action: .wipeAnyDecal)
            return CommandOutcome(accepted: true, message: "地上的痕迹彻底擦干净了！")
        }
        return CommandOutcome(accepted: true)
    }

    private func handleAdvanceTaskProgress(playerId: String, delta: Double, sloppy: Bool) -> CommandOutcome {
        guard phase == .freeRoam, let p = players[playerId], p.status == .alive, !p.objectiveCompleted else {
            return CommandOutcome(accepted: false)
        }
        guard let g = resolveGuidance(for: playerId) else {
            return CommandOutcome(accepted: false)
        }
        if hypot(g.targetX - p.x, g.targetY - p.y) > interactRange + 36 {
            return CommandOutcome(accepted: false, message: "离目标太远")
        }
        let taskRisk = riskProfile(for: p, baseDuration: 3.5, baseNoiseRadius: 195)
        var session = activeTaskSessions[playerId] ?? TaskSession(
            objectiveId: g.objectiveId,
            title: g.title,
            progress: 0,
            durationSec: taskRisk.effectiveDuration,
            isActivelyChanneling: true,
            isPausedByWitness: false,
            witnessCount: 0,
            targetX: g.targetX,
            targetY: g.targetY
        )
        let witnesses = witnessingPlayers(for: p)
        if !witnesses.isEmpty {
            session.isPausedByWitness = true
            activeTaskSessions[playerId] = session
            issueLeverageCardsIfNeeded(for: p, session: session, witnesses: witnesses)
        }
        if sloppy || (p.stress >= 70 && Int.random(in: 0..<100) < 25) {
            let isBurn = (p.assignedObjective?.kind == .burnItem)
            emitSoundRipple(
                x: p.x,
                y: p.y,
                label: isBurn ? "黑烟!" : (p.stress >= 70 ? "手滑!" : "咔哒!"),
                radius: taskRisk.effectiveNoiseRadius,
                colorHex: "#FF5252",
                duration: 2.0
            )
            if isBurn {
                addStain(.sootSmoke, to: playerId)
                applyTrace(kind: "soot", intensity: 0.65, sourceActorId: playerId, cat: "player", id: playerId)
            }
            if p.urgency == .rushed {
                applyEntropy(.rushedAction)
            }
        }
        let scaledDelta = delta * taskRisk.speedMultiplier
        session.progress = min(1.0, session.progress + clamp(scaledDelta, min: 0.02, max: 1.0))
        if session.progress >= 1.0 {
            activeTaskSessions.removeValue(forKey: playerId)
            executeGuidedTaskCompletion(for: playerId)
            return CommandOutcome(accepted: true, message: "搞定！秘密任务已完成！")
        }
        activeTaskSessions[playerId] = session
        return CommandOutcome(accepted: true)
    }

    private func handleSnapPhotoAimed(playerId: String, worldX: Double, worldY: Double) -> CommandOutcome {
        guard phase == .freeRoam, let actor = players[playerId], actor.status == .alive else {
            return CommandOutcome(accepted: false)
        }
        if let last = lastPhotoTime[playerId], matchTime - last < 6.0 {
            return CommandOutcome(accepted: false, message: "胶卷显影中（6秒冷却）")
        }
        let actorPos = Point2D(x: actor.x, y: actor.y)
        let aimAngle = atan2(worldY - actor.y, worldX - actor.x)
        let candidate = players.values
            .filter { $0.id != playerId && $0.status == .alive && $0.hidingInContainerId == nil }
            .filter { VisibilitySystem.hasLineOfSight(from: actorPos, to: Point2D(x: $0.x, y: $0.y), maxRadius: 340, walls: activeWalls(), facingAngle: aimAngle) }
            .min { hypot($0.x - worldX, $0.y - worldY) < hypot($1.x - worldX, $1.y - worldY) }

        guard let caught = candidate else {
            lastPhotoTime[playerId] = matchTime - 4.0
            return CommandOutcome(accepted: false, message: "咔嚓！镜头里空无一人！")
        }
        let aimDist = hypot(caught.x - worldX, caught.y - worldY)
        if aimDist > 96 {
            lastPhotoTime[playerId] = matchTime - 4.0
            return CommandOutcome(accepted: false, message: "咔嚓！手抖歪了，没框住目标！")
        }
        guard spendFocus(for: playerId, kind: .snapPhoto) else {
            return CommandOutcome(accepted: false, message: "⚡ 专注度不足，暂时无法抓拍")
        }
        let blurry = aimDist > 52
        lastPhotoTime[playerId] = matchTime
        let roomName = scenario.map.rooms.first(where: { $0.id == caught.roomId })?.name ?? caught.roomId
        let reason: String
        if blurry {
            reason = "拍糊了背影，似乎在「\(roomName)」"
        } else if activeTaskSessions[caught.id]?.isActivelyChanneling == true || activeTaskSessions[caught.id]?.isPausedByWitness == true {
            reason = caught.assignedObjective?.looksSuspiciousBecause ?? "正在鬼祟执行秘密操作"
        } else if !caught.stains.isEmpty {
            reason = "身上带着「\(caught.stains.map(\.displayName).joined(separator: "·"))」"
        } else {
            reason = "半夜在「\(roomName)」独自徘徊"
        }

        let card = LeverageCard(
            id: "snap_\(UUID().uuidString.prefix(8))",
            holderId: playerId,
            targetPlayerId: caught.id,
            targetPlayerName: caught.displayName,
            targetRoleId: caught.roleId,
            targetStains: Array(caught.stains),
            objectiveId: "manual_snap_\(seq)",
            roomName: roomName,
            taskTitle: blurry ? "糊掉抓拍" : "清晰抓拍",
            looksSuspiciousBecause: reason,
            clockTimeText: formatDisplayedClock(),
            createdAt: matchTime,
            isBlurry: blurry
        )
        leverageCards.append(card)
        if var mutActor = players[playerId] {
            mutActor.stats.photosSnapped += 1
            players[playerId] = mutActor
        }
        completeBonusIfMatching(for: playerId, kind: .snapPhoto)
        recordHighlight(kind: "blackmail", actor: actor.displayName, target: caught.displayName, item: blurry ? "糊掉照片" : "拍立得照片", x: caught.x, y: caught.y)
        return CommandOutcome(accepted: true, message: blurry ? "📸 咔嚓！拍到了糊掉的背影照！" : "📸 咔嚓！清晰抓拍「\(caught.displayName)」！")
    }

    // MARK: - Objective, Events, Replay & Endings

    private func checkObjectiveCompletion(
        for playerId: String,
        action: ObjectiveKind? = nil,
        itemId actedItemId: String? = nil,
        fixtureId actedFixtureId: String? = nil,
        containerId actedContainerId: String? = nil
    ) {
        guard var p = players[playerId], !p.objectiveCompleted else { return }
        guard let obj = p.assignedObjective ?? scenario.meta.roles.first(where: { $0.id == p.roleId })?.secretObjective else { return }

        let completed: Bool
        switch obj.kind {
        case .wipeAnyDecal:
            completed = (action == .wipeAnyDecal)
        case .tamperClock:
            completed = (action == .tamperClock)
        case .swapShoes:
            completed = (action == .swapShoes)
        case .triggerBlackout:
            completed = (action == .triggerBlackout)
        case .burnItem:
            if let itemId = obj.targetItemId, let item = items[itemId] {
                completed = (item.location == .destroyed && item.tags.contains("burned"))
            } else {
                completed = (action == .burnItem)
            }
        case .stashItemInContainer:
            if let itemId = obj.targetItemId, let item = items[itemId] {
                if let cid = obj.targetContainerId {
                    completed = (item.location == .container(containerId: cid))
                } else {
                    if case .container = item.location { completed = true } else { completed = false }
                }
            } else if let targetCid = obj.targetContainerId {
                completed = (actedContainerId == targetCid)
            } else {
                completed = (action == .stashItemInContainer)
            }
        case .deliverItemToFixture:
            if let itemId = obj.targetItemId, let item = items[itemId] {
                completed = item.tags.contains("tampered")
            } else if let targetFid = obj.targetFixtureId {
                completed = (actedFixtureId == targetFid)
            } else {
                completed = (action == .deliverItemToFixture)
            }
        case .plantItemElsewhere:
            if let itemId = obj.targetItemId, let item = items[itemId] {
                switch item.location {
                case .container(let cid):
                    completed = (obj.targetContainerId == nil || cid == obj.targetContainerId)
                case .player(let pid):
                    completed = (pid != playerId)
                default:
                    completed = false
                }
            } else {
                completed = (action == .plantItemElsewhere)
            }
        }

        if completed {
            p.objectiveCompleted = true
            p.stats.objectiveCompleted = true
            p.score += obj.rewardPoints
            players[playerId] = p
            recordHighlight(kind: "objectiveComplete", actor: p.displayName, target: nil, item: obj.title, x: p.x, y: p.y)
            pushFeed("你秘密完成了任务：「\(obj.title)」(+\(obj.rewardPoints)分)！")
        }
    }

    private func updateCurrentActAndTwist() {
        let elapsed = max(0, matchTime - freeRoamStartTime)
        let ratio = elapsed / max(1.0, freeRoamDurationSec)
        let nextAct: MatchAct
        if ratio < 0.40 {
            nextAct = .act1Quiet
        } else if ratio < 0.80 {
            nextAct = .act2Chaos
        } else {
            nextAct = .act3Dawn
        }
        guard nextAct != currentAct else { return }
        currentAct = nextAct
        switch nextAct {
        case .act1Quiet:
            break
        case .act2Chaos:
            announce("⚡️ 第二幕 · 雷暴乱斗！全场灯光不稳，趁乱甩锅或抓拍！")
            pushFeed("进入第二幕：雷暴乱斗阶段！")
            if !isBlackout {
                let dur: Double = (nightModifier == .longBlackout) ? 26.0 : 18.0
                let flashes: [Double] = (nightModifier == .longBlackout) ? [2, 6, 10, 14, 19, 23] : [3, 8, 13]
                triggerBlackout(duration: dur, headline: "⚡️ 雷暴炸响！进入第二幕「乱斗时刻」！", lightningOffsets: flashes)
            }
        case .act3Dawn:
            announce("🌅 第三幕 · 黎明倒计时！没藏好黑料的人将被警方一并铐走！")
            pushFeed("进入第三幕：天快亮了，抓紧完成任务或摇铃甩锅！")
            if nightModifier == .longBlackout && !isBlackout {
                triggerBlackout(duration: 16.0, headline: "⚡️ 黎明前最后一次跳闸！谁在摸黑行动？", lightningOffsets: [2, 6, 11])
            }
        }
    }

    private func completeBonusIfMatching(for playerId: String, kind: BonusChallengeKind) {
        guard var p = players[playerId], !p.bonusCompleted, let bonus = p.bonusObjective, bonus.kind == kind else { return }
        p.bonusCompleted = true
        p.stats.bonusCompleted = true
        p.score += bonus.rewardPoints
        players[playerId] = p
        pushFeed("🌟 达成动态悬赏「\(bonus.title)」(+\(bonus.rewardPoints)分)！")
        recordHighlight(kind: "objectiveComplete", actor: p.displayName, target: nil, item: "悬赏：\(bonus.title)", x: p.x, y: p.y)
    }

    private func checkScheduledEvents() {
        let scale = max(0.35, freeRoamDurationSec / max(1.0, scenario.meta.matchDurationSec))
        let elapsed = max(0, matchTime - freeRoamStartTime)
        for ev in scenario.events {
            guard !triggeredEventIDs.contains(ev.id) else { continue }
            let start = ev.triggerWindowStartSec * scale
            let end = ev.triggerWindowEndSec * scale
            if elapsed >= start && elapsed <= end {
                triggeredEventIDs.insert(ev.id)
                switch ev.type {
                case "blackout_lightning":
                    let intervals = (ev.payload["lightningIntervals"] ?? "3,8,14")
                        .split(separator: ",")
                        .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                    let extraDur = (nightModifier == .longBlackout) ? 8.0 : 0.0
                    triggerBlackout(duration: ev.durationSec + extraDur, headline: ev.headline, lightningOffsets: intervals)
                case "random_lock":
                    let cands = (ev.payload["candidateDoors"] ?? "")
                        .split(separator: ",")
                        .map { $0.trimmingCharacters(in: .whitespaces) }
                        .filter { doors[$0] != nil }
                    if let chosen = cands.randomElement(), var d = doors[chosen] {
                        d.isLocked = true
                        d.lockExpiresAt = matchTime + ev.durationSec
                        doors[chosen] = d
                        announce(ev.headline)
                    }
                case "late_telegram":
                    announce(ev.headline)
                    pushFeed("电报急报：\(ev.headline)")
                    if let revealTag = ev.payload["revealTag"] {
                        for (id, var item) in items where item.tags.contains(revealTag) {
                            item.isEvidenceRevealed = true
                            items[id] = item
                        }
                    }
                default:
                    announce(ev.headline)
                }
            }
        }
    }

    private func triggerBlackout(duration: Double, headline: String, lightningOffsets: [Double] = [3, 8, 13]) {
        isBlackout = true
        blackoutEndsAt = matchTime + duration
        pendingLightningTimes = lightningOffsets.map { matchTime + $0 }.sorted()
        applyEntropy(.blackout)
        announce(headline)
        pushFeed(headline)
    }

    private func concludeMatch(winner: String) {
        let ending = scenario.meta.endings.first(where: { $0.winner == winner }) ?? scenario.meta.endings[0]
        let killerIDs = playerOrder.filter { players[$0]?.isKiller == true }

        let revealedObjs = playerOrder.compactMap { pid -> ObjectiveRevealEntry? in
            guard let p = players[pid], let obj = p.assignedObjective else { return nil }
            return ObjectiveRevealEntry(
                id: pid,
                playerName: p.displayName,
                taskTitle: obj.title,
                looksSuspiciousBecause: obj.looksSuspiciousBecause ?? "行为鬼祟",
                completed: p.objectiveCompleted
            )
        }

        let baseCharges = computePoliceCharges(winner: winner)
        resolveGhostBets(winner: winner, charges: baseCharges)
        let policeCharges = baseCharges.map { rec -> PoliceChargeRecord in
            guard players[rec.playerId]?.stats.ghostBetWon == true else { return rec }
            return PoliceChargeRecord(
                id: rec.id,
                playerId: rec.playerId,
                playerName: rec.playerName,
                roleName: rec.roleName,
                isKiller: rec.isKiller,
                arrested: rec.arrested,
                verdictTitle: rec.verdictTitle + " · 🔮押中+40",
                charges: rec.charges,
                personalScore: rec.personalScore + 40,
                personalVictory: rec.personalVictory,
                bonusCompleted: rec.bonusCompleted
            )
        }
        let titles = computeTitles()
        let truthChain = buildTruthChain()
        let causalSummary = buildCausalSummary()

        lastReplay = ReplayLog(
            matchId: currentMatchId,
            scenarioId: scenario.id,
            scenarioTitle: scenario.title,
            durationSec: max(1.0, matchTime),
            paceMode: paceMode,
            nightModifier: nightModifier,
            ending: ending,
            killerPlayerIds: killerIDs,
            titles: titles,
            revealedObjectives: revealedObjs,
            policeCharges: policeCharges,
            frames: replayFrames,
            highlights: replayHighlights,
            betrayalCount: betrayalCount,
            truthChain: truthChain,
            causalSummary: causalSummary
        )
        roundtable = nil
        activeActionChannels.removeAll()
        phase = .replaySummary
        announce("结局达成：【\(ending.title)】—— 警方双线清算与 20 倍速快闪回放开始！")
    }

    private func computePoliceCharges(winner: String) -> [PoliceChargeRecord] {
        // Honor unbroken active secret pacts: +30 points & pardon 1 minor charge!
        var pardonedPlayers = Set<String>()
        for i in secretPacts.indices where secretPacts[i].status == "active" {
            secretPacts[i].status = "honored"
            let a = secretPacts[i].proposerId
            let b = secretPacts[i].targetId
            pardonedPlayers.insert(a)
            pardonedPlayers.insert(b)
            if var pa = players[a] { pa.score += 30; pa.stats.keptPact = true; players[a] = pa }
            if var pb = players[b] { pb.score += 30; pb.stats.keptPact = true; players[b] = pb }
        }

        let dirtyTags: Set<String> = ["bloody", "murderWeapon", "incriminating", "stolenCandidate", "forgery", "powder", "wineStain"]
        let dirtyStains: Set<VisualStain> = [.bloodSleeve, .sootSmoke, .whitePowder, .wineSplash, .syrupHand, .inkSmudge]

        return playerOrder.compactMap { pid -> PoliceChargeRecord? in
            guard let p = players[pid] else { return nil }
            let roleName = scenario.meta.roles.first(where: { $0.id == p.roleId })?.name ?? p.roleId
            var charges: [String] = []

            if p.isKiller {
                let arrested = (winner == "innocents" || winner == "nobody")
                let slain = (p.status == .dead)
                if slain {
                    charges.append("竟是原凶杀案真凶，中途死于宾客黑吃黑！")
                } else if arrested {
                    charges.append("谋杀\(scenario.meta.victim.name)")
                } else {
                    charges.append("成功嫁祸替罪羊，清晨大摇大摆离开")
                }
                let verdict: String
                if slain {
                    verdict = "💀 死于黑吃黑（原真凶）"
                } else if arrested {
                    verdict = "⛓ 凶杀主犯（收押）"
                } else {
                    verdict = "😈 完美脱身！"
                }
                let winBonus = (!arrested && !slain) ? 60 : 0
                let finalScore = p.score + winBonus
                return PoliceChargeRecord(
                    id: pid,
                    playerId: pid,
                    playerName: p.displayName,
                    roleName: roleName,
                    isKiller: true,
                    arrested: arrested && !slain,
                    verdictTitle: verdict,
                    charges: charges,
                    personalScore: finalScore,
                    personalVictory: (!arrested && !slain),
                    bonusCompleted: p.bonusCompleted
                )
            }

            // Ordinary player who killed someone ("绝境灭口" / "黑吃黑")!
            if p.stats.killsCount > 0 {
                if p.stats.killedRealKiller {
                    charges.append("意外手刃了真正的凶手，但仍涉嫌故意杀人")
                } else {
                    charges.append("为了掩盖黑料痛下杀手灭口（\(p.stats.killsCount)人）")
                }
            }

            // Check dirty items still held at dawn
            for item in items.values where item.location == .player(playerId: pid) {
                if !item.tags.isDisjoint(with: dirtyTags) {
                    charges.append("随身携带赃证「\(item.name)」")
                }
            }
            // Check visible stains
            let myDirtyStains = p.stains.intersection(dirtyStains)
            if !myDirtyStains.isEmpty {
                let list = myDirtyStains.map(\.displayName).joined(separator: "、")
                charges.append("衣物残留破绽（\(list)）")
            }
            // Check exposed leverage cards
            for card in leverageCards where card.targetPlayerId == pid && card.isPresented && !card.isTorn {
                charges.append("被当庭曝光：\(card.looksSuspiciousBecause)")
            }
            // Check forgery charges
            if p.stats.forgeryCaughtCount > 0 {
                charges.append("圆桌当庭造假被戳穿（\(p.stats.forgeryCaughtCount)次）")
            } else if p.stats.forgeriesCount > 0 {
                charges.append("暗中伪造证物/照片（\(p.stats.forgeriesCount)次）")
            }
            // Check unfinished secret task
            if !p.objectiveCompleted {
                let taskName = p.assignedObjective?.title ?? "私密黑料"
                charges.append("没来得及掩盖「\(taskName)」")
            }

            // If player honored a secret pact, pardon 1 minor charge (if they didn't kill anyone)!
            if pardonedPlayers.contains(pid) && p.stats.killsCount == 0 && !charges.isEmpty {
                charges.removeLast()
            }

            let arrested = (winner == "nobody") || !charges.isEmpty
            if !arrested && p.objectiveCompleted {
                completeBonusIfMatching(for: pid, kind: .surviveClean)
            }
            let updatedScore = (players[pid]?.score ?? p.score) + (winner == "innocents" && !arrested ? 30 : 0)
            let updatedBonusDone = players[pid]?.bonusCompleted ?? p.bonusCompleted

            let verdict: String
            if p.stats.killedRealKiller {
                verdict = "⚔️ 手刃真凶（仍按重罪收押）"
            } else if p.stats.killsCount > 0 {
                verdict = "⛓ 灭口凶犯（重罪收押）"
            } else if !arrested && winner == "innocents" {
                verdict = "👑 完美脱身！"
            } else if !arrested {
                verdict = "🕊 清白脱身！"
            } else if winner == "innocents" && !p.objectiveCompleted {
                verdict = "🚔 抓到凶手但自己进局子"
            } else if winner == "killer" && p.stats.wasWronglyJailed {
                verdict = "😭 头号冤种（替凶手顶罪）"
            } else {
                verdict = "🚔 顺带铐走！"
            }

            return PoliceChargeRecord(
                id: pid,
                playerId: pid,
                playerName: p.displayName,
                roleName: roleName,
                isKiller: false,
                arrested: arrested,
                verdictTitle: verdict,
                charges: charges.isEmpty ? ["所有痕迹均已处理干净，警方毫无破绽可抓"] : charges,
                personalScore: updatedScore,
                personalVictory: !arrested,
                bonusCompleted: updatedBonusDone
            )
        }
    }

    private func resolveGhostBets(winner: String, charges: [PoliceChargeRecord]) {
        let arrestedCount = charges.filter(\.arrested).count
        for pid in playerOrder {
            guard var p = players[pid], var bet = p.ghostBet, bet.resolvedWon == nil else { continue }
            let won: Bool
            switch bet.kind {
            case .killerEscapes: won = (winner == "killer")
            case .killerCaught: won = (winner == "innocents")
            case .massArrest: won = (arrestedCount >= 4)
            }
            bet.resolvedWon = won
            p.ghostBet = bet
            if won {
                p.stats.ghostBetWon = true
                p.score += 40
            }
            players[pid] = p
        }
    }

    private func computeTitles() -> [TitleAward] {
        var awards: [TitleAward] = []
        var usedPlayers = Set<String>()

        for rule in scenario.dialogues.titleRules {
            let winnerId: String?
            switch rule.metric {
            case "killerWasDetective":
                winnerId = playerOrder.first { id in
                    guard let p = players[id] else { return false }
                    return p.isKiller && p.stats.wasDetective
                }
            case "vigilanteJailbird":
                winnerId = playerOrder.first { players[$0]?.stats.killedRealKiller == true }
            case "betrayalMaster":
                winnerId = playerOrder.first { players[$0]?.stats.betrayedAlly == true }
            case "wronglyJailed":
                winnerId = playerOrder.first { players[$0]?.stats.wasWronglyJailed == true }
            case "mostActions":
                winnerId = playerOrder.max { (players[$0]?.stats.actionsCount ?? 0) < (players[$1]?.stats.actionsCount ?? 0) }
            case "mostPlants":
                winnerId = playerOrder.filter { (players[$0]?.stats.plantsCount ?? 0) > 0 }
                    .max { (players[$0]?.stats.plantsCount ?? 0) < (players[$1]?.stats.plantsCount ?? 0) }
            case "clownDetective":
                winnerId = playerOrder.first { (players[$0]?.stats.searchesFailed ?? 0) > 0 }
            case "mostHaunts":
                winnerId = playerOrder.filter { (players[$0]?.stats.hauntsCount ?? 0) > 0 }
                    .max { (players[$0]?.stats.hauntsCount ?? 0) < (players[$1]?.stats.hauntsCount ?? 0) }
            case "forgerKing":
                winnerId = playerOrder.filter { (players[$0]?.stats.forgeriesCount ?? 0) > 0 || (players[$0]?.stats.forgeryCaughtCount ?? 0) > 0 }
                    .max { ((players[$0]?.stats.forgeriesCount ?? 0) + (players[$0]?.stats.forgeryCaughtCount ?? 0)) < ((players[$1]?.stats.forgeriesCount ?? 0) + (players[$1]?.stats.forgeryCaughtCount ?? 0)) }
            case "ghostMenace":
                winnerId = playerOrder.filter { (players[$0]?.stats.ghostPrankPoints ?? 0) >= 20 }
                    .max { (players[$0]?.stats.ghostPrankPoints ?? 0) < (players[$1]?.stats.ghostPrankPoints ?? 0) }
            case "midnightOracle":
                winnerId = playerOrder.first { players[$0]?.stats.ghostBetWon == true }
            default:
                winnerId = nil
            }

            if let wid = winnerId, !usedPlayers.contains(wid), let p = players[wid] {
                usedPlayers.insert(wid)
                let roleName = scenario.meta.roles.first(where: { $0.id == p.roleId })?.name ?? p.roleId
                awards.append(TitleAward(
                    id: rule.id,
                    playerId: wid,
                    playerName: p.displayName,
                    roleName: roleName,
                    title: rule.title,
                    description: rule.description
                ))
            }
        }
        // Universal core-system titles (work across every map without scenario config)
        let extraRules: [(id: String, title: String, desc: String, pick: () -> String?)] = [
            ("core_redemption", "绝地洗白王", "信用破产后亲自拉出红线铁证逆转口碑！", {
                self.playerOrder.first { (self.players[$0]?.stats.redemptionsCount ?? 0) > 0 }
            }),
            ("core_linker", "铁面拆台王", "在圆桌亲手连出最多红线冲突与闭环！", {
                self.playerOrder.filter { (self.players[$0]?.stats.linksCreatedCount ?? 0) > 0 }
                    .max { (self.players[$0]?.stats.linksCreatedCount ?? 0) < (self.players[$1]?.stats.linksCreatedCount ?? 0) }
            }),
            ("core_bankrupt", "狼来了", "信用星级跌到谷底，说话连鬼都不信了！", {
                self.playerOrder.first { (self.players[$0]?.credibility ?? FactEngine.maxCredibility) == 0 }
            }),
            ("core_trickster", "调虎离山王", "四处掷石制造假声波，把全场耍得团团转！", {
                self.playerOrder.filter { (self.players[$0]?.stats.distractionsTossed ?? 0) >= 2 }
                    .max { (self.players[$0]?.stats.distractionsTossed ?? 0) < (self.players[$1]?.stats.distractionsTossed ?? 0) }
            })
        ]
        for rule in extraRules {
            if let wid = rule.pick(), !usedPlayers.contains(wid), let p = players[wid] {
                usedPlayers.insert(wid)
                let roleName = scenario.meta.roles.first(where: { $0.id == p.roleId })?.name ?? p.roleId
                awards.append(TitleAward(
                    id: rule.id,
                    playerId: wid,
                    playerName: p.displayName,
                    roleName: roleName,
                    title: rule.title,
                    description: rule.desc
                ))
            }
        }
        return awards
    }

    private func recordReplayFrame() {
        let actors = playerOrder.compactMap { id -> ReplayFrame.ActorPos? in
            guard let p = players[id] else { return nil }
            return ReplayFrame.ActorPos(playerId: id, x: p.x, y: p.y, status: p.status, roomId: p.roomId)
        }
        replayFrames.append(ReplayFrame(t: matchTime, actors: actors, isBlackout: isBlackout, isLightning: isLightningFlash))
    }

    private func recordHighlight(kind: String, actor: String?, target: String?, item: String?, x: Double, y: Double) {
        let fallback = (kind == "betrayal")
            ? "💔 {actor} 反手背刺盟友 {target}（{item}）！"
            : "{actor} 进行了操作"
        let tpl = scenario.dialogues.replayTemplates[kind] ?? fallback
        var text = tpl
            .replacingOccurrences(of: "{actor}", with: actor ?? "某人")
            .replacingOccurrences(of: "{target}", with: target ?? "对方")
            .replacingOccurrences(of: "{item}", with: item ?? "神秘物件")
        if text.count > 44 {
            text = String(text.prefix(44)) + "…"
        }
        replayHighlights.append(ReplayHighlight(id: nextHighlightID, t: matchTime, kind: kind, text: text, x: x, y: y))
        nextHighlightID += 1
    }

    // MARK: - Helpers

    private func appendDecal(_ d: DecalRecord) {
        decals.append(d)
        nextDecalID += 1
        if decals.count > maxDecals {
            decals.removeFirst(decals.count - maxDecals)
        }
    }

    private func addStain(_ stain: VisualStain, to playerId: String) {
        guard var p = players[playerId] else { return }
        p.stains.insert(stain)
        players[playerId] = p
    }

    private func bumpAction(_ playerId: String) {
        guard var p = players[playerId] else { return }
        p.stats.actionsCount += 1
        players[playerId] = p
    }

    private func bumpPlant(_ playerId: String) {
        guard var p = players[playerId] else { return }
        p.stats.plantsCount += 1
        p.stats.actionsCount += 1
        players[playerId] = p
    }

    private func announce(_ text: String) {
        activeAnnouncement = text
        announcementEndsAt = matchTime + 5.0
    }

    private func pushFeed(_ text: String) {
        feedMessages.append(text)
        if feedMessages.count > 24 {
            feedMessages.removeFirst(feedMessages.count - 24)
        }
    }

    private func findRoom(at pt: Point2D) -> RoomDef? {
        scenario.map.rooms.first { $0.contains(point: pt, tileSize: scenario.map.tileSize) }
    }

    private func isFloorItem(_ item: EvidenceItem) -> Bool {
        if case .floor = item.location { return true }
        return false
    }

    private func clamp(_ value: Double, min lo: Double, max hi: Double) -> Double {
        Swift.max(lo, Swift.min(hi, value))
    }
}
