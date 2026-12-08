import SwiftUI

struct BudgetView: View {
    @EnvironmentObject var store: AppStore
    @State private var editing: Budget?
    @State private var creating = false

    private var statuses: [BudgetStatus] { store.budgetStatus() }
    private var total: BudgetStatus? { statuses.first { $0.budget.scope == .total } }
    private var perCategory: [BudgetStatus] { statuses.filter { $0.budget.scope == .category } }
    private var monthEntries: [LedgerEntry] { store.entries.inMonth(Date()) }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 14) {
                heroRow
                categoryGrid
                alertsPanel
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .sheet(isPresented: $creating) {
            BudgetEditor(budget: nil) { store.saveBudget($0); creating = false }
                .environmentObject(store)
        }
        .sheet(item: $editing) { b in
            BudgetEditor(budget: b) { store.saveBudget($0); editing = nil }
                .environmentObject(store)
        }
    }

    // MARK: hero

    private var heroRow: some View {
        HStack(alignment: .top, spacing: 14) {
            totalCard
            notifyCard.frame(width: 300)
        }
    }

    private var totalCard: some View {
        let spent = monthEntries.sum(.expense)
        let progress = total.map { $0.progress } ?? 0
        let tint: Color = total == nil ? Theme.blue : (progress >= 1 ? Theme.warn : (progress >= (total?.budget.threshold ?? 0.8) ? Theme.amber : Theme.blue))
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("本月总预算")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text(Fmt.month.string(from: Date()) + " · 剩余 \(remainingDays()) 天")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.inkFaint)
                }
                Spacer()
                if total != nil {
                    Button("调整") { editing = store.budgets.first { $0.scope == .total } }
                        .buttonStyle(GhostButtonStyle(height: 28))
                }
            }

            HStack(alignment: .center, spacing: 24) {
                BudgetRing(progress: progress, tint: tint, size: 96,
                           label: progress >= 1 ? "已超支" : "执行率")
                VStack(alignment: .leading, spacing: 9) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Fmt.amount(spent))
                            .font(.num(28, .bold))
                            .foregroundStyle(Theme.ink)
                            .monospacedDigit()
                        Text("/")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.inkFaint)
                        Text(total.map { Fmt.amount($0.budget.amount) } ?? "未设置")
                            .font(.num(13, .medium))
                            .foregroundStyle(Theme.inkSoft)
                    }
                    if let total {
                        ProgressTrack(progress: total.progress,
                                      tint: total.over ? Theme.warn : (total.warned ? Theme.amber : Theme.blue),
                                      height: 9)
                        HStack(spacing: 16) {
                            statPill("已支出", spent.yuanSigned, Theme.ink)
                            statPill(total.over ? "已超支" : "剩余", abs(total.remaining).yuanSigned,
                                     total.over ? Theme.warn : Theme.ok)
                            statPill("日均可用", dailyAllowance(total).yuanSigned, Theme.blue)
                        }
                    } else {
                        Text("尚未设置总预算，超支提醒不会触发")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.inkFaint)
                    }
                }
                Spacer(minLength: 0)
            }

            if total == nil {
                Button {
                    creating = true
                } label: {
                    Label("设置月度总预算", systemImage: "plus")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(PrimaryButtonStyle(height: 34))
            }
        }
        .card(padding: 18)
        .frame(maxWidth: .infinity)
    }

    private func dailyAllowance(_ s: BudgetStatus) -> Double {
        let days = max(1, remainingDays())
        return s.over ? 0 : s.remaining / Double(days)
    }

    private func remainingDays() -> Int {
        now
    }

    private var now: Int {
        max(0, Date().daysInMonth - Calendar.current.component(.day, from: Date()))
    }

    private func statPill(_ title: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 9)).foregroundStyle(Theme.inkFaint)
            Text(value).font(.num(11.5, .semibold)).foregroundStyle(tint)
        }
    }

    private var notifyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.blue)
                Text("超支推送")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
            Text("当某分类或总支出达到预算阈值时，应用内会弹出横幅提醒，并同时通过 macOS 通知中心推送（首次需要授权）。")
                .font(.system(size: 10))
                .foregroundStyle(Theme.inkSoft)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            Toggle(isOn: Binding(
                get: { store.settings.notifyEnabled },
                set: { store.settings.notifyEnabled = $0; store.saveSettings() }
            )) {
                Text("启用系统通知")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.ink2)
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            Divider().overlay(Theme.lineSoft)

            HStack {
                Text("当前预警状态")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.inkFaint)
                Spacer()
                let over = statuses.filter { $0.over }.count
                let warn = statuses.filter { $0.warned }.count
                if over > 0 {
                    TagChip(text: "\(over) 项超支", tint: Theme.warn)
                } else if warn > 0 {
                    TagChip(text: "\(warn) 项接近上限", tint: Theme.amber)
                } else {
                    TagChip(text: "健康", tint: Theme.ok)
                }
            }
        }
        .card(padding: 16)
    }

    // MARK: category grid

    private var categoryGrid: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("分类预算")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text("\(perCategory.count) 项")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.inkFaint)
                Spacer()
                Button {
                    creating = true
                } label: {
                    Label("新增分类预算", systemImage: "plus")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(GhostButtonStyle(height: 28))
            }

            if perCategory.isEmpty {
                EmptyHint(symbol: "target", title: "还没有分类预算",
                          detail: "为餐饮、购物等常用分类单独设额度，控制更精准")
                    .card(padding: 10)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(perCategory) { s in
                        categoryCard(s)
                    }
                }
            }
        }
    }

    private func categoryCard(_ s: BudgetStatus) -> some View {
        let tint: Color = s.over ? Theme.warn : (s.warned ? Theme.amber : Theme.blue)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                IconBadge(symbol: Categories.symbol(for: s.budget.category), tint: tint, size: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.budget.category)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("阈值 \(Int(s.budget.threshold * 100))%")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.inkFaint)
                }
                Spacer()
                Button {
                    editing = s.budget
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Theme.inkFaint)
                }
                .buttonStyle(.plain)
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(Fmt.amount(s.spent))
                    .font(.num(16, .bold))
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                Text("/ " + Fmt.amount(s.budget.amount))
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.inkFaint)
                Spacer()
                Text("\(Int(min(999, s.progress * 100)))%")
                    .font(.num(11, .bold))
                    .foregroundStyle(tint)
            }

            ProgressTrack(progress: s.progress, tint: tint, height: 6)

            Text(s.over
                 ? "已超出 \(abs(s.remaining).yuan)"
                 : "剩余 \(s.remaining.yuan)")
                .font(.system(size: 9.5))
                .foregroundStyle(s.over ? Theme.warn : Theme.inkFaint)
        }
        .card(radius: 14, padding: 14)
        .contextMenu {
            Button("编辑") { editing = s.budget }
            Button("删除", role: .destructive) { store.deleteBudget(s.budget) }
        }
    }

    // MARK: alerts

    private var alertsPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("提醒记录")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("共 \(store.alerts.count) 条")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.inkFaint)
            }
            if store.alerts.isEmpty {
                EmptyHint(symbol: "bell.slash", title: "暂无提醒记录",
                          detail: "当支出接近或超过预算时会自动生成")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(store.alerts.prefix(6))) { a in
                        HStack(spacing: 10) {
                            Image(systemName: a.level.symbol)
                                .font(.system(size: 11))
                                .foregroundStyle(a.level.tint)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(a.title)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(Theme.ink)
                                Text(a.message)
                                    .font(.system(size: 10))
                                    .foregroundStyle(Theme.inkSoft)
                                    .lineLimit(2)
                            }
                            Spacer()
                            Text(Fmt.iso.string(from: a.date).prefix(16))
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(Theme.inkFaint)
                        }
                        .padding(.vertical, 8)
                        if a.id != store.alerts.prefix(6).last?.id {
                            Rectangle().fill(Theme.lineSoft).frame(height: 1)
                        }
                    }
                }
            }
        }
        .card(padding: 16)
    }
}

