import SwiftUI
import SpriteKit
import GameCore
import GameNet
import GameRender

// MARK: - SpriteKit Host View with Keyboard Focus

final class FocusableSKView: SKView {
    override var acceptsFirstResponder: Bool { true }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.acceptsMouseMovedEvents = true
        let ok = window?.makeFirstResponder(self) ?? false
        GameLogger.shared.debug("FOCUS", "FocusableSKView viewDidMoveToWindow makeFirstResponder=\(ok)")
    }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        super.mouseDown(with: event)
    }
}

final class WorldSceneHolder {
    weak var scene: WorldScene?
}

struct SpriteKitWorldView: NSViewRepresentable {
    let scenario: ScenarioPack
    let snapshot: GameSnapshot
    let localPlayerId: String?
    let speakingPlayerIds: Set<String>
    let sceneHolder: WorldSceneHolder
    let onMove: (Double, Double) -> Void
    let onPrimaryAction: () -> Void
    let onHideToggle: () -> Void
    let onLockDoor: () -> Void
    let onWipeSelf: () -> Void
    let onPlantPocket: () -> Void
    let onKillNearest: () -> Void
    let onRingBell: () -> Void
    let onCancelTask: () -> Void
    let onToggleMic: () -> Void
    let onSnapPhoto: () -> Void
    let onSnapPhotoAimed: (Double, Double) -> Void
    let onScrubDecal: (Int, Double) -> Void
    let onGhostSlingshot: (Double, Double) -> Void
    let onGhostDoorTug: (String, Bool) -> Void
    let onViewfinderChanged: (Bool) -> Void
    let onConfrontDemand: () -> Void
    let onConfrontForgive: () -> Void
    let onProposePact: () -> Void
    let onFakeShoeCover: () -> Void
    let onGhostBoo: () -> Void
    let onTossDistraction: (Double, Double) -> Void
    let onClickPickupItem: (String) -> Void
    let onClickTakeFromContainer: (String, String) -> Void
    let onClickDoor: (String, Bool) -> Void
    let onClickFixture: (FixtureDef) -> Void
    let onCompareLineage: (String, String, String, String) -> Void

    func makeNSView(context: Context) -> FocusableSKView {
        let view = FocusableSKView()
        let scene = WorldScene(scenario: scenario, size: CGSize(width: 960, height: 640))
        bind(scene)
        view.presentScene(scene)
        view.ignoresSiblingOrder = true
        context.coordinator.scene = scene
        sceneHolder.scene = scene
        return view
    }

    func updateNSView(_ nsView: FocusableSKView, context: Context) {
        if let scene = context.coordinator.scene {
            sceneHolder.scene = scene
            bind(scene)
            scene.updateState(snapshot: snapshot, localPlayerId: localPlayerId, speakingPlayerIds: speakingPlayerIds)
        }
    }

    private func bind(_ scene: WorldScene) {
        scene.onMoveInput = onMove
        scene.onPrimaryAction = onPrimaryAction
        scene.onHideToggle = onHideToggle
        scene.onLockDoor = onLockDoor
        scene.onWipeSelf = onWipeSelf
        scene.onPlantPocket = onPlantPocket
        scene.onKillNearest = onKillNearest
        scene.onRingBell = onRingBell
        scene.onCancelTask = onCancelTask
        scene.onToggleMic = onToggleMic
        scene.onSnapPhoto = onSnapPhoto
        scene.onSnapPhotoAimed = onSnapPhotoAimed
        scene.onScrubDecal = onScrubDecal
        scene.onGhostSlingshot = onGhostSlingshot
        scene.onGhostDoorTug = onGhostDoorTug
        scene.onViewfinderChanged = onViewfinderChanged
        scene.onConfrontDemand = onConfrontDemand
        scene.onConfrontForgive = onConfrontForgive
        scene.onProposePact = onProposePact
        scene.onFakeShoeCover = onFakeShoeCover
        scene.onGhostBoo = onGhostBoo
        scene.onTossDistraction = onTossDistraction
        scene.onClickPickupItem = onClickPickupItem
        scene.onClickTakeFromContainer = onClickTakeFromContainer
        scene.onClickDoor = onClickDoor
        scene.onClickFixture = onClickFixture
        scene.onCompareLineage = onCompareLineage
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var scene: WorldScene? }
}

struct SpriteKitReplayView: NSViewRepresentable {
    let scenario: ScenarioPack
    let replay: ReplayLog
    let onHighlight: (String) -> Void

    func makeNSView(context: Context) -> SKView {
        let view = SKView()
        let scene = ReplayScene(scenario: scenario, replay: replay, size: CGSize(width: 900, height: 560))
        scene.onHighlight = onHighlight
        view.presentScene(scene)
        return view
    }

    func updateNSView(_ nsView: SKView, context: Context) {}
}

// MARK: - Act 1: Intro Elect Chief Detective

struct IntroElectionView: View {
    @ObservedObject var session: GameSessionController
    let snapshot: GameSnapshot
    let scenario: ScenarioPack

    private var me: PlayerView? {
        snapshot.players.first(where: { $0.id == session.localPlayerId })
    }

    private var myRole: RoleDef? {
        guard let rid = me?.roleId else { return nil }
        return scenario.meta.roles.first(where: { $0.id == rid })
    }

    private var myStartingItems: [EvidenceItem] {
        guard let pid = session.localPlayerId else { return [] }
        return snapshot.items.filter { $0.location == .player(playerId: pid) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("第一幕 · 命案惊魂 & 秘密发牌")
                    .font(.system(.caption, design: .monospaced).bold())
                    .foregroundColor(.red)
                Text(scenario.meta.victim.causeSummary)
                    .font(.system(.title3, design: .monospaced).bold())
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)

                HStack(spacing: 8) {
                    Text(snapshot.paceMode.displayName)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.blue.opacity(0.28))
                        .foregroundColor(.cyan)
                        .cornerRadius(5)
                    Text("\(snapshot.nightModifier.icon) \(snapshot.nightModifier.title)：\(snapshot.nightModifier.summary)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.22))
                        .foregroundColor(.orange)
                        .cornerRadius(5)
                }

                // Prominent Secret Identity & Blackmail Task Deal Card!
                if let me {
                    secretDealCard(me: me)
                        .frame(maxWidth: 780)
                }

                Text("看清你的底牌后，投票推举「主查侦探」（倒计时 \(Int(snapshot.remainingPhaseTime)) 秒）")
                    .font(.system(.callout, design: .monospaced).bold())
                    .foregroundColor(.yellow)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 14) {
                    ForEach(snapshot.players) { p in
                        let role = scenario.meta.roles.first(where: { $0.id == p.roleId })
                        let votes = snapshot.detectiveVotes.values.filter { $0 == p.id }.count
                        VStack(spacing: 8) {
                            if let role {
                                Image(nsImage: PixelArtFactory.makePixelPortraitImage(role: role, expression: p.isKillerRevealed ? .smirk : .normal, isDetective: false, size: 80))
                                    .interpolation(.none)
                                    .resizable()
                                    .frame(width: 68, height: 68)
                                    .cornerRadius(6)
                            }
                            Text(p.displayName).font(.system(.headline, design: .monospaced))
                            Text(role.map { "\($0.title) · \($0.name)" } ?? "").font(.caption).foregroundColor(.gray)
                            Button("推举 (\(votes)票)") {
                                session.send(.voteDetective(targetPlayerId: p.id))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(snapshot.detectiveVotes[session.localPlayerId ?? ""] == p.id ? .green : .orange)
                        }
                        .padding(12)
                        .background(Color.white.opacity(0.06))
                        .cornerRadius(10)
                    }
                }
                .frame(maxWidth: 780)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func secretDealCard(me: PlayerView) -> some View {
        let isKiller = me.isKillerRevealed
        let borderColor: Color = isKiller ? .red : .yellow
        let task = me.assignedObjective ?? myRole?.secretObjective

        HStack(alignment: .top, spacing: 16) {
            if let role = myRole {
                Image(nsImage: PixelArtFactory.makePixelPortraitImage(role: role, expression: isKiller ? .smirk : .sweating, isDetective: false, size: 96))
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 82, height: 82)
                    .cornerRadius(8)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(borderColor, lineWidth: 2))
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(isKiller ? "🔪 你的底牌：真凶" : "🎭 你的底牌：怀鬼宾客")
                        .font(.system(.headline, design: .monospaced).bold())
                        .foregroundColor(isKiller ? .red : .yellow)
                    if let role = myRole {
                        Text("（饰演：\(role.title)·\(role.name)）")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                    Spacer()
                    Text("仅你可见")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.6))
                        .foregroundColor(.white.opacity(0.8))
                        .cornerRadius(4)
                }

