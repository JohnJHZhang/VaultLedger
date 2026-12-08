import SwiftUI
import AppKit
import Foundation

// 离线渲染各页面快照，用于 UI 校验（不参与 App 打包）
@MainActor
func snapshot<V: View>(_ view: V, name: String, size: CGSize) {
    let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
    host.frame = CGRect(origin: .zero, size: size)

    // 放进真实窗口，AppKit 控件（SecureField / DatePicker / Picker）才能真正布局
    let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -8000, y: -8000), size: size),
                          styleMask: [.borderless],
                          backing: .buffered,
                          defer: false)
    window.contentView = host
    window.orderFrontRegardless()

    for _ in 0..<6 {
        host.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.03))
    }

    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
        print("FAIL \(name)"); window.close(); return
    }
    host.cacheDisplay(in: host.bounds, to: rep)
    if let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: "/tmp/vlshots/\(name).png"))
        print("OK \(name)")
    } else {
        print("FAIL \(name)")
    }
    window.close()
}

@MainActor
func runAll() {
    try? FileManager.default.createDirectory(atPath: "/tmp/vlshots", withIntermediateDirectories: true)

    // 强制使用隔离目录，绝不动真实账本数据
    if ProcessInfo.processInfo.environment["VL_ROOT"] == nil {
        setenv("VL_ROOT", "/tmp/vl_snapshot_root", 1)
    }
    try? FileManager.default.removeItem(atPath: ProcessInfo.processInfo.environment["VL_ROOT"] ?? "")
    try? AppPaths.ensure()

    NSApplication.shared.setActivationPolicy(.accessory)

    let store = AppStore()
    for a in store.accounts { store.deleteAccount(a) }
    try? store.createAccount(name: "John 的账本", password: "123456")
    store.seedDemoData()

    let size = CGSize(width: 1240, height: 800)

    let emptyStore = AppStore()
    for a in emptyStore.accounts { emptyStore.deleteAccount(a) }
    snapshot(AuthView().environmentObject(emptyStore), name: "01-auth", size: size)

    for route in Route.allCases {
        store.route = route
        store.banner = nil
        store.toast = nil
        snapshot(MainShell().environmentObject(store), name: "10-\(route.rawValue)", size: size)
    }

    // 最小窗口尺寸下的表现
    for route in [Route.dashboard, .entry, .reports, .insurance, .ledger] {
        store.route = route
        snapshot(MainShell().environmentObject(store), name: "30-min-\(route.rawValue)",
                 size: CGSize(width: 1080, height: 700))
    }

    // 最小窗口尺寸下的表现
    for route in [Route.dashboard, .entry, .reports, .insurance, .ledger] {
        store.route = route
        snapshot(MainShell().environmentObject(store), name: "30-min-\(route.rawValue)",
                 size: CGSize(width: 1080, height: 700))
    }

    // 弹层
    snapshot(BudgetEditor(budget: nil) { _ in }.environmentObject(store), name: "20-budget-editor",
             size: CGSize(width: 380, height: 470))
    snapshot(DebtEditor(debt: store.debts.first) { _ in }.environmentObject(store), name: "21-debt-editor",
             size: CGSize(width: 460, height: 520))
    // 债务编辑器（新增）
    snapshot(DebtEditor(debt: nil) { _ in }.environmentObject(store), name: "40-debt-new",
             size: CGSize(width: 700, height: 720))
    // 债务编辑器（编辑已有，含分期）
    if let d = store.debts.first {
        snapshot(DebtEditor(debt: d) { _ in }.environmentObject(store), name: "41-debt-edit",
                 size: CGSize(width: 700, height: 720))
        snapshot(PaymentEditor(debt: d) { _ in }.environmentObject(store), name: "42-payment",
                 size: CGSize(width: 420, height: 420))
    }

    // 债务编辑器（新增）
    snapshot(DebtEditor(debt: nil) { _ in }.environmentObject(store), name: "40-debt-new",
             size: CGSize(width: 700, height: 720))
    // 债务编辑器（编辑已有，含分期）
    if let d = store.debts.first {
        snapshot(DebtEditor(debt: d) { _ in }.environmentObject(store), name: "41-debt-edit",
                 size: CGSize(width: 700, height: 720))
        snapshot(PaymentEditor(debt: d) { _ in }.environmentObject(store), name: "42-payment",
                 size: CGSize(width: 420, height: 420))
    }

    snapshot(AlertBanner(alert: AppAlert(title: "预算超支提醒",
                                         message: "本月总支出已达 ¥12,000 预算的 106%，超出 ¥720。",
                                         level: .critical))
                .padding(20).background(Theme.canvas), name: "22-banner",
             size: CGSize(width: 500, height: 110))
    print("done")
}

MainActor.assumeIsolated { runAll() }
