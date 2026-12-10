import SwiftUI

struct MainShell: View {
    @EnvironmentObject var store: AppStore
    @Namespace private var seg

    var body: some View {
        ZStack(alignment: .top) {
            HStack(spacing: 0) {
                SidebarView(namespace: seg)
                    .frame(width: 234)
                Rectangle().fill(Theme.line).frame(width: 1)
                VStack(spacing: 0) {
                    TopBar()
                    content
                }
                .background(Theme.canvas)
            }

            if let banner = store.banner {
                AlertBanner(alert: banner)
                    .padding(.top, 14)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(20)
            }

            if store.showAlertCenter {
                AlertCenterPanel()
                    .zIndex(15)
            }

            if let toast = store.toast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(
                            Capsule().fill(Color.white)
                                .shadow(color: Color(hex: 0x14305F).opacity(0.16), radius: 14, y: 6)
                        )
                        .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                        .padding(.bottom, 26)
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .zIndex(18)
                .allowsHitTesting(false)
            }
        }
        .background(Theme.canvas)
        .frame(minWidth: 1060, minHeight: 700)
    }

    @ViewBuilder
    private var content: some View {
        switch store.route {
        case .dashboard: DashboardView()
        case .entry:     EntryView()
        case .ledger:    LedgerView()
        case .reports:   ReportsView()
        case .budget:    BudgetView()
        case .debt:      DebtView()
        case .insurance: InsuranceView()
        case .export:    ExportView()
        case .security:  SecurityView()
        }
    }
}

// MARK: - Sidebar

private struct NavItem {
    var route: Route
    var title: String
    var icon: String
}

struct SidebarView: View {
    @EnvironmentObject var store: AppStore
    var namespace: Namespace.ID

    private let groups: [(String, [NavItem])] = [
        ("主控台", [
            NavItem(route: .dashboard, title: "概览", icon: "square.grid.2x2.fill"),
            NavItem(route: .entry, title: "记一笔", icon: "plus.circle.fill")
        ]),
        ("账务分析", [
            NavItem(route: .ledger, title: "收支流水", icon: "list.bullet.rectangle"),
            NavItem(route: .reports, title: "报表", icon: "chart.bar.xaxis"),
            NavItem(route: .budget, title: "预算与提醒", icon: "target")
        ]),
        ("资产与合规", [
            NavItem(route: .debt, title: "债务与还款", icon: "creditcard.fill"),
            NavItem(route: .insurance, title: "五险一金", icon: "building.columns.fill")
        ]),
        ("系统", [
            NavItem(route: .export, title: "数据导出", icon: "square.and.arrow.up.fill"),
            NavItem(route: .security, title: "安全中心", icon: "lock.shield.fill")
        ])
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // brand
            HStack(spacing: 0) {
                BrandLockup(size: 33)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 42)
            .padding(.bottom, 18)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(groups, id: \.0) { group in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(group.0)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(Theme.inkFaint)
                                .tracking(1.0)
                                .padding(.leading, 12)
                                .padding(.bottom, 3)
                            ForEach(group.1, id: \.route) { item in
                                navButton(item)
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }

            Spacer(minLength: 8)

            // bottom: security hint + author / version
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 8.5))
                        .foregroundStyle(Theme.blue)
                    Text("AES-256-GCM 已启用")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Theme.inkSoft)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(Theme.blue.opacity(0.07)))
                .padding(.horizontal, 14)
                .padding(.bottom, 12)

                Rectangle().fill(Theme.lineSoft).frame(height: 1).padding(.horizontal, 14)

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.authorID)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Theme.inkSoft)
                    Text("版本 \(store.appVersion)")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(Theme.inkFaint)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 14)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(
            LinearGradient(colors: [Color(hex: 0xFBFDFF), Color(hex: 0xF4F8FF)],
                           startPoint: .top, endPoint: .bottom)
        )
    }

    private func navButton(_ item: NavItem) -> some View {
        let selected = store.route == item.route
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                store.route = item.route
                store.showAlertCenter = false
            }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: item.icon)
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 16)
                    .foregroundStyle(selected ? Color.white : Theme.inkSoft)
                Text(item.title)
                    .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.white : Theme.ink2)
                Spacer(minLength: 0)
                if item.route == .budget && !store.budgets.isEmpty {
                    let over = store.budgetStatus().filter { $0.over }.count
                    if over > 0 {
                        Circle()
                            .fill(selected ? Color.white : Theme.warn)
                            .frame(width: 5, height: 5)
                    }
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 32)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.brandGradient)
                        .shadow(color: Theme.blue.opacity(0.32), radius: 8, y: 3)
                        .matchedGeometryEffect(id: "nav", in: namespace)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 2)
    }
}