                if let task {
                    Text("📌 本局黑料任务：\(task.title)")
                        .font(.system(.callout, design: .monospaced).bold())
                        .foregroundColor(.white)
                    Text(task.description)
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.82))
                    if let sus = task.looksSuspiciousBecause {
                        Text("⚠️ 风险提示：\(sus)（被撞见会被拿把柄卡，天亮没处理完会顺带被警方铐走！）")
                            .font(.caption2.bold())
                            .foregroundColor(.orange)
                    }
                }

                HStack(spacing: 12) {
                    let itemNames = myStartingItems.map(\.name).joined(separator: "、")
                    Text("🎒 初始携带：\(itemNames.isEmpty ? "无" : itemNames)")
                        .font(.caption2)
                        .foregroundColor(.cyan)
                    if !me.stains.isEmpty {
                        Text("💧 身上破绽：\(me.stains.map(\.displayName).joined(separator: "、"))")
                            .font(.caption2.bold())
                            .foregroundColor(.red)
                    }
                }

                if let bonus = me.bonusObjective {
                    Text("🌟 动态悬赏（+\(bonus.rewardPoints)分）：\(bonus.title) — \(bonus.description)")
                        .font(.caption2.bold())
                        .foregroundColor(.mint)
                }

                if isKiller {
                    Text("💡 建议：抢下「主查侦探」徽章！一边带节奏搜查别人，一边偷偷擦血、把凶器塞进替罪羊包里。")
                        .font(.caption2.bold())
                        .foregroundColor(Color(red: 1.0, green: 0.65, blue: 0.65))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isKiller ? Color.red.opacity(0.18) : Color.yellow.opacity(0.10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(borderColor, lineWidth: 2))
        .cornerRadius(10)
    }
}

// MARK: - Act 2: Main Free-Roam World View

struct GameContainerView: View {
    @ObservedObject var session: GameSessionController
    @ObservedObject private var voice: VoiceChatManager
    @ObservedObject private var sound = SoundManager.shared
    let snapshot: GameSnapshot
    let scenario: ScenarioPack
    @State private var blackmailTarget: PlayerView?
    @State private var blackmailText: String = "我不说出去，开会你必须替我作证！"
    @State private var leverageDemandCard: LeverageCard?
    @State private var leverageDemandText: String = "交出一件随身物品，我当场撕掉这张把柄卡！"
    @State private var leverageDemandItemTransfer: Bool = true
    @State private var leverageDemandSilence: Bool = false
    @State private var showLogPanel: Bool = false
    @State private var logLines: [String] = []
    @State private var hadLastBreath: Bool = false
    @State private var smearBloodItem: EvidenceItem?
    @State private var tamperPolaroidCard: LeverageCard?
    @State private var activeClockFixture: FixtureDef?
    @State private var activePowerFixture: FixtureDef?
    @State private var sceneHolder = WorldSceneHolder()
    @State private var selectedGhostNoteIndex: Int = 0
    @State private var ghostSelectedRoom: String = ""
    @State private var showTaskMiniGame: Bool = false
    @State private var expandTaskCard: Bool = false
    @State private var isViewfinderOn: Bool = false
    @State private var draggingPocketItem: EvidenceItem? = nil
    @State private var pocketDragLocation: CGPoint = .zero
    @State private var showObservedFacts: Bool = false
    @State private var showTracePanel: Bool = false
    @State private var showContractComposer: Bool = false
    @State private var contractCounterpartyId: String = ""
    @State private var contractStakeItemId: String = ""
    @State private var contractConditionKind: String = "voteFor"
    @State private var contractTargetId: String = ""

    init(session: GameSessionController, snapshot: GameSnapshot, scenario: ScenarioPack) {
        self.session = session
        self.voice = session.voice
        self.snapshot = snapshot
        self.scenario = scenario
    }

    private var me: PlayerView? {
        snapshot.players.first(where: { $0.id == session.localPlayerId })
    }

    private var myRole: RoleDef? {
        guard let rid = me?.roleId else { return nil }
        return scenario.meta.roles.first(where: { $0.id == rid })
    }

