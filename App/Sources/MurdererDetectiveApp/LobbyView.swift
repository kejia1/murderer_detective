import SwiftUI
import Network
import GameCore
import GameNet

struct LobbyView: View {
    @ObservedObject var session: GameSessionController
    @State private var playerName: String = "神秘房客"
    @State private var hostAddress: String = "127.0.0.1"
    @State private var portText: String = "47890"
    @State private var autoFillBots: Bool = true

    var body: some View {
        HStack(spacing: 28) {
            // Left: Title & Room Creation
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    if let logo = loadLogoImage() {
                        Image(nsImage: logo)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 72, height: 72)
                            .shadow(color: .black.opacity(0.6), radius: 8, y: 3)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("《凶手查案》")
                            .font(.system(size: 36, weight: .heavy, design: .monospaced))
                            .foregroundColor(Color(red: 0.96, green: 0.84, blue: 0.45))
                        Text("多人联机像素推理 · 全员心里有鬼 · 物理级栽赃")
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundColor(.gray)
                    }
                }

                Divider().overlay(Color.white.opacity(0.15))

                HStack {
                    Text("你的昵称")
                        .font(.system(.body, design: .monospaced))
                    TextField("输入昵称", text: $playerName)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 190)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("选择剧本场景")
                        .font(.system(.callout, design: .monospaced).bold())
                        .foregroundColor(Color(red: 0.96, green: 0.84, blue: 0.45))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(session.scenarioSummaries) { item in
                                scenarioCoverCard(item)
                            }
                            comingSoonCard(title: "跨海卧铺火车", subtitle: "隧道停电 · 急刹锁门 · 即将开放")
                        }
                        .padding(.vertical, 2)
                    }
                }

                HStack {
                    Text("监听端口")
                        .font(.system(.body, design: .monospaced))
                    TextField("47890", text: $portText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 96)
                    Toggle("空位补 AI 假人", isOn: $autoFillBots)
                        .font(.system(.callout, design: .monospaced))
                }

                if let err = session.errorMessage {
                    Text("⚠️ \(err)")
                        .font(.caption)
                        .foregroundColor(.red)
                }

                if session.mode == .disconnected {
                    VStack(spacing: 10) {
                        Button {
                            let port = UInt16(portText) ?? 47890
                            session.hostRoom(playerName: playerName, port: port, fillWithBotsImmediately: true)
                        } label: {
                            Label("一键开黑试玩（1 真人 + 5 AI）", systemImage: "play.fill")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.78, green: 0.25, blue: 0.22))

                        Button {
                            let port = UInt16(portText) ?? 47890
                            session.hostRoom(playerName: playerName, port: port, fillWithBotsImmediately: false)
                        } label: {
                            Label("创建多人联机房间（等待好友加入）", systemImage: "network")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered)
                    }
                } else if session.mode == .hosting, let snap = session.snapshot {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("📡 房主房间已开启 · 端口 \(session.hostingPort)")
                            .font(.system(.callout, design: .monospaced).bold())
                            .foregroundColor(.green)
                        Text("已入座玩家（\(snap.players.count) / 6）：")
                            .font(.caption).foregroundColor(.gray)
                        ForEach(snap.players) { p in
                            Text("• \(p.displayName)\(p.isHost ? " [房主]" : "")\(p.isBot ? " [AI]" : "")")
                                .font(.system(.callout, design: .monospaced))
                        }
                        HStack {
                            Button("开始游戏") {
                                session.send(.startMatch(fillWithBots: autoFillBots))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                            Button(session.voice.isMicMuted ? "🎙 开启语音" : "🔇 关闭语音") {
                                session.voice.toggleMic()
                            }
                            .buttonStyle(.bordered)
                            Button("关闭房间") {
                                session.disconnect()
                            }
                            .buttonStyle(.bordered)
                        }
                        Text(session.voice.statusText).font(.caption2).foregroundColor(.cyan)
                    }
                    .padding(12)
                    .background(Color.black.opacity(0.35))
                    .cornerRadius(8)
                } else if session.mode == .connectedClient, let snap = session.snapshot {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("✅ 已加入房间，等待房主开始（\(snap.players.count) / 6）")
                            .foregroundColor(.green)
                        ForEach(snap.players) { p in
                            Text("• \(p.displayName)\(p.isHost ? " [房主]" : "")")
                                .font(.system(.callout, design: .monospaced))
                        }
                        Button("离开房间") { session.disconnect() }
                            .buttonStyle(.bordered)
                    }
                    .padding(12)
                    .background(Color.black.opacity(0.35))
                    .cornerRadius(8)
                }
            }
            .frame(maxWidth: 540)

            // Right: Join Online / LAN Rooms
            VStack(alignment: .leading, spacing: 16) {
                Text("加入联机房间")
                    .font(.system(.title3, design: .monospaced).bold())
                    .foregroundColor(.white)

                GroupBox("局域网自动发现（Bonjour）") {
                    if session.discoveredResults.isEmpty {
                        Text("正在搜索同 Wi-Fi / 本机开启的房间…\n（你也可以直接再开一个 App 窗口测试双人联机）")
                            .font(.caption)
                            .foregroundColor(.gray)
                            .padding(.vertical, 12)
                    } else {
                        ScrollView {
                            VStack(spacing: 8) {
                                ForEach(session.discoveredResults, id: \.self) { result in
                                    HStack {
                                        Text(describe(result))
                                            .font(.system(.callout, design: .monospaced))
                                        Spacer()
                                        Button("加入") {
                                            session.joinDiscoveredRoom(result, playerName: playerName)
                                        }
                                        .buttonStyle(.borderedProminent)
                                    }
                                    .padding(6)
                                    .background(Color.white.opacity(0.05))
                                    .cornerRadius(6)
                                }
                            }
                        }
                        .frame(maxHeight: 160)
                    }
                }

                GroupBox("直连 IP / 公网地址（支持 Tailscale / 端口转发）") {
                    VStack(spacing: 10) {
                        HStack {
                            TextField("房主 IP 或域名", text: $hostAddress)
                                .textFieldStyle(.roundedBorder)
                            TextField("端口", text: $portText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 76)
                        }
                        Button {
                            let port = UInt16(portText) ?? 47890
                            session.joinRoom(host: hostAddress, port: port, playerName: playerName)
                        } label: {
                            Label("直接连接", systemImage: "arrow.right.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(session.mode != .disconnected)
                    }
                    .padding(6)
                }

                GroupBox("操作按键说明（全键盘触发，无需鼠标点动作）") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("• ↑↓←→ 方向键（兼容 WASD）：移动（跟随金色箭头前往任务）")
                        Text("• F / E 键：开始或继续秘密任务、拾取/擦痕/机关交互")
                        Text("• Space 躲衣柜 · G 偷塞口袋 · Q 擦袖口血迹 · L 锁门")
                        Text("• Esc 假装路过（保留任务进度） · M 开关语音麦 · R 摇铃开庭 · K 绝境灭口")
                        Text("• ⚠️ 任务执行时若有人进入同一房间/视线，进度将自动暂停！")
                        Text("• 右上角「日志」可随时查看实时运行日志方便排查 Bug")
                    }
                    .font(.caption)
                    .foregroundColor(.gray)
                }
            }
            .frame(maxWidth: 460)
        }
        .padding(38)
    }

    private func describe(_ result: NWBrowser.Result) -> String {
        if case .service(let name, _, _, _) = result.endpoint {
            return name
        }
        return "\(result.endpoint)"
    }

    private func loadLogoImage() -> NSImage? {
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("logo.png"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("assets/logo.png"),
            URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("assets/logo.png")
        ]
        for case let url? in candidates where FileManager.default.fileExists(atPath: url.path) {
            return NSImage(contentsOf: url)
        }
        return nil
    }

    @ViewBuilder
    private func scenarioCoverCard(_ item: ScenarioSummary) -> some View {
        let isSelected = (session.selectedScenarioID == item.id)
        Button {
            session.selectedScenarioID = item.id
        } label: {
            ZStack(alignment: .bottomLeading) {
                if let url = item.coverURL, let cover = NSImage(contentsOf: url) {
                    Image(nsImage: cover)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 292, height: 164)
                        .clipped()
                } else {
                    LinearGradient(
                        colors: [Color(red: 0.14, green: 0.16, blue: 0.24), Color(red: 0.28, green: 0.14, blue: 0.16)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(width: 292, height: 164)
                    .overlay(
                        Text("🏚")
                            .font(.system(size: 46))
                    )
                }

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.45), Color.black.opacity(0.90)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        if isSelected {
                            Text("✓ 已选")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.yellow)
                                .foregroundColor(.black)
                                .cornerRadius(4)
                        }
                        Text("\(item.minPlayers)-\(item.maxPlayers)人")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.65))
                            .foregroundColor(.white)
                            .cornerRadius(4)
                        Text("\(Int(item.matchDurationSec / 60))分钟")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.65))
                            .foregroundColor(.white)
                            .cornerRadius(4)
                        Text("\(item.taskCount)随机任务")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.red.opacity(0.72))
                            .foregroundColor(.white)
                            .cornerRadius(4)
                    }
                    Text(item.title)
                        .font(.system(size: 16, weight: .heavy, design: .monospaced))
                        .foregroundColor(.white)
                    Text(item.subtitle)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.white.opacity(0.8))
                        .lineLimit(1)
                }
                .padding(10)
            }
            .frame(width: 292, height: 164)
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? Color.yellow : Color.white.opacity(0.22), lineWidth: isSelected ? 3 : 1)
            )
            .shadow(color: isSelected ? Color.yellow.opacity(0.35) : .black.opacity(0.5), radius: isSelected ? 10 : 5)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func comingSoonCard(title: String, subtitle: String) -> some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [Color(red: 0.11, green: 0.13, blue: 0.18), Color(red: 0.08, green: 0.09, blue: 0.12)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .overlay(
                VStack(spacing: 4) {
                    Text("🚂")
                        .font(.system(size: 32))
                        .opacity(0.45)
                    Text("敬请期待")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(.gray)
                }
            )

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.65))
                Text(subtitle)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }
            .padding(10)
        }
        .frame(width: 196, height: 164)
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
        )
    }
}
