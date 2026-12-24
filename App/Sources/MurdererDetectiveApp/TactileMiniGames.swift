import SwiftUI
import GameCore
import GameRender

// MARK: - 1. Translucent Fake-Blood Smearing Workbench (World Stays Live!)

struct FakeBloodWorkbenchView: View {
    let item: EvidenceItem
    let onFinish: (_ overApplied: Bool) -> Void
    let onCancel: () -> Void

    @State private var packetOffset: CGSize = .zero
    @State private var lastDragPos: CGPoint? = nil
    @State private var smearProgress: Double = 0.0
    @State private var burstTriggered: Bool = false
    @State private var splashOffsets: [CGSize] = []

    private var inSweetSpot: Bool {
        smearProgress >= 0.65 && smearProgress <= 1.0
    }

    private var statusText: String {
        if burstTriggered {
            return "💦 噗嗤！糖浆挤爆了！手心沾满粉色糖浆破绽！"
        } else if inSweetSpot {
            return "✨ 刚刚好！松手或点「完成」即可！"
        } else if smearProgress > 0.05 {
            return "继续在「\(item.name)」上来回拖动抹匀…（别超红线！）"
        } else {
            return "按住粉色血包，在道具上来回蹭抹伪造血迹"
        }
    }

    private var gaugeColor: Color {
        if burstTriggered { return Color(red: 1.0, green: 0.36, blue: 0.55) }
        if inSweetSpot { return .green }
        return .orange
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("🧪 抹假血工作台（背后世界仍在运行！）")
                    .font(.system(.callout, design: .monospaced).bold())
                    .foregroundColor(.yellow)
                Spacer()
                Button("取消") { onCancel() }
                    .font(.caption)
                    .buttonStyle(.bordered)
            }