    private var myItems: [EvidenceItem] {
        guard let pid = session.localPlayerId else { return [] }
        return snapshot.items.filter { $0.location == .player(playerId: pid) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Status Bar
            HStack(spacing: 14) {
                Text(scenario.title)
                    .font(.system(.headline, design: .monospaced))
                    .foregroundColor(Color(red: 0.96, green: 0.84, blue: 0.45))

                Text(snapshot.currentAct.displayName)
                    .font(.system(.caption, design: .monospaced).bold())
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(snapshot.currentAct == .act3Dawn ? Color.red.opacity(0.42) : (snapshot.currentAct == .act2Chaos ? Color.orange.opacity(0.32) : Color.white.opacity(0.10)))
                    .foregroundColor(snapshot.currentAct == .act3Dawn ? .yellow : .white)
                    .cornerRadius(5)

                Text("\(snapshot.nightModifier.icon) \(snapshot.nightModifier.title)")
                    .font(.system(.caption2, design: .monospaced).bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.orange.opacity(0.22))
                    .foregroundColor(.orange)
                    .cornerRadius(5)

                Text("⏱ 剩余 \(Int(snapshot.remainingPhaseTime))s")
                    .font(.system(.callout, design: .monospaced).bold())
                    .foregroundColor(snapshot.remainingPhaseTime < 60 ? .red : .white)

                Text("🕰 挂钟 \(formatClock(snapshot.displayedClockTime))")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(snapshot.clockOffsetSec != 0 ? .orange : .gray)

                if snapshot.isBlackout {
                    Text(snapshot.isLightningFlash ? "⚡️ 闪电!" : "🌑 停电中")
                        .font(.system(.callout, design: .monospaced).bold())
                        .foregroundColor(.cyan)
                }

                Text("\(snapshot.entropyPhase.icon) \(snapshot.entropyPhase.displayName) \(Int(snapshot.entropyValue))")
                    .font(.system(.caption2, design: .monospaced).bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(snapshot.entropyPhase == .meltdown ? Color.red.opacity(0.42) : (snapshot.entropyPhase == .volatile ? Color.orange.opacity(0.32) : Color.white.opacity(0.10)))
                    .foregroundColor(snapshot.entropyPhase == .meltdown ? .yellow : .white)
                    .cornerRadius(5)

                if let me, me.status == .alive, snapshot.phase == .freeRoam {
                    Button {
                        session.send(.setActionUrgency(urgency: me.urgency.next))
                    } label: {
                        Text("\(me.urgency.icon) \(me.urgency.displayName)")
                            .font(.system(.caption2, design: .monospaced).bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(me.urgency == .rushed ? Color.red.opacity(0.30) : (me.urgency == .stealth ? Color.mint.opacity(0.24) : Color.white.opacity(0.12)))
                            .foregroundColor(me.urgency == .rushed ? .orange : (me.urgency == .stealth ? .mint : .white))
                            .cornerRadius(5)
                    }
                    .buttonStyle(.plain)

                    if me.stress >= 20 {
                        Text("💓\(Int(me.stress))")
                            .font(.system(.caption2, design: .monospaced).bold())
                            .foregroundColor(me.stress >= 65 ? .red : .pink)
                    }
                }

                if snapshot.isEavesdropping {
                    Text("👂 贴门偷听")
                        .font(.system(.caption2, design: .monospaced).bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.teal.opacity(0.32))
                        .foregroundColor(.cyan)
                        .cornerRadius(5)
                }

                if let me, me.status == .alive, snapshot.phase == .freeRoam {
                    let cd = Int(ceil(snapshot.distractionCooldownRemaining))
                    Text(cd > 0 ? "🪨 \(cd)s" : "🪨 [T]掷石")
                        .font(.system(.caption2, design: .monospaced).bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(cd > 0 ? Color.gray.opacity(0.24) : Color.cyan.opacity(0.22))
                        .foregroundColor(cd > 0 ? .gray : .cyan)
                        .cornerRadius(5)

                    if !me.traceKinds.isEmpty {
                        Button {
                            session.send(.scrubEntityTraces(category: "player", entityId: me.id))
                        } label: {
                            Text("🧬 \(me.traceKinds.joined(separator: "·")) 擦净")
                                .font(.system(.caption2, design: .monospaced).bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Color.pink.opacity(0.30))
                                .foregroundColor(.pink)
                                .cornerRadius(5)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        showObservedFacts.toggle()
                        if showObservedFacts { showTracePanel = false; showContractComposer = false }
                    } label: {
                        Text("👁 见闻(\(snapshot.observedFacts.count))")
                            .font(.system(.caption2, design: .monospaced).bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(showObservedFacts ? Color.indigo.opacity(0.55) : Color.white.opacity(0.12))
                            .foregroundColor(.white)
                            .cornerRadius(5)
                    }
                    .buttonStyle(.plain)

                    if !snapshot.traceSummaryByKey.isEmpty {
                        Button {
                            showTracePanel.toggle()
                            if showTracePanel { showObservedFacts = false; showContractComposer = false }
                        } label: {
                            Text("🔎 痕(\(snapshot.traceSummaryByKey.count))")
                                .font(.system(.caption2, design: .monospaced).bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(showTracePanel ? Color.red.opacity(0.45) : Color.white.opacity(0.12))
                                .foregroundColor(.pink)
                                .cornerRadius(5)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        showContractComposer.toggle()
                        if showContractComposer {
                            showObservedFacts = false
                            showTracePanel = false
                            let others = snapshot.players.filter { $0.id != me.id && $0.status == .alive }
                            if contractCounterpartyId.isEmpty, let first = others.first { contractCounterpartyId = first.id }
                            if contractTargetId.isEmpty, let first = others.first { contractTargetId = first.id }
                        }
                    } label: {
                        Text("📜 契约")
                            .font(.system(.caption2, design: .monospaced).bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(showContractComposer ? Color.cyan.opacity(0.45) : Color.cyan.opacity(0.20))
                            .foregroundColor(.cyan)
                            .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button {
                    sound.toggleEnabled()
                } label: {
                    Label(sound.isEnabled ? "音效" : "静音",
                          systemImage: sound.isEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                }
                .buttonStyle(.bordered)
                .font(.caption)

                Button {
                    voice.toggleMic()
                } label: {
                    Label(voice.isMicMuted ? "已静音 [M]" : (voice.isLocalSpeaking ? "说话中… [M]" : "开麦中 [M]"),
                          systemImage: voice.isMicMuted ? "mic.slash.fill" : "mic.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(voice.isMicMuted ? .gray : (voice.isLocalSpeaking ? .green : .teal))
                .font(.caption)

                Button {
                    logLines = GameLogger.shared.recentLines(limit: 120)
                    showLogPanel.toggle()
                } label: {
                    Label("日志", systemImage: "doc.text.magnifyingglass")
                }
                .buttonStyle(.bordered)
                .font(.caption)

                if me?.status == .alive {
                    Button {
                        session.send(.ringBell)
                    } label: {
                        Label("摇铃召开圆桌会", systemImage: "bell.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                } else {
                    Text(me?.status == .jailed ? "⛓ 被关地下室（可拉闸/搞事）" : "👻 灵魂状态（可制造灵异响动）")
                        .font(.system(.callout, design: .monospaced))
                        .foregroundColor(.purple)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.black.opacity(0.75))

            if let ann = snapshot.activeAnnouncement {
                Text(ann)
                    .font(.system(.callout, design: .monospaced).bold())
                    .foregroundColor(.yellow)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(Color(red: 0.45, green: 0.12, blue: 0.12).opacity(0.9))
            }

            // Full-Bleed Pixel World Canvas with Slim Diegetic Floating Overlays
            GeometryReader { geo in
                ZStack {
                    SpriteKitWorldView(
                        scenario: scenario,
                        snapshot: snapshot,
                        localPlayerId: session.localPlayerId,
                        speakingPlayerIds: voice.speakingPlayerIds,
                        sceneHolder: sceneHolder,
                        onMove: { dx, dy in session.send(.move(dx: dx, dy: dy)) },
                        onPrimaryAction: performPrimaryKeyAction,
                        onHideToggle: performHideToggle,
                        onLockDoor: performLockDoor,
                        onWipeSelf: { session.send(.wipeSelfBlood) },
                        onPlantPocket: performPlantPocket,
                        onKillNearest: performKillNearest,
                        onRingBell: { session.send(.ringBell) },
                        onCancelTask: {
                            showTaskMiniGame = false
                            session.send(.cancelTask)
                        },
                        onToggleMic: { voice.toggleMic() },
                        onSnapPhoto: { session.send(.snapPhoto(targetPlayerId: nil)) },
                        onSnapPhotoAimed: { wx, wy in session.send(.snapPhotoAimed(worldX: wx, worldY: wy)) },
                        onScrubDecal: { id, amt in session.send(.scrubDecal(decalId: id, amount: amt)) },
                        onGhostSlingshot: { angle, power in
                            session.send(.ghostThrowPaperPlane(angle: angle, power: power, templateIndex: selectedGhostNoteIndex))
                        },
                        onGhostDoorTug: { doorId, hold in
                            session.send(.ghostTugDoor(doorId: doorId, hold: hold))
                        },
                        onViewfinderChanged: { active in
                            isViewfinderOn = active
                        },
                        onConfrontDemand: performConfrontDemand,
                        onConfrontForgive: performConfrontForgive,
                        onProposePact: performProposePact,
                        onFakeShoeCover: performFakeShoeCover,
                        onGhostBoo: { session.send(.ghostBooNearest) },
                        onTossDistraction: { wx, wy in session.send(.tossDistraction(worldX: wx, worldY: wy)) },
                        onClickPickupItem: { itemId in session.send(.pickupItem(itemId: itemId)) },
                        onClickTakeFromContainer: { itemId, containerId in
                            session.send(.takeItemFromContainer(itemId: itemId, containerId: containerId))
                        },
                        onClickDoor: { doorId, lock in session.send(.toggleDoor(doorId: doorId, lock: lock)) },
                        onClickFixture: { f in
                            if f.hasCapability(.clockTamper) {
                                activeClockFixture = f
                            } else if f.hasCapability(.powerSwitch) {
                                activePowerFixture = f
                            } else if f.hasCapability(.meetingBell) {
                                session.send(.ringBell)
                            } else if f.hasCapability(.disguiseStation) {
                                session.send(.swapShoes(fixtureId: f.id))
                            }
                        },
                        onCompareLineage: { catA, idA, catB, idB in
                            session.send(.compareLineage(catA: catA, idA: idA, catB: catB, idB: idB))
                        }
                    )

                    // Top-Left: Compact Role & Collapsible Secret-Task Chip
                    if let role = myRole, let me {
                        VStack {
                            HStack(alignment: .top) {
                                compactTaskChip(role: role, me: me)
                                Spacer()
                            }
                            Spacer()
                        }
                        .padding(12)
                    }

                    // Top-Center: Active Viewfinder Aiming Pill
                    if isViewfinderOn {
                        VStack {
                            HStack(spacing: 8) {
                                Text("📸 取景模式：移动鼠标对准，点击拍照 / [Esc] 取消")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundColor(.yellow)
                                Button("取消") {
                                    sceneHolder.scene?.isViewfinderActive = false
                                }
                                .font(.caption2)
                                .buttonStyle(.bordered)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.84))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.yellow, lineWidth: 1.5))
                            .cornerRadius(8)
                            .padding(.top, 12)
                            Spacer()
                        }
                    }

                    // Top-Right: Incoming Blackmail / Pact / Contract Alert Badges + Universal Panels
                    VStack {
                        HStack(alignment: .top) {
                            Spacer()
                            VStack(alignment: .trailing, spacing: 6) {
                                compactIncomingAlerts
                                if showObservedFacts {
                                    observedFactsCard
                                }
                                if showTracePanel {
                                    entityTracePanelCard
                                }
                                if showContractComposer, let me {
                                    contractComposerCard(me: me)
                                }
                            }
                        }
                        Spacer()
                    }
                    .padding(12)

                    // Bottom-Center (Alive): Draggable Icon Pocket Dock + Developing Polaroid Strip
                    if let me, me.status == .alive {
                        VStack {
                            Spacer()
                            HStack(alignment: .bottom, spacing: 10) {
                                draggablePocketDock(viewSize: geo.size)
                                developingPolaroidStrip
                            }
                            .padding(.bottom, 10)
                            .padding(.horizontal, 12)
                        }
                    }

                    // Floating Preview While Dragging Pocket Item onto the Map
                    if let item = draggingPocketItem {
                        VStack(spacing: 2) {
                            Text(item.hasFakeBlood ? "🧪" : (item.tags.contains("bloody") ? "🩸" : "📦"))
                                .font(.title2)
                            Text("松手偷塞/丢出")
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .foregroundColor(.black)
                        }
                        .padding(6)
                        .background(Color.yellow.opacity(0.95))
                        .cornerRadius(6)
                        .shadow(radius: 10)
                        .position(pocketDragLocation)
                        .allowsHitTesting(false)
                    }

                    if let me, me.isSpooked {
                        VStack {
                            Text("👻 啊!! 背后一阵阴风吹过！")
                                .font(.system(.title2, design: .monospaced).bold())
                                .foregroundColor(.white)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 10)
                                .background(Color.purple.opacity(0.85))
                                .cornerRadius(10)
                                .shadow(radius: 16)
                        }
                        .allowsHitTesting(false)
                    }

                    if let lb = snapshot.lastBreath, !lb.triggered {
                        Button {
                            SoundManager.shared.play(.buttonRip, volume: 0.85)
                            session.send(.struggleLastBreath)
                        } label: {
                            VStack(spacing: 6) {
                                Text("🩸 临终反杀！快按 [Space] / [F] 或点击此处！")
                                    .font(.system(.title3, design: .monospaced).bold())
                                    .foregroundColor(.yellow)
                                Text("拼死扯下行凶者的一颗带色衣扣作为铁证！")
                                    .font(.callout.bold())
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 28)
                            .padding(.vertical, 16)
                            .background(Color(red: 0.72, green: 0.06, blue: 0.06).opacity(0.95))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.yellow, lineWidth: 3))
                            .cornerRadius(10)
                            .shadow(radius: 16)
                        }
                        .buttonStyle(.plain)
                    }

                    // Translucent Tactile Mini-Game Overlays (World Keeps Running Behind!)
                    if showTaskMiniGame, let me, let role = myRole, me.status == .alive, !me.objectiveCompleted {
                        let activeTask = me.assignedObjective ?? role.secretObjective
                        let prog = snapshot.activeTaskProgress?.progress ?? 0.0
                        TaskMiniGameOverlay(
                            objective: activeTask,
                            progress: prog,
                            onAdvance: { delta, sloppy in
                                session.send(.advanceTaskProgress(delta: delta, sloppy: sloppy))
                            },
                            onClose: { showTaskMiniGame = false }
                        )
                    } else if let item = smearBloodItem {
                        FakeBloodWorkbenchView(
                            item: item,
                            onFinish: { overApplied in
                                session.send(.smearFakeBlood(itemId: item.id, overApplied: overApplied))
                                smearBloodItem = nil
                            },
                            onCancel: { smearBloodItem = nil }
                        )
                    } else if let card = tamperPolaroidCard {
                        PolaroidTamperTableView(
                            card: card,
                            role: scenario.meta.roles.first(where: { $0.id == card.targetRoleId }),
                            roomNames: scenario.map.rooms.map(\.name),
                            onApply: { fakeRoom, fakeAct, ox, oy, rot in
                                session.send(.tamperPolaroid(
                                    cardId: card.id,
                                    fakeRoomName: fakeRoom,
                                    fakeActLabel: fakeAct,
                                    offsetX: ox,
                                    offsetY: oy,
                                    rotation: rot
                                ))
                                tamperPolaroidCard = nil
                            },
                            onCancel: { tamperPolaroidCard = nil }
                        )
                    } else if let clockFix = activeClockFixture {
                        ClockTamperDialOverlay(
                            fixtureName: clockFix.name,
                            onCommit: {
                                session.send(.tamperClock(fixtureId: clockFix.id))
                                activeClockFixture = nil
                            },
                            onCancel: { activeClockFixture = nil }
                        )
                    } else if let powerFix = activePowerFixture {
                        PowerLeverOverlay(
                            fixtureName: powerFix.name,
                            isBlackout: snapshot.isBlackout,
                            onPull: {
                                session.send(.togglePower(fixtureId: powerFix.id))
                                activePowerFixture = nil
                            },
                            onCancel: { activePowerFixture = nil }
                        )
                    }

                    // Bottom-Right (Dead/Jailed): Ghost Mischief Pill + Half-Truth Fact Plane Sender
                    if let me, me.status != .alive {
                        VStack {
                            Spacer()
                            HStack {
                                Spacer()
                                VStack(alignment: .trailing, spacing: 6) {
                                    if let offer = snapshot.ghostFactOffer {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text("✈️ 半句真话纸条：有人在「\(offer.trueRoomName)」\(offer.verbLabel)")
                                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                                .foregroundColor(.yellow)
                                            HStack(spacing: 4) {
                                                Button("发真话") {
                                                    session.send(.ghostSendFactPlane(factId: offer.factId, useTruth: true, chosenRoomName: offer.trueRoomName, angle: Double.random(in: -Double.pi...Double.pi), power: 0.72))
                                                }
                                                .font(.system(size: 9, weight: .bold))
                                                .buttonStyle(.borderedProminent)
                                                .tint(.green)
                                                ForEach(offer.fakeRoomOptions.prefix(2), id: \.self) { fakeRoom in
                                                    Button("改「\(fakeRoom)」") {
                                                        ghostSelectedRoom = fakeRoom
                                                        session.send(.ghostSendFactPlane(factId: offer.factId, useTruth: false, chosenRoomName: fakeRoom, angle: Double.random(in: -Double.pi...Double.pi), power: 0.76))
                                                    }
                                                    .font(.system(size: 9, weight: .bold))
                                                    .buttonStyle(.borderedProminent)
                                                    .tint(.purple)
                                                }
                                            }
                                        }
                                        .padding(7)
                                        .background(Color.black.opacity(0.84))
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.purple.opacity(0.8), lineWidth: 1.2))
                                        .cornerRadius(8)
                                    }
                                    GhostToyHUDView(
                                        me: me,
                                        carriedItems: myItems,
                                        selectedNoteIndex: $selectedGhostNoteIndex,
                                        onBoo: {
                                            session.send(.ghostBooNearest)
                                        },
                                        onPlaceBet: { kind in
                                            session.send(.placeGhostBet(kind: kind))
                                        },
                                        onVentPass: { itemId in
                                            session.send(.jailVentPass(itemId: itemId))
                                        }
                                    )
                                }
                                .padding(14)
                            }
                        }
                    }
                }
                .coordinateSpace(name: "worldSpace")
            }

            // Bottom Contextual Action Bar
            contextualActionBar
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.8))
        }
        .onChange(of: me?.objectiveCompleted ?? false) { _, done in
            if done { showTaskMiniGame = false }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                SoundManager.shared.startAmbientRainIfNeeded()
            }
        }
        .onChange(of: snapshot.lastBreath != nil) { _, hasLB in
            if hasLB && !hadLastBreath {
                SoundManager.shared.play(.killImpact, volume: 0.9)
            }
            hadLastBreath = hasLB
        }
        .onChange(of: snapshot.activeAnnouncement) { _, text in
            if let text, text.contains("背刺") {
                SoundManager.shared.play(.betrayalSting, volume: 0.85)
            }
        }
        .sheet(item: $blackmailTarget) { target in
            VStack(spacing: 14) {
                Text("💬 私密勒索 \(target.displayName)").font(.headline)
                TextField("写下威胁或交易内容", text: $blackmailText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 340)
                HStack {
                    Button("发送") {
                        session.send(.sendBlackmail(targetPlayerId: target.id, message: blackmailText))
                        blackmailTarget = nil
                    }
                    .buttonStyle(.borderedProminent)
                    Button("取消") { blackmailTarget = nil }
                }
            }
            .padding(24)
        }
        .sheet(item: $leverageDemandCard) { card in
            VStack(spacing: 14) {
                Text("📸 用把柄卡敲诈 \(card.targetPlayerName)").font(.headline)
                Text("[\(card.clockTimeText) \(card.roomName)] \(card.looksSuspiciousBecause)")
                    .font(.caption).foregroundColor(.orange)
                TextField("写下封口条件", text: $leverageDemandText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 360)
                Picker("勒索模式", selection: $leverageDemandSilence) {
                    Text("🎁 索取 1 件物品").tag(false)
                    Text("🤐 封口禁票（本局禁止投我）").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 360)
                if !leverageDemandSilence {
                    Toggle("同时索取对方身上 1 件物品（接受即自动转移并撕卡）", isOn: $leverageDemandItemTransfer)
                        .font(.caption)
                } else {
                    Text("对方接受后将当场撕卡，但本局圆桌投票将被封口、禁止投票抓你！")
                        .font(.caption)
                        .foregroundColor(.orange)
                }
                HStack {
                    Button(leverageDemandSilence ? "发起封口禁票" : "发起勒索") {
                        if leverageDemandSilence {
                            session.send(.demandSilenceWithLeverage(cardId: card.id, demandText: leverageDemandText.isEmpty ? "收下照片，本局开庭不准投我！" : leverageDemandText))
                        } else {
                            session.send(.demandWithLeverage(cardId: card.id, demandText: leverageDemandText, demandItemTransfer: leverageDemandItemTransfer))
                        }
                        leverageDemandCard = nil
                    }
                    .buttonStyle(.borderedProminent).tint(.pink)
                    Button("取消") { leverageDemandCard = nil }
                }
            }
            .padding(24)
        }
        .sheet(isPresented: $showLogPanel) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("📋 实时调试日志").font(.headline)
                    Spacer()
                    Button("刷新") { logLines = GameLogger.shared.recentLines(limit: 150) }
                    Button("在访达打开日志文件") {
                        NSWorkspace.shared.activateFileViewerSelecting([GameLogger.shared.logFileURL])
                    }
                    Button("关闭") { showLogPanel = false }
                }
                Text(GameLogger.shared.logFileURL.path)
                    .font(.caption2)
                    .foregroundColor(.gray)
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(logLines.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(line.contains("[ERROR]") ? .red : (line.contains("[WARN]") ? .orange : .green))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(8)
                .background(Color.black.opacity(0.85))
                .cornerRadius(6)
            }
            .padding(18)
            .frame(minWidth: 740, minHeight: 440)
        }
    }

    // MARK: - Slim Diegetic HUD Components

    @ViewBuilder
    private func compactTaskChip(role: RoleDef, me: PlayerView) -> some View {
        let activeTask = me.assignedObjective ?? role.secretObjective
        let nearTarget: Bool = {
            guard let g = snapshot.taskGuidance, !me.objectiveCompleted else { return false }
            return hypot(g.targetX - me.x, g.targetY - me.y) <= 108
        }()
        let prog = snapshot.activeTaskProgress?.progress ?? 0.0

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(nsImage: PixelArtFactory.makePixelPortraitImage(role: role, expression: me.stains.contains(.clownNose) ? .clown : (me.isKillerRevealed ? .smirk : .normal), isDetective: me.isDetective, size: 48))
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 34, height: 34)
                    .cornerRadius(5)
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(me.isKillerRevealed ? Color.red : Color.yellow.opacity(0.75), lineWidth: 1.5))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text("\(me.isKillerRevealed ? "🔪" : "🎭") \(role.title)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(me.isKillerRevealed ? .red : .white)
                        if me.isDetective {
                            Text("🏅").font(.system(size: 10))
                        }
                        HStack(spacing: 0.5) {
                            ForEach(0..<FactEngine.maxCredibility, id: \.self) { idx in
                                Text(idx < me.credibility ? "★" : "✕")
                                    .font(.system(size: 8.5, weight: .black))
                                    .foregroundColor(idx < me.credibility ? .yellow : .gray.opacity(0.6))
                            }
                        }
                        if me.credibility == 0 {
                            Text("📣破产")
                                .font(.system(size: 8, weight: .black))
                                .foregroundColor(.pink)
                        } else if me.credibility >= FactEngine.maxCredibility {
                            Text("👑金字")
                                .font(.system(size: 8, weight: .black))
                                .foregroundColor(.yellow)
                        }
                        if !me.stains.isEmpty {
                            Text("💧\(me.stains.count)")
                                .font(.system(size: 9, weight: .black))
                                .foregroundColor(.orange)
                        }
                    }
                    Text("\(me.objectiveCompleted ? "✅ " : "📌 ")\(activeTask.title)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundColor(me.objectiveCompleted ? .green : .yellow)
                        .lineLimit(1)
                    if !me.objectiveCompleted && prog > 0.01 {
                        ProgressView(value: min(1.0, prog))
                            .tint(snapshot.activeTaskProgress?.isPausedByWitness == true ? .red : .yellow)
                            .frame(width: 138)
                    }
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.16)) { expandTaskCard.toggle() }
                } label: {
                    Image(systemName: expandTaskCard ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white.opacity(0.75))
                }
                .buttonStyle(.plain)
            }
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.16)) { expandTaskCard.toggle() }
            }

            if nearTarget && me.status == .alive {
                Button("🖐 动手操作") {
                    showTaskMiniGame = true
                }
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .buttonStyle(.borderedProminent)
                .tint(.yellow)
                .foregroundColor(.black)
            }

            if !snapshot.allyBeacons.isEmpty {
                HStack(spacing: 4) {
                    Circle().fill(Color.mint).frame(width: 6, height: 6)
                    Text("盟友红线：\(snapshot.allyBeacons.map { "\($0.playerName)(\($0.roomName))" }.joined(separator: "、"))")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(.mint)
                        .lineLimit(1)
                }
            }

            if expandTaskCard {
                Divider().background(Color.white.opacity(0.2))
                Text(activeTask.description)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.84))
                if let g = snapshot.taskGuidance, !me.objectiveCompleted {
                    Text("🎯 \(g.targetRoomName) · \(g.targetLabel)")
                        .font(.caption2.bold())
                        .foregroundColor(.cyan)
                }
                if !me.stains.isEmpty {
                    Text("破绽：" + me.stains.map(\.displayName).joined(separator: "、"))
                        .font(.caption2.bold())
                        .foregroundColor(.orange)
                }
                if let fakeShoe = me.fakeShoeType, me.fakeFootprintCharge > 0 {
                    Text("👟 假鞋套：\(fakeShoe.displayName)（剩 \(me.fakeFootprintCharge) 步）")
                        .font(.caption2.bold())
                        .foregroundColor(.pink)
                }
                if let bonus = me.bonusObjective {
                    Text("🌟 \(me.bonusCompleted ? "✅" : "🎯") \(bonus.title) (+\(bonus.rewardPoints)分)")
                        .font(.caption2.bold())
                        .foregroundColor(me.bonusCompleted ? .green : .mint)
                }
                if let tip = snapshot.killerSecretTip {
                    Text(tip)
                        .font(.caption2.bold())
                        .foregroundColor(Color(red: 1.0, green: 0.65, blue: 0.65))
                }
                if !snapshot.privateMessages.isEmpty {
                    ForEach(snapshot.privateMessages.suffix(2)) { note in
                        let from = snapshot.players.first(where: { $0.id == note.fromPlayerId })?.displayName ?? "?"
                        Text("💬 \(from): \(note.message)")
                            .font(.caption2)
                            .foregroundColor(.orange)
                    }
                }
            }
        }
        .padding(8)
        .frame(maxWidth: expandTaskCard ? 280 : 230, alignment: .leading)
        .background(Color.black.opacity(0.70))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(nearTarget ? Color.yellow : Color.white.opacity(0.22), lineWidth: nearTarget ? 2 : 1))
        .cornerRadius(10)
    }

    @ViewBuilder
    private var compactIncomingAlerts: some View {
        let pendingIncoming = snapshot.blackmailOffers.filter { $0.toPlayerId == session.localPlayerId && $0.status == "pending" }
        let pendingPacts = snapshot.secretPacts.filter { $0.targetId == session.localPlayerId && $0.status == "pending" }
        let pendingContracts = snapshot.contracts.filter { $0.counterpartyId == session.localPlayerId && $0.status == .proposed }

        VStack(alignment: .trailing, spacing: 6) {
            ForEach(pendingContracts) { contract in
                VStack(alignment: .leading, spacing: 4) {
                    Text("📜 \(contract.proposerName) 抵押契约（\(contract.collateralSummary)）")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.cyan)
                    Text(contract.condition.summary)
                        .font(.system(size: 9.5))
                        .foregroundColor(.yellow)
                    HStack(spacing: 6) {
                        Button("签署生效") {
                            session.send(.respondContract(contractId: contract.id, accept: true))
                        }
                        .font(.caption2.bold())
                        .buttonStyle(.borderedProminent)
                        .tint(.cyan)
                        Button("拒") {
                            session.send(.respondContract(contractId: contract.id, accept: false))
                        }
                        .font(.caption2)
                        .buttonStyle(.bordered)
                    }
                }
                .padding(8)
                .background(Color(red: 0.05, green: 0.12, blue: 0.20).opacity(0.92))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.cyan.opacity(0.8), lineWidth: 1.5))
                .cornerRadius(8)
            }
            ForEach(pendingIncoming) { offer in
                VStack(alignment: .leading, spacing: 4) {
                    Text("🚨 \(offer.fromPlayerName) 敲诈：\(offer.cardSummary)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.red)
                        .lineLimit(2)
                    Text(offer.demandText)
                        .font(.system(size: 9.5))
                        .foregroundColor(.yellow)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        Button("接受撕卡") {
                            session.send(.respondBlackmailOffer(offerId: offer.id, accept: true))
                        }
                        .font(.caption2.bold())
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        Button("硬刚") {
                            session.send(.respondBlackmailOffer(offerId: offer.id, accept: false))
                        }
                        .font(.caption2)
                        .buttonStyle(.bordered)
                    }
                }
                .padding(8)
                .frame(maxWidth: 250, alignment: .leading)
                .background(Color(red: 0.18, green: 0.04, blue: 0.05).opacity(0.90))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.red.opacity(0.85), lineWidth: 1.5))
                .cornerRadius(8)
            }

            ForEach(pendingPacts) { pact in
                VStack(alignment: .leading, spacing: 4) {
                    Text("🤝 \(pact.proposerName) 邀你签血契")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.yellow)
                    HStack(spacing: 6) {
                        Button("签！") {
                            session.send(.respondPact(pactId: pact.id, accept: true))
                        }
                        .font(.caption2.bold())
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                        Button("拒") {
                            session.send(.respondPact(pactId: pact.id, accept: false))
                        }
                        .font(.caption2)
                        .buttonStyle(.bordered)
                    }
                }
                .padding(8)
                .background(Color(red: 0.04, green: 0.14, blue: 0.12).opacity(0.90))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.mint.opacity(0.8), lineWidth: 1.5))
                .cornerRadius(8)
            }

            if pendingIncoming.isEmpty && pendingPacts.isEmpty && pendingContracts.isEmpty, let latest = snapshot.feedMessages.last {
                Text(latest)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundColor(.white.opacity(0.75))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.55))
                    .cornerRadius(6)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var observedFactsCard: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("👁 主观见闻（受距离/遮挡/压力/熵值失真）")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.indigo)
                Spacer()
                Button("×") { showObservedFacts = false }
                    .font(.caption.bold())
                    .buttonStyle(.plain)
                    .foregroundColor(.gray)
            }
            if snapshot.observedFacts.isEmpty {
                Text("暂未察觉到异常动静。")
                    .font(.system(size: 9.5))
                    .foregroundColor(.gray)
            } else {
                ForEach(snapshot.observedFacts.reversed()) { obs in
                    HStack(spacing: 4) {
                        Text(obs.isBlurred ? "🌫" : "👁")
                            .font(.system(size: 10))
                        Text("[\(formatClock(obs.approxClockSec))] \(obs.subjectLabel)在\(obs.roomLabel)\(obs.verbLabel)")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundColor(obs.isBlurred ? .gray : .white)
                            .lineLimit(2)
                        Spacer()
                        Text("\(Int((obs.confidence * 100).rounded()))%")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundColor(obs.confidence >= 0.7 ? .mint : (obs.confidence >= 0.45 ? .yellow : .pink))
                    }
                }
            }
        }
        .frame(width: 286)
        .padding(8)
        .background(Color(red: 0.06, green: 0.07, blue: 0.14).opacity(0.93))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.indigo.opacity(0.75), lineWidth: 1.2))
        .cornerRadius(8)
    }

    @ViewBuilder
    private var entityTracePanelCard: some View {
        let sortedKeys = snapshot.traceSummaryByKey.keys.sorted()
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("🔎 实体残留痕迹")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.pink)
                Spacer()
                Button("×") { showTracePanel = false }
                    .font(.caption.bold())
                    .buttonStyle(.plain)
                    .foregroundColor(.gray)
            }
            ForEach(sortedKeys.prefix(6), id: \.self) { key in
                let parts = key.split(separator: ":", maxSplits: 1).map(String.init)
                let cat = parts.first ?? "entity"
                let eid = parts.count > 1 ? parts[1] : key
                let label = traceDisplayLabel(category: cat, entityId: eid)
                let badges = (snapshot.traceSummaryByKey[key] ?? []).joined(separator: "·")
                HStack(spacing: 4) {
                    Text("\(label)：\(badges)")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer()
                    Button("查验") {
                        session.send(.inspectEntityTraces(category: cat, entityId: eid))
                    }
                    .font(.system(size: 8.5, weight: .bold))
                    .buttonStyle(.bordered)
                    Button("擦净") {
                        session.send(.scrubEntityTraces(category: cat, entityId: eid))
                    }
                    .font(.system(size: 8.5, weight: .bold))
                    .buttonStyle(.bordered)
                }
            }
        }
        .frame(width: 286)
        .padding(8)
        .background(Color(red: 0.14, green: 0.05, blue: 0.08).opacity(0.93))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.pink.opacity(0.75), lineWidth: 1.2))
        .cornerRadius(8)
    }

    private func traceDisplayLabel(category: String, entityId: String) -> String {
        switch category {
        case "player": return snapshot.players.first(where: { $0.id == entityId })?.displayName ?? entityId
        case "item": return snapshot.items.first(where: { $0.id == entityId })?.name ?? entityId
        case "door": return "门(\(entityId))"
        case "container": return scenario.map.containers.first(where: { $0.id == entityId })?.name ?? entityId
        case "fixture": return scenario.map.fixtures.first(where: { $0.id == entityId })?.name ?? entityId
        default: return entityId
        }
    }

    @ViewBuilder
    private func contractComposerCard(me: PlayerView) -> some View {
        let others = snapshot.players.filter { $0.id != me.id && $0.status == .alive }
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("📜 发起抵押契约")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(.cyan)
                Spacer()
                Button("×") { showContractComposer = false }
                    .font(.caption.bold())
                    .buttonStyle(.plain)
                    .foregroundColor(.gray)
            }
            if others.isEmpty {
                Text("暂无可签约对象。")
                    .font(.system(size: 9.5))
                    .foregroundColor(.gray)
            } else {
                HStack(spacing: 4) {
                    Text("对象:").font(.system(size: 9.5)).foregroundColor(.gray)
                    Picker("", selection: $contractCounterpartyId) {
                        ForEach(others) { o in Text(o.displayName).tag(o.id) }
                    }.labelsHidden().frame(maxWidth: 130)
                }
                HStack(spacing: 4) {
                    Text("抵押:").font(.system(size: 9.5)).foregroundColor(.gray)
                    Picker("", selection: $contractStakeItemId) {
                        Text("1★ 信用").tag("")
                        ForEach(myItems) { it in Text(it.name).tag(it.id) }
                    }.labelsHidden().frame(maxWidth: 130)
                }
                HStack(spacing: 4) {
                    Text("承诺:").font(.system(size: 9.5)).foregroundColor(.gray)
                    Picker("", selection: $contractConditionKind) {
                        Text("投票给目标").tag("voteFor")
                        Text("不指控目标").tag("doNotAccuse")
                        Text("不反对目标").tag("doNotObject")
                    }.labelsHidden().frame(maxWidth: 130)
                }
                HStack(spacing: 4) {
                    Text("目标:").font(.system(size: 9.5)).foregroundColor(.gray)
                    Picker("", selection: $contractTargetId) {
                        ForEach(others) { o in Text(o.displayName).tag(o.id) }
                    }.labelsHidden().frame(maxWidth: 130)
                }
                Button("发出契约") {
                    let partner = contractCounterpartyId.isEmpty ? (others.first?.id ?? "") : contractCounterpartyId
                    let target = contractTargetId.isEmpty ? partner : contractTargetId
                    let stake: String? = contractStakeItemId.isEmpty ? nil : contractStakeItemId
                    session.send(.proposeContract(counterpartyId: partner, stakeItemId: stake, conditionKind: contractConditionKind, targetPlayerId: target))
                    showContractComposer = false
                }
                .font(.caption2.bold())
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
            }
        }
        .frame(width: 248)
        .padding(8)
        .background(Color(red: 0.04, green: 0.11, blue: 0.17).opacity(0.95))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.cyan.opacity(0.85), lineWidth: 1.3))
        .cornerRadius(8)
    }

    @ViewBuilder
    private func draggablePocketDock(viewSize: CGSize) -> some View {
        HStack(spacing: 6) {
            if myItems.isEmpty {
                Text("🎒 口袋空")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.55))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
            } else {
                ForEach(myItems) { item in
                    VStack(spacing: 2) {
                        VStack(spacing: 1) {
                            Text(item.hasFakeBlood ? "🧪" : (item.tags.contains("bloody") ? "🩸" : (item.tags.contains("fakeBlood") ? "💦" : "📦")))
                                .font(.system(size: 18))
                            Text(item.name)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(item.hasFakeBlood ? .pink : .white)
                                .lineLimit(1)
                        }
                        .frame(width: 62, height: 42)
                        .background(Color(red: 0.18, green: 0.14, blue: 0.10).opacity(0.92))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(item.hasFakeBlood ? Color.pink : Color.yellow.opacity(0.75), lineWidth: 1.3))
                        .cornerRadius(7)
                        .gesture(
                            DragGesture(coordinateSpace: .named("worldSpace"))
                                .onChanged { val in
                                    draggingPocketItem = item
                                    pocketDragLocation = val.location
                                }
                                .onEnded { val in
                                    if let scene = sceneHolder.scene,
                                       hypot(val.translation.width, val.translation.height) >= 24 {
                                        let pt = scene.convertSwiftUILocationToWorld(val.location, viewSize: viewSize)
                                        session.send(.dragPlantOrDrop(itemId: item.id, worldX: pt.x, worldY: pt.y))
                                    }
                                    draggingPocketItem = nil
                                }
                        )

                        HStack(spacing: 2) {
                            if item.tags.contains("fakeBlood") {
                                Button("摔!") { session.send(.useFakeBlood(itemId: item.id)) }
                                    .font(.system(size: 8, weight: .black))
                                    .buttonStyle(.borderedProminent)
                                    .tint(.red)
                            } else if !item.hasFakeBlood && !item.tags.contains("murderWeapon") && !item.tags.contains("bloody") {
                                Button("🧪抹") { smearBloodItem = item }
                                    .font(.system(size: 8, weight: .bold))
                                    .buttonStyle(.bordered)
                                    .tint(.pink)
                            }
                        }
                    }
                }
            }
        }
        .padding(6)
        .background(Color.black.opacity(0.68))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.20), lineWidth: 1))
        .cornerRadius(10)
    }

    @ViewBuilder
    private var developingPolaroidStrip: some View {
        let myCards = snapshot.leverageCards.filter { $0.holderId == session.localPlayerId && !$0.isTorn }
        if !myCards.isEmpty {
            HStack(spacing: 6) {
                ForEach(myCards.prefix(4)) { card in
                    let tRole = scenario.meta.roles.first(where: { $0.id == card.targetRoleId })
                    let displayRoom = (card.isForged && !card.stickerTorn) ? (card.fakeRoomName ?? card.roomName) : card.roomName
                    let displayAct = (card.isForged && !card.stickerTorn) ? (card.fakeActLabel ?? card.looksSuspiciousBecause) : card.looksSuspiciousBecause
                    let photo = PixelArtFactory.makePolaroidImage(
                        role: tRole,
                        stains: card.targetStains,
                        roomName: displayRoom,
                        clockText: card.clockTimeText,
                        suspiciousAct: displayAct
                    )
                    VStack(spacing: 2) {
                        ZStack(alignment: .topTrailing) {
                            Image(nsImage: photo)
                                .resizable()
                                .frame(width: 44, height: 52)
                                .blur(radius: card.isBlurry ? 1.8 : 0)
                                .cornerRadius(3)
                            if card.isForged && !card.stickerTorn {
                                Text("P")
                                    .font(.system(size: 7.5, weight: .black))
                                    .padding(.horizontal, 3)
                                    .background(Color.pink)
                                    .foregroundColor(.white)
                                    .cornerRadius(2)
                                    .padding(2)
                            } else if card.isBlurry {
                                Text("糊")
                                    .font(.system(size: 7.5, weight: .black))
                                    .padding(.horizontal, 3)
                                    .background(Color.orange)
                                    .foregroundColor(.black)
                                    .cornerRadius(2)
                                    .padding(2)
                            }
                        }
                        HStack(spacing: 2) {
                            Button("勒") { leverageDemandCard = card }
                                .font(.system(size: 8, weight: .bold))
                                .buttonStyle(.borderedProminent)
                                .tint(.pink)
                            Button("P") { tamperPolaroidCard = card }
                                .font(.system(size: 8, weight: .bold))
                                .buttonStyle(.bordered)
                            Button("撕") { session.send(.tearLeverageCard(cardId: card.id)) }
                                .font(.system(size: 8))
                                .buttonStyle(.bordered)
                        }
                    }
                }
            }
            .padding(6)
            .background(Color.black.opacity(0.68))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.pink.opacity(0.45), lineWidth: 1))
            .cornerRadius(10)
        }
    }

    @ViewBuilder
    private var contextualActionBar: some View {
        HStack(spacing: 12) {
            if let me, me.status != .alive {
                Text("👻 灵魂/禁闭按键：")
                    .font(.caption.bold()).foregroundColor(.purple)
                if let f = scenario.map.fixtures.first {
                    keyCap("F", "制造动静(\(f.name))")
                }
                if let fuse = scenario.map.fixtures.first(where: { $0.hasCapability(.powerSwitch) }) {
                    Button("⚡️ 拉电闸停电") { session.send(.togglePower(fixtureId: fuse.id)) }
                        .buttonStyle(.borderedProminent)
                        .tint(.purple)
                }
            } else {
                keyCap("↑↓←→", "移动")
                keyCap("🖱点击", "拾取/开门/拨表拉闸")
                keyCap("🖱拖拽", "擦血/偷塞/拖进火堆")
                Button {
                    sceneHolder.scene?.isViewfinderActive.toggle()
                } label: {
                    keyCap("C", isViewfinderOn ? "退出取景" : "取景抓拍")
                }
                .buttonStyle(.plain)
                keyCap("T", "掷石引开")
                keyCap("Space", "躲藏")
                keyCap("F", "任务/高亮提示")
                keyCap("M", voice.isMicMuted ? "开麦" : "闭麦")
                keyCap("R", "开庭")
                if me?.isKillerRevealed == true || myItems.contains(where: { $0.tags.contains("sharp") || $0.tags.contains("murderWeapon") || $0.kind == "weapon" }) {
                    keyCap("K", "灭口")
                }
                if let me, scenario.map.fixtures.contains(where: { $0.hasCapability(.disguiseStation) && hypot($0.x - me.x, $0.y - me.y) <= 95 }) {
                    keyCap("V", "假鞋套")
                }
                Spacer()
                if let nearOther = snapshot.players.first(where: { $0.id != session.localPlayerId && $0.status == .alive && $0.x >= 0 && hypot($0.x - (me?.x ?? -999), $0.y - (me?.y ?? -999)) <= 92 }) {
                    Button("🤝 血契\(nearOther.displayName)") {
                        session.send(.proposePact(targetPlayerId: nearOther.id))
                    }
                    .font(.caption)
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)
                    Button("💬 勒索\(nearOther.displayName)") {
                        blackmailTarget = nearOther
                    }
                    .font(.caption)
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private func keyCap(_ key: String, _ desc: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(.caption2, design: .monospaced).bold())
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Color.yellow.opacity(0.22))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.yellow.opacity(0.8), lineWidth: 1))
                .foregroundColor(.yellow)
                .cornerRadius(4)
            Text(desc)
                .font(.caption2)
                .foregroundColor(.white.opacity(0.85))
        }
    }

    private func performPrimaryKeyAction() {
        if let lb = snapshot.lastBreath, !lb.triggered {
            SoundManager.shared.play(.buttonRip, volume: 0.85)
            session.send(.struggleLastBreath)
            return
        }
        guard let me else { return }
        if me.status != .alive {
            if let f = scenario.map.fixtures.randomElement() {
                session.send(.ghostHaunt(fixtureId: f.id))
            }
            return
        }
        // 1. Priority: Guided secret victim-linked task (runs with witness-pause stealth timer!)
        if let g = snapshot.taskGuidance, hypot(g.targetX - me.x, g.targetY - me.y) <= 104 {
            showTaskMiniGame = true
            session.send(.startOrResumeTask)
            return
        }
        // 2. No more autopilot F-key pickup/wipe/burn! Spotlight the nearest object so players interact physically with the mouse.
        sceneHolder.scene?.pulseNearestInteractable()
    }

    private func performHideToggle() {
        if let lb = snapshot.lastBreath, !lb.triggered {
            SoundManager.shared.play(.buttonRip, volume: 0.85)
            session.send(.struggleLastBreath)
            return
        }
        guard let me, me.status == .alive else { return }
        if me.isHidden {
            session.send(.toggleHide(containerId: me.hidingInContainerId ?? ""))
            return
        }
        if let c = scenario.map.containers.first(where: { $0.canHidePlayer && hypot($0.x - me.x, $0.y - me.y) <= 84 }) {
            session.send(.toggleHide(containerId: c.id))
        }
    }

    private func performLockDoor() {
        guard let me, me.status == .alive else { return }
        if let d = scenario.map.doors.first(where: { hypot($0.x - me.x, $0.y - me.y) <= 84 }) {
            let locked = snapshot.doors.first(where: { $0.id == d.id })?.isLocked ?? false
            session.send(.toggleDoor(doorId: d.id, lock: !locked))
        }
    }

    private func performPlantPocket() {
        guard let me, me.status == .alive, let item = myItems.first else { return }
        if let other = snapshot.players.first(where: { $0.id != me.id && $0.status == .alive && $0.x >= 0 && hypot($0.x - me.x, $0.y - me.y) <= 84 }) {
            session.send(.plantItemOnPlayer(itemId: item.id, targetPlayerId: other.id))
        }
    }

    private func performKillNearest() {
        guard let me, me.status == .alive else { return }
        if let other = snapshot.players.first(where: { $0.id != me.id && $0.status == .alive && $0.x >= 0 && hypot($0.x - me.x, $0.y - me.y) <= 86 }) {
            session.send(.killPlayer(targetPlayerId: other.id))
        }
    }

    private func performConfrontDemand() {
        guard let me, me.status == .alive,
              let nearOther = snapshot.players.first(where: { $0.id != me.id && $0.status == .alive && $0.x >= 0 && hypot($0.x - me.x, $0.y - me.y) <= 105 }),
              let card = snapshot.leverageCards.first(where: { $0.holderId == me.id && $0.targetPlayerId == nearOther.id && !$0.isTorn }) else {
            return
        }
        session.send(.demandWithLeverage(cardId: card.id, demandText: "交出一件东西，我就把照片撕了！", demandItemTransfer: true))
    }

    private func performConfrontForgive() {
        guard let me, me.status == .alive,
              let nearOther = snapshot.players.first(where: { $0.id != me.id && $0.status == .alive && $0.x >= 0 && hypot($0.x - me.x, $0.y - me.y) <= 105 }),
              let card = snapshot.leverageCards.first(where: { $0.holderId == me.id && $0.targetPlayerId == nearOther.id && !$0.isTorn }) else {
            return
        }
        session.send(.tearLeverageCard(cardId: card.id))
    }

    private func performProposePact() {
        guard let me, me.status == .alive,
              let nearOther = snapshot.players.first(where: { $0.id != me.id && $0.status == .alive && $0.x >= 0 && hypot($0.x - me.x, $0.y - me.y) <= 105 }) else {
            return
        }
        session.send(.proposePact(targetPlayerId: nearOther.id))
    }

    private func performFakeShoeCover() {
        guard let me, me.status == .alive,
              let sr = scenario.map.fixtures.first(where: { $0.hasCapability(.disguiseStation) && hypot($0.x - me.x, $0.y - me.y) <= 95 }) else {
            return
        }
        session.send(.equipFakeShoeCover(fixtureId: sr.id))
    }

    private func formatClock(_ seconds: Double) -> String {
        let baseMinutes = 23 * 60 + 30 + Int(seconds / 60.0)
        let hh = ((baseMinutes / 60) % 24 + 24) % 24
        let mm = ((baseMinutes % 60) + 60) % 60
        return String(format: "%02d:%02d", hh, mm)
    }
}

