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
        let ok = window?.makeFirstResponder(self) ?? false
        GameLogger.shared.debug("FOCUS", "FocusableSKView viewDidMoveToWindow makeFirstResponder=\(ok)")
    }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        super.mouseDown(with: event)
    }
}

struct SpriteKitWorldView: NSViewRepresentable {
    let scenario: ScenarioPack
    let snapshot: GameSnapshot
    let localPlayerId: String?
    let speakingPlayerIds: Set<String>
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
    let onConfrontDemand: () -> Void
    let onConfrontForgive: () -> Void
    let onProposePact: () -> Void

    func makeNSView(context: Context) -> FocusableSKView {
        let view = FocusableSKView()
        let scene = WorldScene(scenario: scenario, size: CGSize(width: 960, height: 640))
        bind(scene)
        view.presentScene(scene)
        view.ignoresSiblingOrder = true
        context.coordinator.scene = scene
        return view
    }

    func updateNSView(_ nsView: FocusableSKView, context: Context) {
        if let scene = context.coordinator.scene {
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
        scene.onConfrontDemand = onConfrontDemand
        scene.onConfrontForgive = onConfrontForgive
        scene.onProposePact = onProposePact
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

            HStack(spacing: 0) {
                // Left Panel: Identity, Secret Objective, Pocket, Private Notes
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if let role = myRole, let me {
                            HStack(spacing: 10) {
                                Image(nsImage: PixelArtFactory.makePixelPortraitImage(role: role, expression: me.stains.contains(.clownNose) ? .clown : (me.isKillerRevealed ? .smirk : .normal), isDetective: me.isDetective, size: 64))
                                    .interpolation(.none)
                                    .resizable()
                                    .frame(width: 56, height: 56)
                                    .cornerRadius(6)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(role.title) · \(role.name)")
                                        .font(.system(.callout, design: .monospaced).bold())
                                    Text(me.isKillerRevealed ? "🔪 你的阵营：真凶" : "🎭 你的阵营：怀鬼宾客")
                                        .font(.caption.bold())
                                        .foregroundColor(me.isKillerRevealed ? .red : .green)
                                    if me.isDetective {
                                        Text("🏅 主查侦探（有搜身权）")
                                            .font(.caption).foregroundColor(.yellow)
                                    }
                                }
                            }

                            if !me.stains.isEmpty {
                                Text("身上破绽：" + me.stains.map(\.displayName).joined(separator: "、"))
                                    .font(.caption)
                                    .foregroundColor(.orange)
                            }

                            let activeTask = me.assignedObjective ?? role.secretObjective
                            GroupBox("本局随机秘密任务（与死者有关）") {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(activeTask.title)
                                        .font(.system(.caption, design: .monospaced).bold())
                                        .foregroundColor(me.objectiveCompleted ? .green : .yellow)
                                    Text(activeTask.description)
                                        .font(.caption2)
                                        .foregroundColor(.gray)
                                    if let g = snapshot.taskGuidance, !me.objectiveCompleted {
                                        HStack(spacing: 4) {
                                            Text("🎯 前往：\(g.targetRoomName) · \(g.targetLabel)")
                                                .font(.caption2.bold())
                                                .foregroundColor(.cyan)
                                        }
                                        Text(g.actionHint)
                                            .font(.caption2.bold())
                                            .foregroundColor(.yellow)
                                    }
                                    if let prog = snapshot.activeTaskProgress, !me.objectiveCompleted, (prog.isActivelyChanneling || prog.progress > 0.01) {
                                        ProgressView(value: prog.progress)
                                            .tint(prog.isPausedByWitness ? .red : .yellow)
                                        if prog.isPausedByWitness {
                                            Text("⏸ 有人进入视线！任务已暂停，等无人时自动继续！")
                                                .font(.caption2.bold())
                                                .foregroundColor(.red)
                                        } else if prog.isActivelyChanneling {
                                            Text("悄悄执行中 \(Int(prog.progress * 100))%（按 Esc 假装路过）")
                                                .font(.caption2)
                                                .foregroundColor(.yellow)
                                        } else {
                                            Text("进度已保留 \(Int(prog.progress * 100))%，返回按 [F] 继续")
                                                .font(.caption2)
                                                .foregroundColor(.gray)
                                        }
                                    }
                                    if let sus = activeTask.looksSuspiciousBecause {
                                        Text("⚠️ 风险：\(sus)")
                                            .font(.caption2)
                                            .foregroundColor(.orange)
                                    }
                                    if me.objectiveCompleted {
                                        Text("✅ 已完成！(+\(activeTask.rewardPoints)分)").font(.caption2.bold()).foregroundColor(.green)
                                    }
                                }
                            }
                            if let bonus = me.bonusObjective {
                                GroupBox("🌟 本局动态悬赏") {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("\(me.bonusCompleted ? "✅" : "🎯") \(bonus.title) (+\(bonus.rewardPoints)分)")
                                            .font(.caption.bold())
                                            .foregroundColor(me.bonusCompleted ? .green : .mint)
                                        Text(bonus.description)
                                            .font(.caption2)
                                            .foregroundColor(.gray)
                                    }
                                }
                            }
                        }