            // Interactive Smearing Canvas
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.black.opacity(0.55))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(gaugeColor.opacity(0.85), lineWidth: 2))

                // Item target pad
                VStack(spacing: 6) {
                    Image(nsImage: nsImageFromItem(item))
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 72, height: 72)
                        .overlay(
                            Circle()
                                .fill(burstTriggered ? Color(red: 1.0, green: 0.36, blue: 0.55).opacity(0.75) : Color.red.opacity(min(0.65, smearProgress * 0.68)))
                                .scaleEffect(burstTriggered ? 1.25 : max(0.2, smearProgress))
                        )
                    Text(item.name)
                        .font(.system(.caption, design: .monospaced).bold())
                        .foregroundColor(.white)
                }

                // Syrup burst droplets when over-applied
                if burstTriggered {
                    ForEach(Array(splashOffsets.enumerated()), id: \.offset) { _, off in
                        Circle()
                            .fill(Color(red: 1.0, green: 0.36, blue: 0.55))
                            .frame(width: 14, height: 14)
                            .offset(off)
                    }
                }

                // Draggable Fake-Blood Packet
                VStack(spacing: 2) {
                    Text("🩸")
                        .font(.system(size: 32))
                    Text("假血包")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.pink.opacity(0.85))
                        .cornerRadius(3)
                }
                .offset(packetOffset)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard !burstTriggered else { return }
                            let cur = value.location
                            packetOffset = CGSize(
                                width: max(-110, min(110, value.translation.width)),
                                height: max(-58, min(58, value.translation.height))
                            )
                            if let prev = lastDragPos {
                                let delta = hypot(cur.x - prev.x, cur.y - prev.y)
                                // Only fill gauge when dragging near the center item pad
                                if hypot(packetOffset.width, packetOffset.height) < 92 {
                                    smearProgress = min(1.3, smearProgress + delta * 0.0028)
                                    if smearProgress > 1.0 && !burstTriggered {
                                        triggerSyrupBurst()
                                    }
                                }
                            }
                            lastDragPos = cur
                        }
                        .onEnded { _ in
                            lastDragPos = nil
                            if inSweetSpot && !burstTriggered {
                                SoundManager.shared.play(.click, volume: 0.8)
                                onFinish(false)
                            }
                        }
                )
            }
            .frame(width: 340, height: 164)

            // Smear Gauge with Sweet-Spot Marker
            VStack(alignment: .leading, spacing: 4) {
                GeometryReader { geo in
                    let w = geo.size.width
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.white.opacity(0.14))
                        // Green sweet-spot window (0.65 ... 1.0 of 1.3 scale)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.green.opacity(0.32))
                            .frame(width: w * (0.35 / 1.3))
                            .offset(x: w * (0.65 / 1.3))
                        // Current fill bar
                        RoundedRectangle(cornerRadius: 4)
                            .fill(gaugeColor)
                            .frame(width: max(4, w * CGFloat(min(1.0, smearProgress / 1.3))))
                        // Over-apply red line at 1.0
                        Rectangle()
                            .fill(Color.red)
                            .frame(width: 2)
                            .offset(x: w * (1.0 / 1.3))
                    }
                }
                .frame(height: 14)

                Text(statusText)
                    .font(.caption.bold())
                    .foregroundColor(burstTriggered ? Color(red: 1.0, green: 0.55, blue: 0.72) : (inSweetSpot ? .green : .orange))
            }

            HStack(spacing: 10) {
                if burstTriggered {
                    Button("认栽拿着爆浆假凶器") {
                        onFinish(true)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.pink)
                } else {
                    Button("完成涂抹") {
                        let over = smearProgress > 1.0
                        if over {
                            SoundManager.shared.play(.squirtSyrup, volume: 0.9)
                        } else {
                            SoundManager.shared.play(.click, volume: 0.8)
                        }
                        onFinish(over)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(inSweetSpot ? .green : .orange)
                    .disabled(smearProgress < 0.25)
                }
            }
        }
        .padding(16)
        .frame(width: 380)
        .background(Color(red: 0.08, green: 0.09, blue: 0.13).opacity(0.86))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(gaugeColor.opacity(0.9), lineWidth: 2))
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.75), radius: 18)
    }

    private func triggerSyrupBurst() {
        burstTriggered = true
        splashOffsets = [
            CGSize(width: -62, height: -34),
            CGSize(width: 58, height: -42),
            CGSize(width: -48, height: 38),
            CGSize(width: 72, height: 24),
            CGSize(width: -12, height: -52),
            CGSize(width: 22, height: 48)
        ]
        SoundManager.shared.play(.squirtSyrup, volume: 0.95)
    }

    private func nsImageFromItem(_ item: EvidenceItem) -> NSImage {
        let tex = PixelArtFactory.makeItemTexture(colorHex: item.colorHex, kind: item.kind)
        return NSImage(cgImage: tex.cgImage(), size: NSSize(width: 48, height: 48))
    }
}

// MARK: - 2. Polaroid Sticker Tamper Table

struct PolaroidTamperTableView: View {
    let card: LeverageCard
    let role: RoleDef?
    let roomNames: [String]
    let onApply: (_ fakeRoomName: String?, _ fakeActLabel: String?, _ offsetX: Double, _ offsetY: Double, _ rotation: Double) -> Void
    let onCancel: () -> Void

    private static let actPresets: [String] = [
        "偷藏真凶器！",
        "刚抹完地血！",
        "鬼祟拨慢挂钟！",
        "偷偷拉电闸！",
        "翻别人行李箱！"
    ]

    @State private var selectedFakeRoom: String
    @State private var selectedFakeAct: String
    @State private var stickerOffsetX: Double = 0
    @State private var stickerOffsetY: Double = 0
    @State private var stickerRotation: Double = 0