// MARK: - Act 3: Top-Down Physical Roundtable Canvas

struct RoundtableView: View {
    @ObservedObject var session: GameSessionController
    let snapshot: GameSnapshot
    let scenario: ScenarioPack

    var body: some View {
        RoundtableCanvasView(session: session, snapshot: snapshot, scenario: scenario)
    }
}

// MARK: - Act 4: 20x Speed Replay & Snarky Titles Summary

struct ReplaySummaryView: View {
    @ObservedObject var session: GameSessionController
    let snapshot: GameSnapshot
    let scenario: ScenarioPack
    @State private var currentHighlightText: String = "正在播放 20 倍速山庄名场面快闪…"
    @State private var newspaperImage: NSImage?
    @State private var savedNewspaperURL: URL?
    @State private var showNewspaperSheet: Bool = false

    var body: some View {
        if let replay = snapshot.replay {
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text("🎬 结局：【\(replay.ending.title)】")
                                .font(.system(.title, design: .monospaced).bold())
                                .foregroundColor(.yellow)
                            Text(replay.paceMode.displayName)
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.blue.opacity(0.28))
                                .foregroundColor(.cyan)
                                .cornerRadius(4)
                            Text("\(replay.nightModifier.icon) \(replay.nightModifier.title)")
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.25))
                                .foregroundColor(.orange)
                                .cornerRadius(4)
                        }
                        Text(replay.ending.description)
                            .font(.callout)
                            .foregroundColor(.white.opacity(0.88))
                        if let reward = session.lastArchiveRewardText {
                            Text("🗂 档案室结算：\(reward)")
                                .font(.caption.bold())
                                .foregroundColor(.mint)
                        }
                    }
                    Spacer()
                    Button {
                        let logo = Bundle.main.resourceURL.flatMap { NSImage(contentsOf: $0.appendingPathComponent("logo.png")) }
                        let rendered = NewspaperGenerator.renderFrontPage(replay: replay, scenario: scenario, logoImage: logo)
                        newspaperImage = rendered
                        if let archivedURL = try? NewspaperGenerator.savePNGToArchive(image: rendered, matchId: replay.matchId) {
                            savedNewspaperURL = archivedURL
                            session.attachNewspaperToArchive(path: archivedURL.path, matchId: replay.matchId)
                        } else {
                            savedNewspaperURL = nil
                        }
                        showNewspaperSheet = true
                    } label: {
                        Label("生成复古报纸头版", systemImage: "newspaper.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    Button("返回大厅再来一把") {
                        session.send(.returnToLobby)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                }

                Text("🍿 20× 实况批注：\(currentHighlightText)")
                    .font(.system(.headline, design: .monospaced))
                    .foregroundColor(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(Color.black.opacity(0.6))
                    .cornerRadius(6)

                HStack(spacing: 16) {
                    SpriteKitReplayView(scenario: scenario, replay: replay) { msg in
                        currentHighlightText = msg
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .cornerRadius(8)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("🏆 结算损人称号").font(.system(.headline, design: .monospaced))
                        if replay.titles.isEmpty {
                            Text("本局风平浪静，大家都很矜持").font(.caption).foregroundColor(.gray)
                        } else {
                            ForEach(replay.titles) { award in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("「\(award.title)」· \(award.playerName)")
                                        .font(.system(.callout, design: .monospaced).bold())
                                        .foregroundColor(.yellow)
                                    Text(award.description).font(.caption2).foregroundColor(.gray)
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.white.opacity(0.06))
                                .cornerRadius(6)
                            }
                        }

                        Divider()
                        Text("🔪 本局真凶：" + replay.killerPlayerIds.compactMap { kid in
                            snapshot.players.first(where: { $0.id == kid })?.displayName
                        }.joined(separator: "、"))
                            .font(.callout.bold())
                            .foregroundColor(.red)

                        if !replay.truthChain.isEmpty {
                            Divider()
                            Text("🧵 真相事实链回放").font(.caption.bold()).foregroundColor(.cyan)
                            ScrollView {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(replay.truthChain) { step in
                                        HStack(alignment: .top, spacing: 5) {
                                            Text(step.timeText)
                                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                                .foregroundColor(.gray)
                                                .frame(width: 34, alignment: .leading)
                                            Text("\(step.emoji) \(step.summary)")
                                                .font(.caption2.bold())
                                                .foregroundColor(step.isContradiction ? .pink : .white)
                                        }
                                    }
                                }
                            }
                            .frame(maxHeight: 115)
                        }

                        if !replay.causalSummary.isEmpty {
                            Divider()
                            Text("🧭 系统因果复盘").font(.caption.bold()).foregroundColor(.mint)
                            VStack(alignment: .leading, spacing: 3) {
                                ForEach(replay.causalSummary, id: \.self) { note in
                                    Text(note)
                                        .font(.caption2.bold())
                                        .foregroundColor(.white.opacity(0.92))
                                }
                            }
                        }

                        if !replay.policeCharges.isEmpty {
                            Divider()
                            Text("🚔 天亮警方双线清算单").font(.caption.bold()).foregroundColor(.red)
                            ScrollView {
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(replay.policeCharges) { rec in
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack {
                                                Text("\(rec.playerName)（\(rec.roleName)）")
                                                    .font(.caption2.bold())
                                                Spacer()
                                                Text("\(rec.personalScore)分")
                                                    .font(.caption2.bold())
                                                    .foregroundColor(.yellow)
                                                Text(rec.verdictTitle)
                                                    .font(.caption2.bold())
                                                    .foregroundColor(rec.personalVictory ? .green : (rec.arrested ? .red : .orange))
                                            }
                                            ForEach(rec.charges, id: \.self) { ch in
                                                Text("• \(ch)")
                                                    .font(.caption2)
                                                    .foregroundColor(.gray)
                                            }
                                        }
                                        .padding(6)
                                        .background((rec.arrested ? Color.red : Color.green).opacity(0.12))
                                        .cornerRadius(5)
                                    }
                                }
                            }
                            .frame(maxHeight: 190)
                        }

                        if !replay.revealedObjectives.isEmpty {
                            Divider()
                            Text("🕵️ 全员秘密任务大揭秘").font(.caption.bold()).foregroundColor(.orange)
                            ScrollView {
                                VStack(alignment: .leading, spacing: 5) {
                                    ForEach(replay.revealedObjectives) { entry in
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text("\(entry.completed ? "✅" : "⬜️") \(entry.playerName)：\(entry.taskTitle)")
                                                .font(.caption2.bold())
                                                .foregroundColor(entry.completed ? .green : .white)
                                            Text("背锅原因：\(entry.looksSuspiciousBecause)")
                                                .font(.caption2)
                                                .foregroundColor(.gray)
                                        }
                                    }
                                }
                            }
                            .frame(maxHeight: 160)
                        }

                        Spacer()
                    }
                    .frame(width: 280)
                    .padding(12)
                    .background(Color.black.opacity(0.45))
                    .cornerRadius(8)
                }
            }
            .padding(20)
            .sheet(isPresented: $showNewspaperSheet) {
                VStack(spacing: 12) {
                    HStack {
                        Text("📰 1928 复古号外头版（可直接发群/发抖音）")
                            .font(.headline)
                        Spacer()
                        if let img = newspaperImage {
                            Button("保存 PNG 到桌面") {
                                if let url = try? NewspaperGenerator.savePNGToDesktop(image: img, scenarioId: scenario.id) {
                                    savedNewspaperURL = url
                                    NSWorkspace.shared.activateFileViewerSelecting([url])
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.orange)
                        }
                        Button("关闭") { showNewspaperSheet = false }
                    }
                    if let url = savedNewspaperURL {
                        Text("✅ 已保存：\(url.path)").font(.caption).foregroundColor(.green)
                    }
                    if let img = newspaperImage {
                        ScrollView {
                            Image(nsImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxWidth: 640)
                                .cornerRadius(6)
                                .shadow(radius: 10)
                        }
                    }
                }
                .padding(18)
                .frame(minWidth: 720, minHeight: 620)
            }
        } else {
            Text("正在生成快闪回放…")
        }
    }
}