                        if let tip = snapshot.killerSecretTip {
                            Text(tip)
                                .font(.caption2.bold())
                                .padding(8)
                                .background(Color.red.opacity(0.25))
                                .cornerRadius(6)
                        }

                        GroupBox("我的口袋（\(myItems.count)）") {
                            if myItems.isEmpty {
                                Text("空空如也").font(.caption).foregroundColor(.gray)
                            } else {
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(myItems) { item in
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("• \(item.name)").font(.caption.bold())
                                            Text(item.description)
                                                .font(.caption2).foregroundColor(.gray)
                                            HStack(spacing: 4) {
                                                Button("丢弃") { session.send(.dropItem(itemId: item.id)) }
                                                    .font(.caption2)
                                                if item.tags.contains("fakeBlood") {
                                                    Button("摔假血!") { session.send(.useFakeBlood(itemId: item.id)) }
                                                        .font(.caption2).tint(.red)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        let pendingIncoming = snapshot.blackmailOffers.filter { $0.toPlayerId == session.localPlayerId && $0.status == "pending" }
                        if !pendingIncoming.isEmpty {
                            GroupBox("🚨 有人用把柄敲诈你！") {
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(pendingIncoming) { offer in
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text("\(offer.fromPlayerName) 抓住你：\(offer.cardSummary)")
                                                .font(.caption2.bold()).foregroundColor(.red)
                                            Text("要求：\(offer.demandText)\(offer.demandSilence ? "（🤐 封口禁票：接受后本局不准投对方）" : (offer.demandItemTransfer ? "（将交出1件物品）" : ""))")
                                                .font(.caption2).foregroundColor(.yellow)
                                            HStack(spacing: 6) {
                                                Button("接受并让对方撕卡") {
                                                    session.send(.respondBlackmailOffer(offerId: offer.id, accept: true))
                                                }
                                                .font(.caption2).buttonStyle(.borderedProminent).tint(.orange)
                                                Button("硬刚拒绝") {
                                                    session.send(.respondBlackmailOffer(offerId: offer.id, accept: false))
                                                }
                                                .font(.caption2).buttonStyle(.bordered)
                                            }
                                        }
                                        .padding(6)
                                        .background(Color.red.opacity(0.18))
                                        .cornerRadius(6)
                                    }
                                }
                            }
                        }

                        let myCards = snapshot.leverageCards.filter { $0.holderId == session.localPlayerId && !$0.isTorn }
                        if !myCards.isEmpty {
                            GroupBox("📸 拍立得抓拍（\(myCards.count)）") {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(myCards) { card in
                                            let tRole = scenario.meta.roles.first(where: { $0.id == card.targetRoleId })
                                            let photo = PixelArtFactory.makePolaroidImage(
                                                role: tRole,
                                                stains: card.targetStains,
                                                roomName: card.roomName,
                                                clockText: card.clockTimeText,
                                                suspiciousAct: card.looksSuspiciousBecause
                                            )
                                            VStack(spacing: 4) {
                                                Image(nsImage: photo)
                                                    .resizable()
                                                    .aspectRatio(contentMode: .fit)
                                                    .frame(width: 96, height: 112)
                                                    .cornerRadius(4)
                                                    .shadow(radius: 3)
                                                HStack(spacing: 4) {
                                                    Button("敲诈") { leverageDemandCard = card }
                                                        .font(.caption2).buttonStyle(.borderedProminent).tint(.pink)
                                                    Button("撕掉") { session.send(.tearLeverageCard(cardId: card.id)) }
                                                        .font(.caption2).buttonStyle(.bordered)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        let pendingPacts = snapshot.secretPacts.filter { $0.targetId == session.localPlayerId && $0.status == "pending" }
                        if !pendingPacts.isEmpty {
                            GroupBox("🤝 封口血契邀请") {
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(pendingPacts) { pact in
                                        Text("\(pact.proposerName) 邀你结成秘密同盟（守约+30分且免1项轻罪）")
                                            .font(.caption2.bold()).foregroundColor(.yellow)
                                        HStack(spacing: 6) {
                                            Button("签血契！") { session.send(.respondPact(pactId: pact.id, accept: true)) }
                                                .font(.caption2).buttonStyle(.borderedProminent).tint(.green)
                                            Button("拒绝") { session.send(.respondPact(pactId: pact.id, accept: false)) }
                                                .font(.caption2).buttonStyle(.bordered)
                                        }
                                    }
                                }
                            }
                        }

                        if !snapshot.allyBeacons.isEmpty {
                            GroupBox("📡 盟友雷达（无视黑雾）") {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(snapshot.allyBeacons) { beacon in
                                        Text("• \(beacon.playerName) · \(beacon.roomName)\(beacon.isPanicking ? " ⚠️ 心慌!" : "")")
                                            .font(.caption2.bold())
                                            .foregroundColor(beacon.isPanicking ? .orange : .mint)
                                    }
                                }
                            }
                        }

                        let activePacts = snapshot.secretPacts.filter { $0.status == "active" }
                        if !activePacts.isEmpty {
                            GroupBox("🤝 生效中的塑料同盟") {
                                ForEach(activePacts) { pact in
                                    let ally = (pact.proposerId == session.localPlayerId) ? pact.targetName : pact.proposerName
                                    Text("• 盟友：\(ally)（圆桌投他=当场背刺抢分！）")
                                        .font(.caption2.bold()).foregroundColor(.cyan)
                                }
                            }
                        }

                        if !snapshot.privateMessages.isEmpty {
                            GroupBox("私密勒索消息") {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(snapshot.privateMessages.suffix(4)) { note in
                                        let from = snapshot.players.first(where: { $0.id == note.fromPlayerId })?.displayName ?? "?"
                                        Text("\(from): \(note.message)").font(.caption2).foregroundColor(.orange)
                                    }
                                }
                            }
                        }

                        GroupBox("山庄动态") {
                            VStack(alignment: .leading, spacing: 3) {
                                ForEach(snapshot.feedMessages.suffix(6), id: \.self) { msg in
                                    Text(msg).font(.caption2).foregroundColor(.gray)
                                }
                            }
                        }
                    }
                    .padding(10)
                }
                    .frame(width: 242)
                    .background(Color.black.opacity(0.45))

                // Main Pixel World Canvas
                ZStack {
                    SpriteKitWorldView(
                        scenario: scenario,
                        snapshot: snapshot,
                        localPlayerId: session.localPlayerId,
                        speakingPlayerIds: voice.speakingPlayerIds,
                        onMove: { dx, dy in session.send(.move(dx: dx, dy: dy)) },
                        onPrimaryAction: performPrimaryKeyAction,
                        onHideToggle: performHideToggle,
                        onLockDoor: performLockDoor,
                        onWipeSelf: { session.send(.wipeSelfBlood) },
                        onPlantPocket: performPlantPocket,
                        onKillNearest: performKillNearest,
                        onRingBell: { session.send(.ringBell) },
                        onCancelTask: { session.send(.cancelTask) },
                        onToggleMic: { voice.toggleMic() },
                        onSnapPhoto: { session.send(.snapPhoto(targetPlayerId: nil)) },
                        onConfrontDemand: performConfrontDemand,
                        onConfrontForgive: performConfrontForgive,
                        onProposePact: performProposePact
                    )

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
                }
            }

            // Bottom Contextual Action Bar
            contextualActionBar
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.8))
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

