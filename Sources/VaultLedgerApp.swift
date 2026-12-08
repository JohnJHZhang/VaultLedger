import SwiftUI
import AppKit
import UserNotifications

@main
struct VaultLedgerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup("VaultLedger") {
            RootView()
                .environmentObject(store)
                .frame(minWidth: 1080, minHeight: 700)
                .preferredColorScheme(.light)
        }
        .defaultSize(width: 1240, height: 800)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .appInfo) {
                Button("关于 VaultLedger") { showAbout() }
            }
            CommandGroup(after: .appInfo) {
                Button("锁定账本") { store.lock() }
                    .keyboardShortcut("l", modifiers: [.command, .shift])
            }
        }
    }

    private func showAbout() {
        let credits = NSAttributedString(
            string: "加密个人记账 · 本地优先\n\n作者 \(store.authorID)\n版本 \(store.appVersion)\n\nAES-256-GCM · PBKDF2-HMAC-SHA512",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: NSColor.secondaryLabelColor
            ])
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "VaultLedger",
            .applicationVersion: store.appVersion,
            .version: "",
            .credits: credits
        ])
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct RootView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            if store.session == nil {
                AuthView()
                    .transition(.opacity)
            } else {
                MainShell()
                    .transition(.opacity)
            }
        }
        .frame(minWidth: 1080, minHeight: 700)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        // 统一在启动时申请一次通知权限，避免每条告警反复弹授权框
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }

        DispatchQueue.main.async {
            for window in NSApp.windows {
                window.titlebarAppearsTransparent = true
                window.titleVisibility = .hidden
                window.isMovableByWindowBackground = true
                window.backgroundColor = NSColor(calibratedRed: 0.953, green: 0.969, blue: 0.992, alpha: 1)
                window.minSize = NSSize(width: 1080, height: 700)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