    init(
        card: LeverageCard,
        role: RoleDef?,
        roomNames: [String],
        onApply: @escaping (String?, String?, Double, Double, Double) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.card = card
        self.role = role
        self.roomNames = roomNames
        self.onApply = onApply
        self.onCancel = onCancel
        _selectedFakeRoom = State(initialValue: card.fakeRoomName ?? roomNames.first(where: { $0 != card.roomName }) ?? card.roomName)
        _selectedFakeAct = State(initialValue: card.fakeActLabel ?? Self.actPresets.first ?? card.looksSuspiciousBecause)
        _stickerOffsetX = State(initialValue: card.stickerOffsetX)
        _stickerOffsetY = State(initialValue: card.stickerOffsetY)
        _stickerRotation = State(initialValue: card.stickerRotation)
    }

    private var isSloppy: Bool {
        abs(stickerOffsetX) > 10 || abs(stickerOffsetY) > 10 || abs(stickerRotation) > 8
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("✂️ 拍立得贴纸造假台")
                    .font(.system(.callout, design: .monospaced).bold())
                    .foregroundColor(.yellow)
                Spacer()
                Button("取消") { onCancel() }
                    .font(.caption)
                    .buttonStyle(.bordered)
            }

            HStack(spacing: 16) {
                // Enlarged Polaroid with Draggable Sticker!
                ZStack {
                    Image(nsImage: PixelArtFactory.makePolaroidImage(
                        role: role,
                        stains: card.targetStains,
                        roomName: card.roomName,
                        clockText: card.clockTimeText,
                        suspiciousAct: card.looksSuspiciousBecause
                    ))
                    .resizable()
                    .frame(width: 210, height: 244)
                    .cornerRadius(6)
                    .shadow(radius: 8)

                    // Physical fake paper sticker placed over the caption strip at bottom!
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(card.clockTimeText) \(selectedFakeRoom)")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundColor(Color(red: 0.14, green: 0.11, blue: 0.09))
                        Text(selectedFakeAct)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(Color(red: 0.72, green: 0.11, blue: 0.11))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(width: 186, alignment: .leading)
                    .background(Color(red: 0.98, green: 0.95, blue: 0.80))
                    .overlay(Rectangle().stroke(Color(red: 0.78, green: 0.65, blue: 0.36), lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.35), radius: 3, x: 1, y: 2)
                    .offset(x: stickerOffsetX, y: 92 + stickerOffsetY)
                    .rotationEffect(.degrees(stickerRotation))
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                stickerOffsetX = max(-38, min(38, value.translation.width))
                                stickerOffsetY = max(-28, min(28, value.translation.height))
                            }
                    )
                }
                .frame(width: 230, height: 260)

                // Sticker controls
                VStack(alignment: .leading, spacing: 10) {
                    Text("原片真实记录：")
                        .font(.caption2.bold()).foregroundColor(.gray)
                    Text("[\(card.roomName)] \(card.looksSuspiciousBecause)")
                        .font(.caption2).foregroundColor(.white.opacity(0.75))

                    Divider()

                    Text("假房间贴纸")
                        .font(.caption.bold()).foregroundColor(.yellow)
                    Picker("假房间", selection: $selectedFakeRoom) {
                        ForEach(roomNames, id: \.self) { rn in
                            Text(rn).tag(rn)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 185)

                    Text("假罪名贴纸")
                        .font(.caption.bold()).foregroundColor(.yellow)
                    Picker("假罪名", selection: $selectedFakeAct) {
                        ForEach(Self.actPresets, id: \.self) { act in
                            Text(act).tag(act)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 185)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("贴纸角度：\(Int(stickerRotation))°（拖动左侧贴纸微调位置）")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.85))
                        Slider(value: $stickerRotation, in: -25...25)
                            .frame(width: 185)
                    }

                    Button("对齐贴纸归零") {
                        withAnimation(.spring(response: 0.2, dampingFraction: 0.6)) {
                            stickerOffsetX = 0
                            stickerOffsetY = 0
                            stickerRotation = 0
                        }
                    }
                    .font(.caption2)
                    .buttonStyle(.bordered)

                    Text(isSloppy ? "⚠️ 贴歪了！原字边缘露出，且更容易蹭上墨水！" : "✅ 贴合严密，圆桌不撕胶带很难看穿！")
                        .font(.caption2.bold())
                        .foregroundColor(isSloppy ? .orange : .green)
                }
            }

            HStack {
                Spacer()
                Button("✂️ 贴上假贴纸完成 P 图！") {
                    SoundManager.shared.play(.click, volume: 0.85)
                    onApply(selectedFakeRoom, selectedFakeAct, stickerOffsetX, stickerOffsetY, stickerRotation)
                }
                .buttonStyle(.borderedProminent)
                .tint(.pink)
            }
        }
        .padding(16)
        .frame(width: 485)
        .background(Color(red: 0.08, green: 0.09, blue: 0.13).opacity(0.92))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.pink.opacity(0.85), lineWidth: 2))
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.8), radius: 20)
    }
}