    @ViewBuilder
    private var contextualActionBar: some View {
        HStack(spacing: 12) {
            if let me, me.status != .alive {
                Text("👻 灵魂/禁闭按键：")
                    .font(.caption.bold()).foregroundColor(.purple)
                if let f = scenario.map.fixtures.first {
                    keyCap("F", "制造动静(\(f.name))")
                }
                if let fuse = scenario.map.fixtures.first(where: { $0.kind == "fusebox" }) {
                    Button("⚡️ 拉电闸停电") { session.send(.togglePower(fixtureId: fuse.id)) }
                        .buttonStyle(.borderedProminent)
                        .tint(.purple)
                }
            } else {
                keyCap("↑↓←→", "移动")
                keyCap("F", "连按做任务·交互")
                keyCap("C", "抓拍")
                keyCap("1/2/3", "勒索/放过/血契")
                keyCap("Space", "躲藏")
                keyCap("G", "偷塞")
                keyCap("Q", "擦血")
                keyCap("M", voice.isMicMuted ? "开麦" : "闭麦")
                keyCap("R", "开庭")
                if me?.isKillerRevealed == true || myItems.contains(where: { $0.tags.contains("sharp") || $0.tags.contains("murderWeapon") || $0.kind == "weapon" }) {
                    keyCap("K", "灭口")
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
            session.send(.startOrResumeTask)
            return
        }
        // 2. Otherwise smart context interaction with nearby entity (no mouse click!)
        if let item = snapshot.items.first(where: {
            if case .floor(_, let ix, let iy) = $0.location { return hypot(ix - me.x, iy - me.y) <= 84 }
            return false
        }) {
            session.send(.pickupItem(itemId: item.id))
        } else if let d = snapshot.decals.first(where: { hypot($0.x - me.x, $0.y - me.y) <= 84 }) {
            session.send(.wipeDecal(decalId: d.id))
        } else if let c = scenario.map.containers.first(where: { hypot($0.x - me.x, $0.y - me.y) <= 84 }),
                  let cItem = snapshot.items.first(where: { $0.location == .container(containerId: c.id) }) {
            session.send(.takeItemFromContainer(itemId: cItem.id, containerId: c.id))
        } else if let f = scenario.map.fixtures.first(where: { hypot($0.x - me.x, $0.y - me.y) <= 84 }) {
            switch f.kind {
            case "clock": session.send(.tamperClock(fixtureId: f.id))
            case "fusebox": session.send(.togglePower(fixtureId: f.id))
            case "shoeRack": session.send(.swapShoes(fixtureId: f.id))
            case "bell": session.send(.ringBell)
            case "fireplace":
                if let burnable = myItems.first(where: { $0.tags.contains("flammable") }) ?? myItems.first {
                    session.send(.burnItem(itemId: burnable.id, fixtureId: f.id))
                }
            case "objectiveDesk":
                if let item = myItems.first {
                    session.send(.deliverItem(itemId: item.id, fixtureId: f.id))
                }
            default: break
            }
        }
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

    private func formatClock(_ seconds: Double) -> String {
        let baseMinutes = 23 * 60 + 30 + Int(seconds / 60.0)
        let hh = ((baseMinutes / 60) % 24 + 24) % 24
        let mm = ((baseMinutes % 60) + 60) % 60
        return String(format: "%02d:%02d", hh, mm)
    }
}

// MARK: - Act 3: Ace Attorney-Style Pixel Portrait Roundtable

struct RoundtableView: View {
    @ObservedObject var session: GameSessionController
    @ObservedObject private var voice: VoiceChatManager
    @ObservedObject private var sound = SoundManager.shared
    let snapshot: GameSnapshot
    let scenario: ScenarioPack
    @State private var selectedSuspectId: String?
    @State private var selectedItemId: String?
    @State private var customSlogan: String = "看这件铁证！"
    @State private var slamShake: CGFloat = 0
    @State private var lastSeenObjectionSeq: Int = 0
    @State private var showObjectionFlash: Bool = false
    @State private var lastSeenBetrayalSeq: Int = 0
    @State private var showBetrayalFlash: Bool = false

    init(session: GameSessionController, snapshot: GameSnapshot, scenario: ScenarioPack) {
        self.session = session
        self.voice = session.voice
        self.snapshot = snapshot
        self.scenario = scenario
    }

    private var me: PlayerView? {
        snapshot.players.first(where: { $0.id == session.localPlayerId })
    }

    private var presentableItems: [EvidenceItem] {
        snapshot.items.filter { $0.location == .player(playerId: session.localPlayerId ?? "") || $0.isEvidenceRevealed }
    }

    private var courtPeople: [CourtPerson] {
        snapshot.players.map { CourtPerson(player: $0) }
    }

    private func briefing(for item: EvidenceItem) -> EvidenceBriefing {
        EvidenceRelations.briefing(item: item, scenario: scenario, people: courtPeople)
    }

    var body: some View {
        VStack(spacing: 16) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(snapshot.roundtable?.isFinalVote == true ? "⚖️ 黎明终极圆桌庭审" : "🔔 客厅圆桌对质")
                        .font(.system(.title2, design: .monospaced).bold())
                        .foregroundColor(.yellow)
                    Text("席上写的是角色，不是昵称。证物会写明咬住谁；对不上的指控几乎不加嫌疑。")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.72))
                }
                Spacer()
                if me?.status != .alive {
                    Text("🔇 你已出局/禁闭，活人听不见你的发言")
                        .font(.caption.bold())
                        .foregroundColor(.purple)
                }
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
                    Label(voice.isMicMuted ? "圆桌闭麦中" : "圆桌全员开麦",
                          systemImage: voice.isMicMuted ? "mic.slash.fill" : "mic.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(voice.isMicMuted ? .gray : .green)
                Text("⏱ 剩余 \(Int(snapshot.remainingPhaseTime)) 秒")
                    .font(.system(.title3, design: .monospaced).bold())
                    .foregroundColor(.red)
            }

            if let banner = snapshot.roundtable?.searchBannerText {
                Text(banner)
                    .font(.system(.headline, design: .monospaced))
                    .foregroundColor(.white)
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(Color.orange.opacity(0.45))
                    .cornerRadius(8)
            }

            if let objBanner = snapshot.roundtable?.lastObjectionBanner {
                Text(objBanner)
                    .font(.system(.callout, design: .monospaced).bold())
                    .foregroundColor(.yellow)
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .background(Color(red: 0.65, green: 0.12, blue: 0.10).opacity(0.92))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.yellow, lineWidth: 2))
                    .cornerRadius(6)
            }

            if let betrayalBanner = snapshot.roundtable?.betrayalBanner {
                Text(betrayalBanner)
                    .font(.system(.callout, design: .monospaced).bold())
                    .foregroundColor(.white)
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .background(Color(red: 0.52, green: 0.05, blue: 0.25).opacity(0.95))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.pink, lineWidth: 2))
                    .cornerRadius(6)
            }

            // Pixel Portraits Grid with Live Suspicion Pressure Bars
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(snapshot.players) { p in
                    suspectCard(for: p)
                }
            }

            if !presentableItems.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("证物和人的关系")
                        .font(.system(.caption, design: .monospaced).bold())
                        .foregroundColor(Color(red: 0.96, green: 0.84, blue: 0.45))
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(presentableItems) { item in
                                let note = briefing(for: item)
                                Button {
                                    selectedItemId = item.id
                                    if note.strongPlayerIds.count == 1 {
                                        selectedSuspectId = note.strongPlayerIds[0]
                                    }
                                } label: {
                                    Text(note.headline)
                                        .font(.caption)
                                        .foregroundColor(.white)
                                        .multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                                .padding(8)
                                .background(selectedItemId == item.id ? Color.yellow.opacity(0.16) : Color.white.opacity(0.05))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(selectedItemId == item.id ? Color.yellow : Color.white.opacity(0.08), lineWidth: 1))
                                .cornerRadius(6)
                            }
                        }
                    }
                    .frame(maxHeight: 132)
                }
            }

            // Evidence Slam Bar
            if me?.status == .alive {
                HStack(spacing: 12) {
                    Picker("物证", selection: $selectedItemId) {
                        Text("选择证物…").tag(String?.none)
                        ForEach(presentableItems) { item in
                            let who = briefing(for: item).strongPlayerIds.compactMap { pid in
                                courtPeople.first(where: { $0.id == pid }).map { EvidenceRelations.label($0, scenario: scenario) }
                            }.first
                            Text(who.map { "\(item.name) → \($0)" } ?? item.name).tag(Optional(item.id))
                        }
                    }
                    .frame(width: 280)

                    TextField("拍桌台词", text: $customSlogan)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 210)

                    Button(slamTitle) {
                        guard let iid = selectedItemId ?? presentableItems.first?.id else { return }
                        SoundManager.shared.play(.deskSlam, volume: 0.9)
                        session.send(.presentEvidence(itemId: iid, targetPlayerId: selectedSuspectId, slogan: customSlogan))
                        withAnimation(.spring(response: 0.12, dampingFraction: 0.25)) {
                            slamShake = 14
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { slamShake = 0 }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(slamBites ? .yellow : .gray)
                    .foregroundColor(.black)

                    if me?.isDetective == true, snapshot.roundtable?.detectiveSearchUsed == false, let tid = selectedSuspectId {
                        Button("🔍 豪赌搜身") {
                            session.send(.detectiveSearch(targetPlayerId: tid))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.purple)
                    }

                    Button("弹劾侦探") {
                        session.send(.voteImpeachDetective)
                    }
                    .buttonStyle(.bordered)

                    Button("弃票") {
                        session.send(.castVote(targetPlayerId: "skip"))
                    }
                    .buttonStyle(.bordered)
                }
                .padding(10)
                .background(Color.black.opacity(0.45))
                .cornerRadius(8)

                if let item = selectedPresentableItem {
                    let note = briefing(for: item)
                    let target = selectedSuspectId.flatMap { tid in courtPeople.first(where: { $0.id == tid }) }
                    let fit = EvidenceRelations.accusationFit(
                        itemName: item.name,
                        targetLabel: target.map { EvidenceRelations.label($0, scenario: scenario) },
                        bestStrength: target.map { note.bestStrength(for: $0.id) } ?? 0,
                        strongLabels: note.strongPlayerIds.compactMap { pid in
                            courtPeople.first(where: { $0.id == pid }).map { EvidenceRelations.label($0, scenario: scenario) }
                        }
                    )
                    Text(fit)
                        .font(.caption.bold())
                        .foregroundColor(slamBites ? .green : .orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            // My Caught-Red-Handed Polaroid Photos
            let myLeverageCards = snapshot.leverageCards.filter { $0.holderId == session.localPlayerId && !$0.isTorn }
            if !myLeverageCards.isEmpty && me?.status == .alive {
                HStack(spacing: 10) {
                    Text("📸 甩出抓拍照片：").font(.caption.bold()).foregroundColor(.orange)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(myLeverageCards) { card in
                                let tRole = scenario.meta.roles.first(where: { $0.id == card.targetRoleId })
                                let photo = PixelArtFactory.makePolaroidImage(
                                    role: tRole,
                                    stains: card.targetStains,
                                    roomName: card.roomName,
                                    clockText: card.clockTimeText,
                                    suspiciousAct: card.looksSuspiciousBecause
                                )
                                Button {
                                    SoundManager.shared.play(.deskSlam, volume: 0.9)
                                    session.send(.presentLeverageCard(cardId: card.id, slogan: "看我拍到的铁证！"))
                                    withAnimation(.spring(response: 0.12, dampingFraction: 0.25)) { slamShake = 14 }
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { slamShake = 0 }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(nsImage: photo)
                                            .resizable()
                                            .frame(width: 44, height: 52)
                                            .cornerRadius(3)
                                        Text("拍桌曝光 \(card.targetPlayerName)")
                                            .font(.caption.bold())
                                    }
                                    .padding(4)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.pink)
                            }
                        }
                    }
                }
            }

            // Presented Evidence Feed with Ace Attorney "OBJECTION!" rebuttal buttons
            if let presented = snapshot.roundtable?.presented, !presented.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(presented) { ev in
                            let actorName = snapshot.players.first(where: { $0.id == ev.presenterId }).map { EvidenceRelations.label(CourtPerson(player: $0), scenario: scenario) } ?? "?"
                            let targetName = ev.targetPlayerId.flatMap { tid in snapshot.players.first(where: { $0.id == tid }).map { EvidenceRelations.label(CourtPerson(player: $0), scenario: scenario) } } ?? "全场"
                            VStack(alignment: .leading, spacing: 4) {
                                Text("💥 \(actorName) 指控 \(targetName)").font(.caption.bold()).foregroundColor(ev.wasObjected ? .gray : .yellow)
                                Text(ev.relationText).font(.caption).foregroundColor(.white).strikethrough(ev.wasObjected)
                                if ev.wasObjected {
                                    Text("⚡️ 已被当庭反对，这条关系作废。").font(.caption2.bold()).foregroundColor(.red)
                                } else if ev.presenterId != session.localPlayerId && me?.status == .alive {
                                    let counterId = selectedItemId.flatMap { cid in presentableItems.contains(where: { $0.id == cid && $0.location == .player(playerId: session.localPlayerId ?? "") }) ? cid : nil }
                                    Button("⚡️ 反对！你撒谎！") {
                                        session.send(.objectEvidence(presentedId: ev.id, counterItemId: counterId, slogan: "反对！这不能证明什么！"))
                                    }
                                    .font(.caption2.bold())
                                    .buttonStyle(.borderedProminent)
                                    .tint(.red)
                                }
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(ev.wasObjected ? Color.gray.opacity(0.18) : Color.orange.opacity(0.18))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(ev.wasObjected ? Color.gray : Color.orange, lineWidth: 1))
                            .cornerRadius(6)
                        }
                    }
                }
                .frame(maxHeight: 160)
            }
        }
        .padding(24)
        .offset(x: slamShake)
        .overlay {
            if showObjectionFlash {
                Text("⚡️ 反对！！")
                    .font(.system(size: 56, weight: .black, design: .monospaced))
                    .foregroundColor(.yellow)
                    .padding(.horizontal, 36)
                    .padding(.vertical, 16)
                    .background(Color(red: 0.78, green: 0.08, blue: 0.08))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.yellow, lineWidth: 5))
                    .rotationEffect(.degrees(-6))
                    .shadow(color: .black.opacity(0.8), radius: 18)
                    .transition(.scale.combined(with: .opacity))
            } else if showBetrayalFlash {
                VStack(spacing: 6) {
                    Text("💔 背刺！！")
                        .font(.system(size: 54, weight: .black, design: .monospaced))
                        .foregroundColor(.white)
                    Text(snapshot.roundtable?.betrayalBanner ?? "塑料同盟当场反目！")
                        .font(.system(.callout, design: .monospaced).bold())
                        .foregroundColor(.yellow)
                }
                .padding(.horizontal, 34)
                .padding(.vertical, 18)
                .background(Color(red: 0.58, green: 0.04, blue: 0.24).opacity(0.96))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.pink, lineWidth: 5))
                .rotationEffect(.degrees(4))
                .shadow(color: .black.opacity(0.85), radius: 22)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .onChange(of: snapshot.roundtable?.lastObjectionSeq ?? 0) { _, newSeq in
            if newSeq > lastSeenObjectionSeq {
                lastSeenObjectionSeq = newSeq
                SoundManager.shared.play(.objection, volume: 0.92)
                withAnimation(.spring(response: 0.14, dampingFraction: 0.3)) {
                    showObjectionFlash = true
                    slamShake = 18
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { slamShake = -12 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) { slamShake = 0 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.15) {
                    withAnimation(.easeOut(duration: 0.25)) { showObjectionFlash = false }
                }
            }
        }
        .onChange(of: snapshot.roundtable?.betrayalSeq ?? 0) { _, newSeq in
            if newSeq > lastSeenBetrayalSeq {
                lastSeenBetrayalSeq = newSeq
                SoundManager.shared.play(.betrayalSting, volume: 0.92)
                withAnimation(.spring(response: 0.14, dampingFraction: 0.28)) {
                    showBetrayalFlash = true
                    slamShake = -18
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { slamShake = 14 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) { slamShake = 0 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.65) {
                    withAnimation(.easeOut(duration: 0.3)) { showBetrayalFlash = false }
                }
            }
        }
        .onChange(of: snapshot.roundtable?.searchBannerText) { _, text in
            if let text, text.contains("翻车社死") {
                SoundManager.shared.play(.badgeShatter, volume: 0.9)
            } else if let text, text.contains("搜身大成功") {
                SoundManager.shared.play(.deskSlam, volume: 0.85)
            }
        }
    }

    @ViewBuilder
    private func suspectCard(for p: PlayerView) -> some View {
        let role = scenario.meta.roles.first(where: { $0.id == p.roleId })
        let isTargeted = (selectedSuspectId == p.id)
        let linkedStrength = selectedPresentableItem.map { briefing(for: $0).bestStrength(for: p.id) } ?? 0
        let pointedEvidence = snapshot.roundtable?.presented.filter { !$0.wasObjected && $0.linkedPlayerIds.contains(p.id) } ?? []
        let voteCount = snapshot.roundtable?.votes.values.filter { $0 == p.id }.count ?? 0
        let suspicion = snapshot.roundtable?.suspicionScores[p.id] ?? 0
        let isSpeaking = voice.speakingPlayerIds.contains(p.id)
        let expr: PortraitExpression = p.stains.contains(.clownNose) ? .clown : ((suspicion >= 50 || voteCount >= 2) ? .sweating : .normal)
        let cardBg: Color = linkedStrength >= 2 ? Color.yellow.opacity(0.14) : (suspicion >= 80 ? Color.red.opacity(0.36) : (isTargeted ? Color.red.opacity(0.24) : Color.white.opacity(0.06)))
        let strokeColor: Color = linkedStrength >= 2 ? .yellow : (suspicion >= 80 ? .yellow : (isTargeted ? .red : Color.white.opacity(0.12)))
        let strokeWidth: CGFloat = suspicion >= 80 ? 2.5 : 1.5
        let barTint: Color = suspicion >= 75 ? .red : (suspicion >= 40 ? .orange : .green)
        let statusLine: String = p.status == .alive ? "票数：\(voteCount) · 嫌疑：\(suspicion)" : (p.status == .jailed ? "⛓ 地下室" : "👻 已故")
        let statusColor: Color = suspicion >= 70 ? .red : (p.status == .alive ? .yellow : .gray)

        VStack(spacing: 6) {
            HStack {
                if let role {
                    Image(nsImage: PixelArtFactory.makePixelPortraitImage(role: role, expression: expr, isDetective: p.isDetective, size: 72))
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 60, height: 60)
                        .cornerRadius(6)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(isSpeaking ? "🔊 " : "")\(p.isDetective ? "🏅 " : "")\(role.map { "\($0.name) · \($0.title)" } ?? p.displayName)")
                        .font(.system(.callout, design: .monospaced).bold())
                        .foregroundColor(isSpeaking ? .green : .white)
                    Text("玩家 \(p.displayName.replacingOccurrences(of: "[AI] ", with: "")) · 鞋印 \(p.shoeType.displayName)")
                        .font(.caption2).foregroundColor(.gray)
                    if let role {
                        Text(role.motive)
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.78))
                            .lineLimit(2)
                    }
                    if !p.stains.isEmpty {
                        Text("身上：" + p.stains.map(\.displayName).joined(separator: "·"))
                            .font(.caption2).foregroundColor(.orange)
                    }
                    if linkedStrength >= 2 {
                        Text("当前证物咬住这个人")
                            .font(.caption2.bold())
                            .foregroundColor(.yellow)
                    } else if linkedStrength == 1 {
                        Text("只对上鞋印，不够定案")
                            .font(.caption2)
                            .foregroundColor(.orange)
                    }
                    if !pointedEvidence.isEmpty {
                        Text("已甩出：" + pointedEvidence.map(\.itemName).joined(separator: "、"))
                            .font(.caption2.bold())
                            .foregroundColor(.orange)
                            .lineLimit(2)
                    }
                    Text(statusLine)
                        .font(.caption2.bold())
                        .foregroundColor(statusColor)
                }
            }

            ProgressView(value: Double(min(100, suspicion)), total: 100.0)
                .tint(barTint)

            if p.status == .alive && me?.status == .alive {
                let isSilencedTarget = me?.silencedAgainstPlayerIds.contains(p.id) == true
                HStack(spacing: 6) {
                    Button(isTargeted ? "已锁定" : "选为目标") {
                        selectedSuspectId = p.id
                    }
                    .font(.caption2)
                    .buttonStyle(.bordered)
                    Button(isSilencedTarget ? "🤐 已封口" : "投票抓人") {
                        session.send(.castVote(targetPlayerId: p.id))
                    }
                    .font(.caption2)
                    .buttonStyle(.borderedProminent)
                    .tint(isSilencedTarget ? .gray : .red)
                    .disabled(isSilencedTarget)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(cardBg)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(strokeColor, lineWidth: strokeWidth))
        .cornerRadius(8)
    }

    private var selectedPresentableItem: EvidenceItem? {
        guard let iid = selectedItemId else { return nil }
        return presentableItems.first(where: { $0.id == iid })
    }

    private var slamBites: Bool {
        guard let item = selectedPresentableItem, let tid = selectedSuspectId else { return false }
        return briefing(for: item).bestStrength(for: tid) >= 2
    }

    private var slamTitle: String {
        slamBites ? "💥 拍桌甩证（咬得住）" : "💥 拍桌甩证（对不上）"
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