// MARK: - Tactile Fixture Mini-Games (Direct Drag, Zero Key Autopilot!)

private struct ClockTamperDialOverlay: View {
    let fixtureName: String
    let onCommit: () -> Void
    let onCancel: () -> Void

    @State private var handAngleDeg: Double = 0
    @State private var totalTurnDeg: Double = 0
    @State private var prevAngleDeg: Double? = nil

    private var progress: Double { min(1.0, totalTurnDeg / 180.0) }

    var body: some View {
        VStack(spacing: 10) {
            Text("🕰 按住拨动指针拨乱时间（\(fixtureName)）")
                .font(.system(.callout, design: .monospaced).bold())
                .foregroundColor(.yellow)
            ZStack {
                Circle()
                    .fill(Color(red: 0.14, green: 0.11, blue: 0.08))
                    .frame(width: 152, height: 152)
                    .overlay(Circle().stroke(Color.yellow.opacity(0.85), lineWidth: 4))
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Color.orange, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 164, height: 164)
                ForEach(0..<12, id: \.self) { i in
                    Rectangle()
                        .fill(Color.yellow.opacity(0.6))
                        .frame(width: 2, height: i % 3 == 0 ? 10 : 5)
                        .offset(y: -64)
                        .rotationEffect(.degrees(Double(i) * 30))
                }
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.yellow)
                    .frame(width: 5, height: 52)
                    .offset(y: -24)
                    .rotationEffect(.degrees(handAngleDeg))
                Circle().fill(Color.orange).frame(width: 14, height: 14)
            }
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { val in
                        let cx: Double = 76
                        let cy: Double = 76
                        let ang = atan2(val.location.y - cy, val.location.x - cx) * 180.0 / .pi + 90.0
                        if let prev = prevAngleDeg {
                            var diff = abs(ang - prev)
                            if diff > 180 { diff = 360 - diff }
                            totalTurnDeg += diff
                        }
                        prevAngleDeg = ang
                        handAngleDeg = ang
                    }
                    .onEnded { _ in
                        prevAngleDeg = nil
                        if totalTurnDeg >= 180 {
                            SoundManager.shared.play(.click, volume: 0.9)
                            onCommit()
                        }
                    }
            )
            Text(progress >= 1 ? "松手完成篡改！" : "绕表盘转动 \(Int(progress * 100))%")
                .font(.caption2.bold())
                .foregroundColor(progress >= 1 ? .green : .white.opacity(0.8))
            Button("取消", action: onCancel)
                .font(.caption2)
                .buttonStyle(.bordered)
        }
        .padding(16)
        .background(Color.black.opacity(0.90))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.yellow, lineWidth: 2))
        .cornerRadius(12)
        .shadow(radius: 18)
    }
}

