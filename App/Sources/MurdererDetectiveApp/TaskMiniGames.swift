import SwiftUI
import GameCore

// MARK: - Translucent Core-Task Micro-Games (World Keeps Ticking Behind!)

struct TaskMiniGameOverlay: View {
    let objective: SecretObjectiveDef
    let progress: Double
    let onAdvance: (_ delta: Double, _ sloppy: Bool) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("🖐 \(objective.title)")
                    .font(.system(.callout, design: .monospaced).bold())
                    .foregroundColor(.yellow)
                Spacer()
                Text("\(Int(min(1.0, progress) * 100))%")
                    .font(.system(.caption, design: .monospaced).bold())
                    .foregroundColor(.green)
                Button("收起") { onClose() }
                    .font(.caption2)
                    .buttonStyle(.bordered)
            }

            switch objective.kind {
            case .tamperClock:
                ClockDialMiniGame(onAdvance: onAdvance)
            case .burnItem:
                BurnPaperMiniGame(onAdvance: onAdvance)
            default:
                SafeLockMiniGame(taskTitle: objective.title, onAdvance: onAdvance)
            }

            ProgressView(value: min(1.0, progress))
                .tint(progress > 0.7 ? .green : .yellow)
        }
        .padding(14)
        .frame(width: 310)
        .background(Color(red: 0.08, green: 0.07, blue: 0.09).opacity(0.84))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.yellow.opacity(0.75), lineWidth: 1.8))
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.7), radius: 16)
    }
}

// 1. Drag Brass Clock Hand to Target Red Zone
struct ClockDialMiniGame: View {
    let onAdvance: (_ delta: Double, _ sloppy: Bool) -> Void
    @State private var angleDeg: Double = 25
    @State private var lastSentDeg: Double = 25
    @State private var hitSloppy: Bool = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(Color(red: 0.94, green: 0.90, blue: 0.80))
                    .frame(width: 148, height: 148)
                    .overlay(Circle().stroke(Color(red: 0.62, green: 0.45, blue: 0.22), lineWidth: 6))

                // Tick marks
                ForEach(0..<12, id: \.self) { i in
                    Rectangle()
                        .fill(Color.black.opacity(0.65))
                        .frame(width: 2.5, height: 10)
                        .offset(y: -60)
                        .rotationEffect(.degrees(Double(i) * 30))
                }

                // Target marker dot
                Circle()
                    .fill(Color.red.opacity(0.78))
                    .frame(width: 16, height: 16)
                    .offset(y: -52)
                    .rotationEffect(.degrees(210))

                // Draggable brass hand
                RoundedRectangle(cornerRadius: 2)
                    .fill(hitSloppy ? Color.red : Color(red: 0.16, green: 0.12, blue: 0.08))
                    .frame(width: 6, height: 56)
                    .offset(y: -24)
                    .rotationEffect(.degrees(angleDeg))

                Circle()
                    .fill(Color.yellow)
                    .frame(width: 12, height: 12)
            }
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let dx = value.location.x - 74
                        let dy = value.location.y - 74
                        let rad = atan2(dx, -dy)
                        let deg = (rad * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
                        let delta = abs(deg - lastSentDeg)
                        angleDeg = deg
                        if delta >= 18 && delta <= 140 {
                            let overshot = abs(deg - 210) > 135 && abs(deg - 210) < 175
                            hitSloppy = overshot
                            lastSentDeg = deg
                            onAdvance(0.14, overshot)
                        }
                    }
            )
            Text("拖动表针拨向红点（拨太猛会发出咔哒声）")
                .font(.caption2)
                .foregroundColor(hitSloppy ? .red : .white.opacity(0.8))
        }
    }
}

// 2. Drag Paper Document Near Flickering Flame
struct BurnPaperMiniGame: View {
    let onAdvance: (_ delta: Double, _ sloppy: Bool) -> Void
    @State private var paperOffset: CGSize = CGSize(width: 0, height: -52)
    @State private var tooDeep: Bool = false
    @State private var lastTick: Date = .distantPast

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.black.opacity(0.65))
                    .frame(width: 240, height: 146)

                // Flame core
                VStack(spacing: 0) {
                    Spacer()
                    ZStack {
                        Circle()
                            .fill(Color.orange.opacity(0.38))
                            .frame(width: 96, height: 64)
                        Text("🔥")
                            .font(.system(size: tooDeep ? 54 : 42))
                    }
                    .offset(y: 6)
                }
                .frame(height: 146)

                // Draggable paper sheet
                RoundedRectangle(cornerRadius: 4)
                    .fill(tooDeep ? Color(red: 0.36, green: 0.28, blue: 0.24) : Color(red: 0.96, green: 0.92, blue: 0.80))
                    .overlay(Text("📜 密档").font(.caption2.bold()).foregroundColor(.black))
                    .frame(width: 72, height: 48)
                    .offset(paperOffset)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                let ny = max(-52, min(46, -52 + value.translation.height))
                                let nx = max(-74, min(74, value.translation.width))
                                paperOffset = CGSize(width: nx, height: ny)
                                let inFlame = ny > -8
                                let deepCore = ny > 24
                                tooDeep = deepCore
                                let now = Date()
                                if inFlame && now.timeIntervalSince(lastTick) >= 0.22 {
                                    lastTick = now
                                    onAdvance(deepCore ? 0.22 : 0.14, deepCore)
                                }
                            }
                    )
            }
            Text(tooDeep ? "⚠️ 太深了！黑烟蹿起来了！" : "拖着密档凑到火苗边缘烤着烧")
                .font(.caption2.bold())
                .foregroundColor(tooDeep ? .orange : .white.opacity(0.8))
        }
    }
}

// 3. Tactile Brass Tumbler Dial (Stash / Deliver / Shoes / Fusebox)
struct SafeLockMiniGame: View {
    let taskTitle: String
    let onAdvance: (_ delta: Double, _ sloppy: Bool) -> Void
    @State private var knobOffset: CGFloat = -78
    @State private var lastProgressStep: Int = 0
    @State private var slipped: Bool = false

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.black.opacity(0.6))
                    .frame(width: 224, height: 44)
                // Sweet-spot notch markers
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.green.opacity(0.32))
                    .frame(width: 54, height: 34)
                    .offset(x: 112)
                RoundedRectangle(cornerRadius: 6)
                    .fill(slipped ? Color.red : Color.yellow)
                    .overlay(Text("🔑").font(.callout))
                    .frame(width: 42, height: 34)
                    .offset(x: knobOffset + 91)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                let clamped = max(-84, min(84, -78 + value.translation.width))
                                knobOffset = clamped
                                let step = Int((clamped + 84) / 28)
                                if step > lastProgressStep {
                                    lastProgressStep = step
                                    let overshot = clamped > 68
                                    slipped = overshot
                                    onAdvance(0.22, overshot)
                                }
                            }
                            .onEnded { _ in
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) {
                                    knobOffset = -78
                                    lastProgressStep = 0
                                }
                            }
                    )
            }
            Text(slipped ? "⚠️ 咔哒！拨过头响了一声！" : "把钥匙滑过绿区，多来回拧几下完成「\(taskTitle)」")
                .font(.caption2)
                .foregroundColor(slipped ? .red : .white.opacity(0.8))
        }
    }
}
