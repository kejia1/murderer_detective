import SwiftUI
import AppKit
import GameCore
import GameNet

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        GameLogger.shared.info("APP", "应用启动完成，日志路径: \(GameLogger.shared.logFileURL.path)")
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            for window in NSApp.windows {
                window.makeKeyAndOrderFront(nil)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct MurdererDetectiveApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var session = GameSessionController()

    var body: some Scene {
        WindowGroup("《凶手查案》多人联机版") {
            RootView(session: session)
                .frame(minWidth: 1120, minHeight: 720)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 1260, height: 800)
    }
}

struct RootView: View {
    @ObservedObject var session: GameSessionController

    var body: some View {
        ZStack {
            Color(red: 0.06, green: 0.07, blue: 0.10).ignoresSafeArea()

            if let snap = session.snapshot, let scenario = session.scenario, snap.phase != .lobby {
                switch snap.phase {
                case .introElectDetective:
                    IntroElectionView(session: session, snapshot: snap, scenario: scenario)
                case .freeRoam:
                    GameContainerView(session: session, snapshot: snap, scenario: scenario)
                case .roundtable:
                    RoundtableView(session: session, snapshot: snap, scenario: scenario)
                case .replaySummary:
                    ReplaySummaryView(session: session, snapshot: snap, scenario: scenario)
                case .lobby:
                    LobbyView(session: session)
                }
            } else {
                LobbyView(session: session)
            }

            if let toast = session.statusToast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(.callout, design: .monospaced).bold())
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.84))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.yellow.opacity(0.75), lineWidth: 1.5))
                        .foregroundColor(.yellow)
                        .padding(.bottom, 22)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.18), value: session.statusToast)
    }
}