// MARK: - 3. Dramatic 1.5s Roundtable Inspection Reveal Overlay

struct EvidenceInspectOverlay: View {
    let reveal: InspectionReveal

    @State private var phase: Double = 0.0
    @State private var stamped: Bool = false

    private var isFake: Bool {
        reveal.result == "fakeBlood" || reveal.result == "forgedPhoto"
    }

    private var resultColor: Color {
        switch reveal.result {
        case "fakeBlood": return Color(red: 1.0, green: 0.36, blue: 0.62)
        case "trueBlood": return Color(red: 0.72, green: 0.06, blue: 0.10)
        case "forgedPhoto": return .orange
        default: return .green
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            Text(reveal.mode == "bloodTest" ? "🧪 圆桌紧急血迹试剂检测…" : "✂️ 当庭撕开拍立得贴纸…")
                .font(.system(.headline, design: .monospaced).bold())
                .foregroundColor(.yellow)

            Text("\(reveal.inspectorName) 正在当庭查验「\(reveal.itemName)」")
                .font(.caption.bold())
                .foregroundColor(.white.opacity(0.85))

            if reveal.mode == "bloodTest" {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.white.opacity(0.9))
                        .frame(width: 240, height: 48)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(phase < 0.7 ? Color.gray.opacity(0.45) : resultColor)
                        .frame(width: max(18, 220 * CGFloat(phase)), height: 34)
                    Text(phase < 0.7 ? "棉签显色中…" : (reveal.result == "fakeBlood" ? "亮粉色 = 假血糖浆!!" : "暗红色 = 真血实锤!!"))
                        .font(.system(.callout, design: .monospaced).bold())
                        .foregroundColor(phase < 0.7 ? .black : .white)
                }
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(red: 0.94, green: 0.92, blue: 0.87))
                        .frame(width: 260, height: 64)
                    Text(reveal.trueDetail ?? "真实底片内容")
                        .font(.system(.caption, design: .monospaced).bold())
                        .foregroundColor(.black)
                        .padding(.horizontal, 12)
                    // Top fake sticker peeling off sideways!
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(red: 0.98, green: 0.92, blue: 0.65))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.brown, lineWidth: 1.5))
                        .overlay(Text(reveal.fakeDetail ?? "覆盖贴纸").font(.caption2.bold()).foregroundColor(.red))
                        .frame(width: 248, height: 50)
                        .offset(x: CGFloat(phase * 185), y: CGFloat(-phase * 34))
                        .rotationEffect(.degrees(phase * 24))
                        .opacity(max(0.0, 1.0 - phase * 0.85))
                }
            }

            if stamped {
                VStack(spacing: 4) {
                    Text(reveal.headline)
                        .font(.system(.title3, design: .monospaced).bold())
                        .foregroundColor(.white)
                    if let d = reveal.trueDetail {
                        Text(d).font(.caption.bold()).foregroundColor(.yellow)
                    }
                    if let f = reveal.fakeDetail {
                        Text(f).font(.caption2.bold()).foregroundColor(.pink)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(resultColor.opacity(0.92))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.yellow, lineWidth: 3))
                .cornerRadius(8)
                .scaleEffect(stamped ? 1.0 : 0.6)
                .rotationEffect(.degrees(isFake ? -3 : 2))
            }
        }
        .padding(22)
        .frame(width: 390)
        .background(Color.black.opacity(0.90))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(stamped ? resultColor : Color.yellow, lineWidth: 3))
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.9), radius: 26)
        .onAppear {
            if reveal.mode == "bloodTest" {
                SoundManager.shared.play(.reagentFizz, volume: 0.88)
            } else {
                SoundManager.shared.play(.tapeRip, volume: 0.92)
            }
            withAnimation(.easeInOut(duration: 0.95)) {
                phase = 1.0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
                withAnimation(.spring(response: 0.16, dampingFraction: 0.4)) {
                    stamped = true
                }
                SoundManager.shared.play(isFake ? .badgeShatter : .deskSlam, volume: 0.92)
            }
        }
    }
}