// MARK: - Editor

struct BudgetEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var budget: Budget?
    var onSave: (Budget) -> Void

    @State private var scope: BudgetScope = .category
    @State private var category = "餐饮"
    @State private var amountText = ""
    @State private var threshold = 0.8
    @State private var customCategory = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(budget == nil ? "新建预算" : "编辑预算")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle(height: 28))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("预算类型").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.inkFaint)
                Picker("", selection: $scope) {
                    Text("总预算").tag(BudgetScope.total)
                    Text("分类预算").tag(BudgetScope.category)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            if scope == .category {
                VStack(alignment: .leading, spacing: 6) {
                    Text("分类").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.inkFaint)
                    Picker("", selection: $category) {
                        ForEach(Categories.expense, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 180)

                    if Categories.isCustomSentinel(category) {
                        TextField("补充具体分类名，如：装修 / 宠物医疗", text: $customCategory)
                            .fieldBox(height: 30)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .animation(.easeOut(duration: 0.15), value: category)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("预算金额").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.inkFaint)
                TextField("例如：3000", text: $amountText)
                    .fieldBox(height: 38)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("预警阈值").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.inkFaint)
                    Spacer()
                    Text("\(Int(threshold * 100))%")
                        .font(.num(11, .semibold))
                        .foregroundStyle(Theme.blue)
                }
                Slider(value: $threshold, in: 0.5...1.0, step: 0.05)
                    .tint(Theme.blue)
            }

            HStack {
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle(height: 34))
                Button("保存") {
                    let value = Double(amountText) ?? 0
                    let resolved = Categories.isCustomSentinel(category)
                        ? Categories.compose(category, detail: customCategory)
                        : category
                    var b = budget ?? Budget(scope: scope, category: scope == .total ? "" : resolved,
                                             amount: value, threshold: threshold)
                    b.scope = scope
                    b.category = scope == .total ? "" : resolved
                    b.amount = value
                    b.threshold = threshold
                    onSave(b)
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle(fullWidth: true, height: 34))
                .disabled((Double(amountText) ?? 0) <= 0)
            }
        }
        .padding(22)
        .frame(width: 380)
        .background(Theme.canvas)
        .onAppear {
            if let b = budget {
                scope = b.scope
                if let detail = Categories.customDetail(from: b.category) {
                    category = Categories.customSentinels.first { b.category.hasPrefix($0) } ?? "其他支出"
                    customCategory = detail
                } else {
                    category = b.category.isEmpty ? "餐饮" : b.category
                }
                amountText = String(format: "%.0f", b.amount)
                threshold = b.threshold
            }
        }
    }
}