// MARK: - Top bar

struct TopBar: View {
    @EnvironmentObject var store: AppStore

    private var titles: (String, String) {
        switch store.route {
        case .dashboard: return ("概览", Fmt.month.string(from: Date()) + " · 财务全景")
        case .entry:     return ("记一笔", "快速登记收入与支出")
        case .ledger:    return ("收支流水", "按日期查看全部明细")
        case .reports:   return ("报表", "趋势、结构与对比分析")
        case .budget:    return ("预算与提醒", "额度执行与超支推送")
        case .debt:      return ("债务与还款", "借贷台账与还款记录")
        case .insurance: return ("五险一金", "缴费测算与个税估算")
        case .export:    return ("数据导出", "导出 Excel / CSV 报表")
        case .security:  return ("安全中心", "加密状态与账户管理")
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(titles.0)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(titles.1)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.inkFaint)
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
                        store.showAlertCenter.toggle()
                    }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "bell")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Theme.ink2)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color.white))
                            .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1))
                        if !store.alerts.isEmpty {
                            Circle()
                                .fill(Theme.warn)
                                .frame(width: 6, height: 6)
                                .offset(x: -1, y: 1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .help("预算提醒与系统消息")

                Button {
                    store.lock()
                } label: {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Theme.ink2)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.white))
                        .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .help("锁定账本")

                if let session = store.session {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle().fill(Theme.brandGradient)
                            Text(String(session.meta.name.prefix(1)).uppercased())
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        .frame(width: 26, height: 26)

                        VStack(alignment: .leading, spacing: 0) {
                            Text(session.meta.name)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                            Text("密钥 " + store.keyFingerprint)
                                .font(.system(size: 8.5, design: .monospaced))
                                .foregroundStyle(Theme.inkFaint)
                        }
                    }
                    .padding(.leading, 8)
                    .padding(.trailing, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill(Color.white)
                    )
                    .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 14)
        .background(
            LinearGradient(colors: [Theme.canvas, Theme.canvas.opacity(0.0)],
                           startPoint: .top, endPoint: .bottom)
        )
    }
}

// MARK: - Alert banner

struct AlertBanner: View {
    @EnvironmentObject var store: AppStore
    var alert: AppAlert

    var body: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(alert.level.tint.opacity(0.12))
                Image(systemName: alert.level.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(alert.level.tint)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(alert.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    TagChip(text: alert.level.label, tint: alert.level.tint)
                }
                Text(alert.message)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(2)
            }

            Spacer(minLength: 6)

            Button {
                withAnimation { store.banner = nil }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Theme.inkFaint)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Theme.lineSoft))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 460)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.white)
                .shadow(color: Color(hex: 0x14305F).opacity(0.16), radius: 22, y: 10)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(alert.level.tint.opacity(0.22), lineWidth: 1)
        )
    }
}

// MARK: - Alert center

struct AlertCenterPanel: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("消息中心")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(store.alerts.count) 条")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.inkFaint)
                Button {
                    withAnimation { store.showAlertCenter = false }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Theme.inkFaint)
                }
                .buttonStyle(.plain)
                .padding(.leading, 4)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            Rectangle().fill(Theme.lineSoft).frame(height: 1)

            if store.alerts.isEmpty {
                EmptyHint(symbol: "bell.slash", title: "暂无提醒",
                          detail: "设置预算后，超支与预警会推送到这里")
                    .padding(.vertical, 14)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(store.alerts) { a in
                            HStack(alignment: .top, spacing: 9) {
                                Image(systemName: a.level.symbol)
                                    .font(.system(size: 11))
                                    .foregroundStyle(a.level.tint)
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(a.title)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(Theme.ink)
                                    Text(a.message)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(Theme.inkSoft)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text(Fmt.iso.string(from: a.date))
                                        .font(.system(size: 9))
                                        .foregroundStyle(Theme.inkFaint)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            Divider().overlay(Theme.lineSoft).padding(.leading, 34)
                        }
                    }
                }
                .frame(maxHeight: 300)
            }

            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.inkFaint)
                Text("超支提醒同时通过 macOS 通知中心推送")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.inkFaint)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.lineSoft.opacity(0.5))
        }
        .frame(width: 356)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color(hex: 0x14305F).opacity(0.18), radius: 26, y: 12)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 1)
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .padding(.top, 58)
        .padding(.trailing, 120)
        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .topTrailing)))
    }
}