// MARK: - 4. Slim Diegetic Ghost / Jailed Pill (All Aiming & Door Tugs Happen Directly on Map!)

struct GhostToyHUDView: View {
    let me: PlayerView
    let carriedItems: [EvidenceItem]
    @Binding var selectedNoteIndex: Int
    let onBoo: () -> Void
    let onPlaceBet: (_ kind: GhostBetKind) -> Void
    let onVentPass: (_ itemId: String) -> Void

    private static let noteLabels = [
        "背后有人",
        "血袖警告",
        "装好人!"
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(me.status == .jailed ? "⛓ 禁闭搞事" : "👻 幽灵捣乱")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(red: 0.88, green: 0.72, blue: 1.0))
                Text("捣乱值 \(me.ghostPrankPoints)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(.yellow)
                Spacer()
                Button("👻 扑吓 [B]") {
                    SoundManager.shared.play(.ghostBoo, volume: 0.85)
                    onBoo()
                }
                .font(.caption2.bold())
                .buttonStyle(.borderedProminent)
                .tint(.indigo)
            }

            // Direct-on-map instructions (no sliders, no door dropdown!)
            Text("🖱 地图拖拽 = 拉弹弓甩纸飞机 · 按住门板 = 死拉拔河")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundColor(.white.opacity(0.82))

            HStack(spacing: 4) {
                Text("纸条:").font(.caption2).foregroundColor(.gray)
                ForEach(Array(Self.noteLabels.enumerated()), id: \.offset) { idx, label in
                    Button(label) {
                        selectedNoteIndex = idx
                        SoundManager.shared.play(.click, volume: 0.6)
                    }
                    .font(.system(size: 9.5, weight: .bold))
                    .buttonStyle(.borderedProminent)
                    .tint(selectedNoteIndex == idx ? .purple : .gray.opacity(0.35))
                }
            }

            HStack(spacing: 4) {
                Text("🔮:").font(.caption2)
                ForEach(GhostBetKind.allCases) { kind in
                    let isChosen = (me.ghostBet?.kind == kind)
                    Button(kind.title) {
                        SoundManager.shared.play(.click, volume: 0.7)
                        onPlaceBet(kind)
                    }
                    .font(.system(size: 9, weight: .bold))
                    .buttonStyle(.borderedProminent)
                    .tint(isChosen ? .green : .gray.opacity(0.35))
                }
            }

            if me.status == .jailed && !carriedItems.isEmpty {
                HStack(spacing: 4) {
                    Text("🕳 甩赃:").font(.caption2.bold()).foregroundColor(.orange)
                    ForEach(carriedItems.prefix(2)) { item in
                        Button(item.name) {
                            SoundManager.shared.play(.click, volume: 0.7)
                            onVentPass(item.id)
                        }
                        .font(.caption2)
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: 340)
        .background(Color(red: 0.09, green: 0.05, blue: 0.14).opacity(0.82))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.purple.opacity(0.75), lineWidth: 1.5))
        .cornerRadius(10)
        .shadow(color: .black.opacity(0.65), radius: 10)
    }
}