private struct PowerLeverOverlay: View {
    let fixtureName: String
    let isBlackout: Bool
    let onPull: () -> Void
    let onCancel: () -> Void

    @State private var leverY: CGFloat = 0

    var body: some View {
        VStack(spacing: 10) {
            Text(isBlackout ? "⚡️ 把电闸往上推恢复供电" : "⚡️ 把电闸往下猛拉切断照明")
                .font(.system(.callout, design: .monospaced).bold())
                .foregroundColor(.yellow)
            Text(fixtureName)
                .font(.caption2)
                .foregroundColor(.gray)
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(red: 0.14, green: 0.16, blue: 0.20))
                    .frame(width: 96, height: 150)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.gray, lineWidth: 2))
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.black.opacity(0.75))
                    .frame(width: 14, height: 112)
                RoundedRectangle(cornerRadius: 6)
                    .fill(isBlackout ? Color.green : Color.red)
                    .frame(width: 64, height: 24)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.85), lineWidth: 1.5))
                    .offset(y: (isBlackout ? 38 : -38) + leverY)
                    .gesture(
                        DragGesture()
                            .onChanged { val in
                                if isBlackout {
                                    leverY = max(-76, min(0, val.translation.height))
                                } else {
                                    leverY = max(0, min(76, val.translation.height))
                                }
                            }
                            .onEnded { _ in
                                if abs(leverY) >= 56 {
                                    SoundManager.shared.play(.doorRattle, volume: 0.92)
                                    onPull()
                                } else {
                                    withAnimation(.spring()) { leverY = 0 }
                                }
                            }
                    )
            }
            Button("取消", action: onCancel)
                .font(.caption2)
                .buttonStyle(.bordered)
        }
        .padding(16)
        .background(Color.black.opacity(0.90))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.orange, lineWidth: 2))
        .cornerRadius(12)
        .shadow(radius: 18)
    }
}
