import SwiftUI
import GameCore
import GameNet
import GameRender

// MARK: - Top-Down Physical Roundtable Push-and-Slam Canvas (No Dropdown Forms!)

struct EvidenceCardCenterKey: PreferenceKey {
    static var defaultValue: [String: CGPoint] { [:] }
    static func reduce(value: inout [String: CGPoint], nextValue: () -> [String: CGPoint]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

struct RoundtableCanvasView: View {
    @ObservedObject var session: GameSessionController
    @ObservedObject private var voice: VoiceChatManager
    @ObservedObject private var sound = SoundManager.shared
    let snapshot: GameSnapshot
    let scenario: ScenarioPack

    @State private var selectedSuspectId: String?
    @State private var draggingItem: EvidenceItem?
    @State private var draggingCard: LeverageCard?
    @State private var dragLocation: CGPoint = .zero
    @State private var hoveringSuspectId: String?
    @State private var draggingSwab: Bool = false
    @State private var swabLocation: CGPoint = .zero
    @State private var stickerDragX: [String: CGFloat] = [:]
    @State private var slamShake: CGFloat = 0
    @State private var lastSeenObjectionSeq: Int = 0
    @State private var showObjectionFlash: Bool = false
    @State private var lastSeenBetrayalSeq: Int = 0
    @State private var showBetrayalFlash: Bool = false
    @State private var lastSeenInspectionSeq: Int = 0
    @State private var activeInspectionReveal: InspectionReveal? = nil
    @State private var linkingFromId: String? = nil
    @State private var linkingDragPoint: CGPoint? = nil
    @State private var cardCenters: [String: CGPoint] = [:]
    @State private var lastSeenLinkSeq: Int = 0
    @State private var showLinkFlash: Bool = false
    @State private var lastSeenRedemptionSeq: Int = 0
    @State private var showRedemptionFlash: Bool = false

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

    private var myLeverageCards: [LeverageCard] {
        snapshot.leverageCards.filter { $0.holderId == session.localPlayerId && !$0.isTorn }
    }

    private var courtPeople: [CourtPerson] {
        snapshot.players.map { CourtPerson(player: $0) }
    }

    var body: some View {
        applyCourtReactions(to: roundtableGeometry)
    }

    private var roundtableGeometry: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let tableCenter = CGPoint(x: w * 0.5, y: h * 0.44)
            let seatRx = min(w * 0.39, 430)
            let seatRy = min(h * 0.30, 215)
            let seatPoints = computeSeatPositions(count: snapshot.players.count, center: tableCenter, rx: seatRx, ry: seatRy)

            ZStack {
                // Dark courtroom floor vignette
                RadialGradient(
                    gradient: Gradient(colors: [Color(red: 0.19, green: 0.12, blue: 0.09), Color(red: 0.05, green: 0.04, blue: 0.05)]),
                    center: .center,
                    startRadius: 80,
                    endRadius: max(w, h) * 0.72
                )
                .ignoresSafeArea()

                // Compact top header bar
                VStack {
                    topBar
                    if let banner = snapshot.roundtable?.searchBannerText {
                        compactBanner(banner, bg: .orange.opacity(0.65), stroke: .yellow)
                    } else if let linkBanner = snapshot.roundtable?.lastLinkBanner {
                        compactBanner(linkBanner, bg: Color(red: 0.10, green: 0.34, blue: 0.56).opacity(0.92), stroke: .cyan)
                    } else if let objBanner = snapshot.roundtable?.lastObjectionBanner {
                        compactBanner(objBanner, bg: Color(red: 0.65, green: 0.10, blue: 0.10).opacity(0.92), stroke: .yellow)
                    } else if let betrayal = snapshot.roundtable?.betrayalBanner {
                        compactBanner(betrayal, bg: Color(red: 0.52, green: 0.05, blue: 0.25).opacity(0.95), stroke: .pink)
                    }
                    Spacer()
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)

                // Big Oval Oak Roundtable & Green Felt Evidence Mat
                Ellipse()
                    .fill(Color(red: 0.26, green: 0.15, blue: 0.09))
                    .frame(width: seatRx * 1.48, height: seatRy * 1.44)
                    .overlay(Ellipse().stroke(Color(red: 0.84, green: 0.70, blue: 0.38), lineWidth: 4))
                    .shadow(color: .black.opacity(0.75), radius: 22)
                    .position(tableCenter)

                Ellipse()
                    .fill(Color(red: 0.13, green: 0.26, blue: 0.19))
                    .frame(width: seatRx * 1.24, height: seatRy * 1.18)
                    .overlay(Ellipse().stroke(Color(red: 0.84, green: 0.70, blue: 0.38).opacity(0.35), lineWidth: 1.5))
                    .position(tableCenter)

                // Center Presented Evidence Cards (with real Sticker Rip & Blood Swab Drop!)
                centerEvidenceMat
                    .frame(maxWidth: max(260, seatRx * 1.05), maxHeight: max(130, seatRy * 0.90))
                    .position(tableCenter)

                // Seated Pixel Portraits Around the Oval Table
                ForEach(Array(snapshot.players.enumerated()), id: \.element.id) { idx, p in
                    let pt = seatPoints[idx]
                    seatView(for: p, isHovered: hoveringSuspectId == p.id)
                        .position(pt)
                }

                // Bottom Tactile Evidence Hand + Cotton Swab Reagent Tool + Votes
                if me?.status == .alive {
                    VStack {
                        Spacer()
                        bottomHandDock(seatPoints: seatPoints, tableCenter: tableCenter)
                    }
                    .padding(.bottom, 12)
                    .padding(.horizontal, 16)
                }

                // Floating Dragged Card Preview
                if let item = draggingItem {
                    VStack(spacing: 2) {
                        Text("📦").font(.title2)
                        Text(item.name).font(.caption2.bold()).foregroundColor(.black)
                    }
                    .padding(8)
                    .background(Color.yellow.opacity(0.95))
                    .cornerRadius(6)
                    .rotationEffect(.degrees(-6))
                    .shadow(radius: 10)
                    .position(dragLocation)
                    .allowsHitTesting(false)
                } else if let card = draggingCard {
                    VStack(spacing: 2) {
                        Text("📸").font(.title2)
                        Text(card.targetPlayerName).font(.caption2.bold()).foregroundColor(.white)
                    }
                    .padding(8)
                    .background(Color.pink.opacity(0.95))
                    .cornerRadius(6)
                    .rotationEffect(.degrees(5))
                    .shadow(radius: 10)
                    .position(dragLocation)
                    .allowsHitTesting(false)
                } else if draggingSwab {
                    Text("🧪").font(.system(size: 32))
                        .shadow(color: .cyan, radius: 8)
                        .position(swabLocation)
                        .allowsHitTesting(false)
                }

                // Dramatic Courtroom Flashes
                if showObjectionFlash {
                    Text("⚡️ 反对！！")
                        .font(.system(size: 56, weight: .black, design: .monospaced))
                        .foregroundColor(.yellow)
                        .padding(.horizontal, 36).padding(.vertical, 16)
                        .background(Color(red: 0.78, green: 0.08, blue: 0.08))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.yellow, lineWidth: 5))
                        .rotationEffect(.degrees(-6))
                        .shadow(color: .black.opacity(0.8), radius: 18)
                } else if showBetrayalFlash {
                    VStack(spacing: 6) {
                        Text("💔 背刺！！")
                            .font(.system(size: 52, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                        Text(snapshot.roundtable?.betrayalBanner ?? "塑料同盟反目！")
                            .font(.system(.callout, design: .monospaced).bold())
                            .foregroundColor(.yellow)
                    }
                    .padding(.horizontal, 34).padding(.vertical, 18)
                    .background(Color(red: 0.58, green: 0.04, blue: 0.24).opacity(0.96))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.pink, lineWidth: 5))
                    .rotationEffect(.degrees(4))
                    .shadow(color: .black.opacity(0.85), radius: 22)
                } else if showRedemptionFlash {
                    VStack(spacing: 6) {
                        Text("✨ 绝地洗白！！")
                            .font(.system(size: 46, weight: .black, design: .monospaced))
                            .foregroundColor(.yellow)
                        Text(snapshot.roundtable?.redemptionBanner ?? "铁证逆转全场口碑！")
                            .font(.system(.callout, design: .monospaced).bold())
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 34).padding(.vertical, 18)
                    .background(Color(red: 0.48, green: 0.34, blue: 0.03).opacity(0.96))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.yellow, lineWidth: 5))
                    .rotationEffect(.degrees(2))
                    .shadow(color: .yellow.opacity(0.65), radius: 26)
                } else if showLinkFlash {
                    VStack(spacing: 6) {
                        Text("🔗 闭环实锤！！")
                            .font(.system(size: 46, weight: .black, design: .monospaced))
                            .foregroundColor(.cyan)
                        Text(snapshot.roundtable?.lastLinkBanner ?? "两条证据咬死真相！")
                            .font(.system(.callout, design: .monospaced).bold())
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 30).padding(.vertical, 16)
                    .background(Color(red: 0.06, green: 0.22, blue: 0.40).opacity(0.96))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.cyan, lineWidth: 4))
                    .rotationEffect(.degrees(-3))
                    .shadow(color: .black.opacity(0.85), radius: 22)
                } else if let reveal = activeInspectionReveal {
                    EvidenceInspectOverlay(reveal: reveal)
                        .id(reveal.seq)
                }
            }
            .coordinateSpace(name: "roundtableSpace")
            .offset(x: slamShake)
        }
    }

    private func applyCourtReactions<V: View>(to content: V) -> some View {
        content
            .onChange(of: snapshot.roundtable?.lastObjectionSeq ?? 0) { _, newSeq in
                if newSeq > lastSeenObjectionSeq {
                    lastSeenObjectionSeq = newSeq
                    SoundManager.shared.play(.objection, volume: 0.92)
                    withAnimation(.spring(response: 0.14, dampingFraction: 0.3)) {
                        showObjectionFlash = true; slamShake = 18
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
                        showBetrayalFlash = true; slamShake = -18
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { slamShake = 14 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) { slamShake = 0 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.65) {
                        withAnimation(.easeOut(duration: 0.3)) { showBetrayalFlash = false }
                    }
                }
            }
            .onChange(of: snapshot.roundtable?.inspectionSeq ?? 0) { _, newSeq in
                if newSeq > lastSeenInspectionSeq, let reveal = snapshot.roundtable?.activeInspection {
                    lastSeenInspectionSeq = newSeq
                    withAnimation(.spring(response: 0.16, dampingFraction: 0.35)) {
                        activeInspectionReveal = reveal; slamShake = 12
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { slamShake = -8 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { slamShake = 0 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                        if activeInspectionReveal?.seq == reveal.seq {
                            withAnimation(.easeOut(duration: 0.25)) { activeInspectionReveal = nil }
                        }
                    }
                }
            }
            .onChange(of: snapshot.roundtable?.lastLinkSeq ?? 0) { _, newSeq in
                if newSeq > lastSeenLinkSeq {
                    lastSeenLinkSeq = newSeq
                    SoundManager.shared.play(.deskSlam, volume: 0.92)
                    withAnimation(.spring(response: 0.14, dampingFraction: 0.28)) {
                        showLinkFlash = true; slamShake = 14
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { slamShake = -10 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) { slamShake = 0 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.55) {
                        withAnimation(.easeOut(duration: 0.28)) { showLinkFlash = false }
                    }
                }
            }
            .onChange(of: snapshot.roundtable?.redemptionSeq ?? 0) { _, newSeq in
                if newSeq > lastSeenRedemptionSeq {
                    lastSeenRedemptionSeq = newSeq
                    SoundManager.shared.play(.objection, volume: 0.96)
                    withAnimation(.spring(response: 0.15, dampingFraction: 0.30)) {
                        showRedemptionFlash = true; slamShake = 16
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { slamShake = -12 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.27) { slamShake = 0 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.85) {
                        withAnimation(.easeOut(duration: 0.30)) { showRedemptionFlash = false }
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

    private var topBar: some View {
        HStack(spacing: 10) {
            Text(snapshot.roundtable?.isFinalVote == true ? "⚖️ 终极圆桌" : "🔔 圆桌对质")
                .font(.system(.title3, design: .monospaced).bold())
                .foregroundColor(.yellow)
            Text("拖底部物证直接拍到嫌疑人脸上 · 拖棉签验血 · 拉贴纸角撕开！")
                .font(.caption2.bold())
                .foregroundColor(.white.opacity(0.75))
            Spacer()
            Button { sound.toggleEnabled() } label: {
                Image(systemName: sound.isEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
            }
            .buttonStyle(.bordered)
            Button { voice.toggleMic() } label: {
                Label(voice.isMicMuted ? "闭麦" : "开麦", systemImage: voice.isMicMuted ? "mic.slash.fill" : "mic.fill")
            }
            .buttonStyle(.borderedProminent)
            .tint(voice.isMicMuted ? .gray : .green)
            .font(.caption)
            Text("⏱ \(Int(snapshot.remainingPhaseTime))s")
                .font(.system(.headline, design: .monospaced).bold())
                .foregroundColor(.red)
        }
    }

    private func compactBanner(_ text: String, bg: Color, stroke: Color) -> some View {
        Text(text)
            .font(.system(.caption, design: .monospaced).bold())
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(bg)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(stroke, lineWidth: 1.5))
            .cornerRadius(6)
    }

    private func computeSeatPositions(count: Int, center: CGPoint, rx: CGFloat, ry: CGFloat) -> [CGPoint] {
        guard count > 0 else { return [] }
        return (0..<count).map { i in
            let angle = (Double(i) / Double(count)) * (Double.pi * 2) - Double.pi * 0.5
            return CGPoint(
                x: center.x + CGFloat(cos(angle)) * rx,
                y: center.y + CGFloat(sin(angle)) * ry
            )
        }
    }

    @ViewBuilder
    private func seatView(for p: PlayerView, isHovered: Bool) -> some View {
        let role = scenario.meta.roles.first(where: { $0.id == p.roleId })
        let suspicion = snapshot.roundtable?.suspicionScores[p.id] ?? 0
        let voteCount = snapshot.roundtable?.votes.values.filter { $0 == p.id }.count ?? 0
        let isSpeaking = voice.speakingPlayerIds.contains(p.id)
        let isSelected = (selectedSuspectId == p.id)
        let expr: PortraitExpression = p.stains.contains(.clownNose) ? .clown : ((suspicion >= 50 || voteCount >= 2) ? .sweating : .normal)
        let ringColor: Color = isHovered ? .yellow : (isSpeaking ? .green : (suspicion >= 70 ? .red : (isSelected ? .orange : .white.opacity(0.25))))
        let silenced = me?.silencedAgainstPlayerIds.contains(p.id) == true

        VStack(spacing: 3) {
            ZStack(alignment: .topTrailing) {
                if let role {
                    Image(nsImage: PixelArtFactory.makePixelPortraitImage(role: role, expression: expr, isDetective: p.isDetective, size: 72))
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(ringColor, lineWidth: isHovered ? 3.5 : 2))
                }
                if voteCount > 0 {
                    Text("\(voteCount)票")
                        .font(.system(size: 9, weight: .black))
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(Color.red)
                        .foregroundColor(.white)
                        .cornerRadius(4)
                        .offset(x: 6, y: -6)
                }
            }

            Text("\(p.isDetective ? "🏅" : "")\(role?.name ?? p.displayName)")
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundColor(p.status == .alive ? .white : .gray)
                .lineLimit(1)

            HStack(spacing: 3) {
                Text("嫌\(suspicion)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(suspicion >= 60 ? .red : .orange)
                // Universal 3 Brass Credibility Badges + dramatic 0-star / 3-star indicators!
                HStack(spacing: 1) {
                    ForEach(0..<FactEngine.maxCredibility, id: \.self) { idx in
                        Text(idx < p.credibility ? "★" : "✕")
                            .font(.system(size: 8.5, weight: .black))
                            .foregroundColor(idx < p.credibility ? .yellow : .gray.opacity(0.6))
                    }
                }
                if p.credibility == 0 {
                    Text("📣破产")
                        .font(.system(size: 7.5, weight: .black))
                        .foregroundColor(.pink)
                } else if p.credibility >= FactEngine.maxCredibility {
                    Text("👑金字")
                        .font(.system(size: 7.5, weight: .black))
                        .foregroundColor(.yellow)
                }
                if !p.stains.isEmpty {
                    Text(p.stains.first?.displayName ?? "")
                        .font(.system(size: 8))
                        .foregroundColor(.pink)
                        .lineLimit(1)
                }
            }

            if p.status == .alive && me?.status == .alive {
                Button(silenced ? "🤐封口" : "投他") {
                    session.send(.castVote(targetPlayerId: p.id))
                    SoundManager.shared.play(.click, volume: 0.7)
                }
                .font(.system(size: 9, weight: .bold))
                .buttonStyle(.borderedProminent)
                .tint(silenced ? .gray : .red)
                .disabled(silenced)
            } else {
                Text(p.status == .jailed ? "⛓禁闭" : "👻已故")
                    .font(.system(size: 9))
                    .foregroundColor(.purple)
            }
        }
        .padding(6)
        .background(isHovered ? Color.yellow.opacity(0.24) : Color.black.opacity(0.68))
        .cornerRadius(10)
        .scaleEffect(isHovered ? 1.12 : 1.0)
        .onTapGesture { selectedSuspectId = p.id }
    }

    @ViewBuilder
    private var centerEvidenceMat: some View {
        let presented = snapshot.roundtable?.presented ?? []
        let conflicts = snapshot.roundtable?.detectedConflicts ?? []
        let links = snapshot.roundtable?.evidenceLinks ?? []
        let sharedRumors = snapshot.roundtable?.sharedRumors ?? []
        let unsharedRumors = snapshot.ghostRumors.filter { r in !sharedRumors.contains(where: { $0.id == r.id }) }
        let canForceInspect = (me?.credibility ?? 0) >= FactEngine.maxCredibility && (snapshot.roundtable?.forceInspectUsed == false) && me?.status == .alive
        if presented.isEmpty && sharedRumors.isEmpty && unsharedRumors.isEmpty {
            Text("把底部物证 / 拍立得拖到嫌疑人头上\n即可「啪！」地拍上圆桌\n（把两张桌上证物互拖，直接拉出红线铁证！）")
                .font(.system(.caption, design: .monospaced).bold())
                .foregroundColor(.white.opacity(0.45))
                .multilineTextAlignment(.center)
        } else {
            VStack(spacing: 4) {
                if !conflicts.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(conflicts.prefix(2)) { conflict in
                            Text("\(conflict.title)")
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(conflict.isContradiction ? Color.red.opacity(0.85) : Color.cyan.opacity(0.85))
                                .foregroundColor(conflict.isContradiction ? .yellow : .black)
                                .cornerRadius(4)
                        }
                    }
                }
                if !sharedRumors.isEmpty || (!unsharedRumors.isEmpty && me?.status == .alive) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(sharedRumors.suffix(2)) { r in
                                Text("✈️ \(r.text)")
                                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.purple.opacity(0.75))
                                    .foregroundColor(.white)
                                    .cornerRadius(4)
                            }
                            if me?.status == .alive {
                                ForEach(unsharedRumors.prefix(2)) { r in
                                    Button("✈️拍字条：\(r.roomHint ?? "线报")") {
                                        session.send(.shareGhostRumor(rumorId: r.id))
                                    }
                                    .font(.system(size: 8.5, weight: .bold))
                                    .buttonStyle(.bordered)
                                    .tint(.purple)
                                }
                            }
                        }
                    }
                }
                ZStack {
                    // Persistent Red/Cyan Yarn Strings connecting linked evidence cards!
                    Canvas { ctx, _ in
                        for link in links {
                            guard let pA = cardCenters[link.presentedIdA],
                                  let pB = cardCenters[link.presentedIdB] else { continue }
                            var path = Path()
                            path.move(to: pA)
                            let mid = CGPoint(x: (pA.x + pB.x) * 0.5, y: min(pA.y, pB.y) - 18)
                            path.addQuadCurve(to: pB, control: mid)
                            ctx.stroke(
                                path,
                                with: .color(link.isContradiction ? .red : .cyan),
                                style: StrokeStyle(lineWidth: 2.6, lineCap: .round, dash: link.isContradiction ? [] : [5, 3])
                            )
                            ctx.fill(Path(ellipseIn: CGRect(x: pA.x - 4, y: pA.y - 4, width: 8, height: 8)), with: .color(.yellow))
                            ctx.fill(Path(ellipseIn: CGRect(x: pB.x - 4, y: pB.y - 4, width: 8, height: 8)), with: .color(.yellow))
                        }
                        if let fromId = linkingFromId, let start = cardCenters[fromId], let live = linkingDragPoint {
                            var dragPath = Path()
                            dragPath.move(to: start)
                            dragPath.addLine(to: live)
                            ctx.stroke(
                                dragPath,
                                with: .color(.yellow),
                                style: StrokeStyle(lineWidth: 2.2, dash: [4, 4])
                            )
                        }
                    }
                    .allowsHitTesting(false)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(Array(presented.enumerated()), id: \.element.id) { idx, ev in
                                let tilt = Double((idx % 3) - 1) * 3.5
                                let peelX = stickerDragX[ev.id] ?? 0
                                VStack(spacing: 3) {
                                    if ev.isPolaroid {
                                        let pRole = ev.targetRoleId.flatMap { rid in scenario.meta.roles.first(where: { $0.id == rid }) }
                                        ZStack(alignment: .bottom) {
                                            Image(nsImage: PixelArtFactory.makePolaroidImage(
                                                role: pRole,
                                                stains: [],
                                                roomName: ev.displayRoomName ?? "未知",
                                                clockText: "抓拍",
                                                suspiciousAct: ev.displayActLabel ?? ev.itemName
                                            ))
                                            .resizable()
                                            .frame(width: 64, height: 74)
                                            .cornerRadius(3)

                                            // Real draggable sticker edge to rip open!
                                            if ev.canRipSticker && ev.inspectionState == "none" && me?.status == .alive {
                                                Text("✂️拉我撕开")
                                                    .font(.system(size: 8, weight: .black))
                                                    .padding(.horizontal, 4).padding(.vertical, 2)
                                                    .frame(width: 60)
                                                    .background(Color.yellow.opacity(0.92))
                                                    .foregroundColor(.black)
                                                    .cornerRadius(2)
                                                    .offset(x: peelX, y: -4 - abs(peelX) * 0.25)
                                                    .rotationEffect(.degrees(Double(peelX) * 0.45))
                                                    .gesture(
                                                        DragGesture()
                                                            .onChanged { val in
                                                                stickerDragX[ev.id] = val.translation.width
                                                            }
                                                            .onEnded { val in
                                                                if abs(val.translation.width) >= 34 {
                                                                    SoundManager.shared.play(.tapeRip, volume: 0.9)
                                                                    session.send(.tearPolaroidSticker(presentedId: ev.id))
                                                                }
                                                                stickerDragX[ev.id] = 0
                                                            }
                                                    )
                                            }
                                        }
                                    } else {
                                        Text(ev.canTestBlood ? "🩸 \(ev.itemName)" : "📦 \(ev.itemName)")
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundColor(ev.wasObjected ? .gray : .yellow)
                                            .strikethrough(ev.wasObjected)
                                    }

                                    if ev.inspectionState != "none" {
                                        Text(ev.inspectionState == "fakeBlood" ? "假血!" : (ev.inspectionState == "trueBlood" ? "真血!" : (ev.inspectionState == "forgedPhoto" ? "P图!" : "真片!")))
                                            .font(.system(size: 9, weight: .black))
                                            .foregroundColor((ev.inspectionState == "fakeBlood" || ev.inspectionState == "forgedPhoto") ? .pink : .green)
                                    }

                                    if !ev.wasObjected && me?.status == .alive {
                                        HStack(spacing: 3) {
                                            if ev.presenterId != session.localPlayerId {
                                                Button("⚡️反对") {
                                                    session.send(.objectEvidence(presentedId: ev.id, counterItemId: nil, slogan: "反对！"))
                                                }
                                                .font(.system(size: 8.5, weight: .bold))
                                                .buttonStyle(.borderedProminent)
                                                .tint(.red)
                                            }
                                            if canForceInspect && ev.inspectionState == "none" && (ev.canTestBlood || ev.canRipSticker) {
                                                Button("👑强验") {
                                                    session.send(.forceInspectEvidence(presentedId: ev.id))
                                                }
                                                .font(.system(size: 8.5, weight: .bold))
                                                .buttonStyle(.borderedProminent)
                                                .tint(.yellow)
                                            } else if ev.canTestBlood && ev.inspectionState == "none" {
                                                Button("🧪验") {
                                                    session.send(.inspectEvidence(presentedId: ev.id))
                                                }
                                                .font(.system(size: 8.5, weight: .bold))
                                                .buttonStyle(.borderedProminent)
                                                .tint(.teal)
                                            }
                                            if presented.count >= 2 {
                                                let isSource = (linkingFromId == ev.id)
                                                Button(isSource ? "取消" : (linkingFromId != nil ? "🔗连这里" : "🔗连线")) {
                                                    if let first = linkingFromId {
                                                        if first == ev.id {
                                                            linkingFromId = nil
                                                            linkingDragPoint = nil
                                                        } else {
                                                            session.send(.linkEvidencePair(presentedIdA: first, presentedIdB: ev.id))
                                                            linkingFromId = nil
                                                            linkingDragPoint = nil
                                                        }
                                                    } else {
                                                        linkingFromId = ev.id
                                                    }
                                                }
                                                .font(.system(size: 8.5, weight: .bold))
                                                .buttonStyle(.borderedProminent)
                                                .tint(isSource ? .gray : (linkingFromId != nil ? .cyan : .blue))
                                            }
                                        }
                                    }
                                }
                                .padding(6)
                                .background(ev.wasObjected ? Color.black.opacity(0.45) : Color.black.opacity(0.78))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(linkingFromId == ev.id ? .cyan : (ev.canTestBlood && ev.inspectionState == "none" ? .pink : .yellow.opacity(0.65)), lineWidth: linkingFromId == ev.id ? 2.5 : 1.5))
                                .cornerRadius(6)
                                .rotationEffect(.degrees(tilt))
                                .background(
                                    GeometryReader { cardGeo in
                                        Color.clear.preference(
                                            key: EvidenceCardCenterKey.self,
                                            value: [ev.id: CGPoint(x: cardGeo.frame(in: .named("evidenceMatSpace")).midX, y: cardGeo.frame(in: .named("evidenceMatSpace")).midY)]
                                        )
                                    }
                                )
                                .gesture(
                                    DragGesture(minimumDistance: 12, coordinateSpace: .named("evidenceMatSpace"))
                                        .onChanged { val in
                                            guard presented.count >= 2, me?.status == .alive else { return }
                                            linkingFromId = ev.id
                                            linkingDragPoint = val.location
                                        }
                                        .onEnded { val in
                                            if let targetId = nearestEvidenceCardId(to: val.location, excluding: ev.id) {
                                                session.send(.linkEvidencePair(presentedIdA: ev.id, presentedIdB: targetId))
                                            }
                                            linkingFromId = nil
                                            linkingDragPoint = nil
                                        }
                                )
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                    }
                }
                .coordinateSpace(name: "evidenceMatSpace")
                .onPreferenceChange(EvidenceCardCenterKey.self) { centers in
                    cardCenters = centers
                }
            }
        }
    }

    private func nearestEvidenceCardId(to point: CGPoint, excluding excludedId: String) -> String? {
        var bestId: String? = nil
        var bestDist: CGFloat = 76
        for (id, center) in cardCenters where id != excludedId {
            let d = hypot(center.x - point.x, center.y - point.y)
            if d < bestDist {
                bestDist = d
                bestId = id
            }
        }
        return bestId
    }

    @ViewBuilder
    private func bottomHandDock(seatPoints: [CGPoint], tableCenter: CGPoint) -> some View {
        HStack(spacing: 10) {
            // Physical hand of items & Polaroids to drag straight onto seats!
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(presentableItems) { item in
                        VStack(spacing: 2) {
                            Text(item.hasFakeBlood ? "🧪" : (item.tags.contains("bloody") ? "🩸" : "📦"))
                                .font(.title3)
                            Text(item.name)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                        }
                        .frame(width: 68, height: 54)
                        .background(Color(red: 0.22, green: 0.18, blue: 0.12))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.yellow.opacity(0.8), lineWidth: 1.5))
                        .cornerRadius(7)
                        .gesture(
                            DragGesture(coordinateSpace: .named("roundtableSpace"))
                                .onChanged { val in
                                    draggingItem = item
                                    dragLocation = val.location
                                    hoveringSuspectId = nearestSeatId(to: val.location, seatPoints: seatPoints)
                                }
                                .onEnded { val in
                                    let targetId = nearestSeatId(to: val.location, seatPoints: seatPoints) ?? selectedSuspectId
                                    let distToCenter = hypot(val.location.x - tableCenter.x, val.location.y - tableCenter.y)
                                    if targetId != nil || distToCenter < 180 {
                                        SoundManager.shared.play(.deskSlam, volume: 0.9)
                                        session.send(.presentEvidence(itemId: item.id, targetPlayerId: targetId, slogan: "拍桌铁证！"))
                                        triggerSlamShake()
                                    }
                                    draggingItem = nil
                                    hoveringSuspectId = nil
                                }
                        )
                    }

                    ForEach(myLeverageCards) { card in
                        let displayRoom = (card.isForged && !card.stickerTorn) ? (card.fakeRoomName ?? card.roomName) : card.roomName
                        VStack(spacing: 2) {
                            Text(card.isBlurry ? "🌫📸" : "📸")
                                .font(.title3)
                            Text(displayRoom)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                        }
                        .frame(width: 68, height: 54)
                        .background(Color.pink.opacity(0.42))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(card.isForged ? .yellow : .pink, lineWidth: 1.5))
                        .cornerRadius(7)
                        .gesture(
                            DragGesture(coordinateSpace: .named("roundtableSpace"))
                                .onChanged { val in
                                    draggingCard = card
                                    dragLocation = val.location
                                    hoveringSuspectId = nearestSeatId(to: val.location, seatPoints: seatPoints)
                                }
                                .onEnded { val in
                                    let distToCenter = hypot(val.location.x - tableCenter.x, val.location.y - tableCenter.y)
                                    if hoveringSuspectId != nil || distToCenter < 220 {
                                        SoundManager.shared.play(.deskSlam, volume: 0.9)
                                        session.send(.presentLeverageCard(cardId: card.id, slogan: "看我拍到的照片！"))
                                        triggerSlamShake()
                                    }
                                    draggingCard = nil
                                    hoveringSuspectId = nil
                                }
                        )
                    }
                }
            }
            .frame(maxHeight: 62)

            // Physical Draggable Cotton Swab Reagent Tool!
            VStack(spacing: 1) {
                Text("🧪").font(.title3)
                Text("拖到血证").font(.system(size: 8.5, weight: .bold)).foregroundColor(.cyan)
            }
            .frame(width: 58, height: 54)
            .background(Color.teal.opacity(0.32))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.cyan, lineWidth: 1.5))
            .cornerRadius(7)
            .gesture(
                DragGesture(coordinateSpace: .named("roundtableSpace"))
                    .onChanged { val in
                        draggingSwab = true
                        swabLocation = val.location
                    }
                    .onEnded { val in
                        let distToCenter = hypot(val.location.x - tableCenter.x, val.location.y - tableCenter.y)
                        if distToCenter < 190,
                           let bloodEv = snapshot.roundtable?.presented.first(where: { $0.canTestBlood && $0.inspectionState == "none" }) {
                            session.send(.inspectEvidence(presentedId: bloodEv.id))
                        }
                        draggingSwab = false
                    }
            )

            // Quick courtroom action chips
            VStack(spacing: 4) {
                if me?.isDetective == true, snapshot.roundtable?.detectiveSearchUsed == false, let tid = selectedSuspectId {
                    Button("🔍 搜身") { session.send(.detectiveSearch(targetPlayerId: tid)) }
                        .font(.caption2.bold()).buttonStyle(.borderedProminent).tint(.purple)
                }
                HStack(spacing: 4) {
                    Button("弹劾") { session.send(.voteImpeachDetective) }
                        .font(.caption2).buttonStyle(.bordered)
                    Button("弃票") { session.send(.castVote(targetPlayerId: "skip")) }
                        .font(.caption2).buttonStyle(.bordered)
                }
            }
        }
        .padding(8)
        .background(Color.black.opacity(0.76))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.yellow.opacity(0.35), lineWidth: 1))
        .cornerRadius(10)
    }

    private func nearestSeatId(to pt: CGPoint, seatPoints: [CGPoint]) -> String? {
        var bestId: String? = nil
        var bestDist: CGFloat = 68
        for (idx, sp) in seatPoints.enumerated() where idx < snapshot.players.count {
            let d = hypot(pt.x - sp.x, pt.y - sp.y)
            if d < bestDist {
                bestDist = d
                bestId = snapshot.players[idx].id
            }
        }
        return bestId
    }

    private func triggerSlamShake() {
        withAnimation(.spring(response: 0.12, dampingFraction: 0.25)) { slamShake = 14 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { slamShake = 0 }
    }
}
