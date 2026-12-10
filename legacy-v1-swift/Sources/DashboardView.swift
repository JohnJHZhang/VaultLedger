import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var store: AppStore

    private var now: Date { Date() }
    private var months: [(Date, Double, Double)] { store.last12Months() }
    private var statuses: [BudgetStatus] { store.budgetStatus() }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 16) {
                statRow
                HStack(alignment: .top, spacing: 16) {
                    trendCard
                    donutCard.frame(width: 332)
                }
                HStack(alignment: .top, spacing: 16) {
                    recentCard
                    VStack(spacing: 16) {
                        budgetCard
                        debtCard
                    }
                    .frame(width: 332)
                }
                footerStrip
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    // MARK: stats

    private var statRow: some View {
        HStack(spacing: 14) {
            StatCard(title: "本月收入",
                     value: store.income().yuanSigned,
                     icon: "arrow.down.left.circle.fill",
                     tint: Theme.blue,
                     delta: delta(store.income(), lastMonth: store.income(now.addingMonths(-1))),
                     spark: months.map { $0.1 },
                     hint: "较上月")

            StatCard(title: "本月支出",
                     value: store.expense().yuanSigned,
                     icon: "arrow.up.right.circle.fill",
                     tint: Color(hex: 0x475569),
                     delta: delta(store.expense(), lastMonth: store.expense(now.addingMonths(-1))),
                     spark: months.map { $0.2 },
                     hint: "较上月",
                     invertDelta: true)

            StatCard(title: "本月结余",
                     value: store.balance().yuanSigned,
                     icon: "equal.circle.fill",
                     tint: Theme.sky,
                     delta: store.savingsRate,
                     spark: months.map { $0.1 - $0.2 },
                     hint: "结余率",
                     isRate: true)

            StatCard(title: "净资产",
                     value: store.netWorth.yuanSigned,
                     icon: "banknote.fill",
                     tint: Theme.blueDeep,
                     delta: nil,
                     spark: cumulative(),
                     hint: "含债权债务",
                     subtitle: "负债 \(store.totalPayable.yuan)")
        }
    }

    private func cumulative() -> [Double] {
        var running = 0.0
        return months.map { item in
            running += item.1 - item.2
            return running
        }
    }

    private func delta(_ current: Double, lastMonth: Double) -> Double? {
        guard lastMonth > 0 else { return nil }
        return (current - lastMonth) / lastMonth
    }

    // MARK: trend

    private var trendCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("近 12 个月收支趋势")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("单位：元 · 柱形为各月汇总")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.inkFaint)
                }
                Spacer()
                legend
            }
            TrendChart(data: months, height: 176)
        }
        .card(padding: 18)
        .frame(maxWidth: .infinity)
    }

    private var legend: some View {
        HStack(spacing: 12) {
            legendDot("收入", Theme.blue)
            legendDot("支出", Theme.sky)
        }
    }

    private func legendDot(_ t: String, _ c: Color) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 7, height: 7)
            Text(t).font(.system(size: 10)).foregroundStyle(Theme.inkSoft)
        }
    }

    // MARK: donut

    private var donutCard: some View {
        let cats = store.entries.inMonth(now).groupedByCategory(.expense)
        let top = Array(cats.prefix(6))
        return VStack(alignment: .leading, spacing: 12) {
            Text("本月支出结构")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.ink)
            HStack(spacing: 14) {
                DonutChart(slices: top,
                           centerTitle: "总支出",
                           centerValue: Fmt.compact(store.expense()))
                    .frame(width: 118, height: 118)
                VStack(alignment: .leading, spacing: 6) {
                    if top.isEmpty {
                        Text("暂无支出记录").font(.system(size: 11)).foregroundStyle(Theme.inkFaint)
                    } else {
                        let total = max(store.expense(), 0.001)
                        ForEach(0..<top.count, id: \.self) { i in
                        let item = top[i]
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Theme.donut[i % Theme.donut.count])
                                    .frame(width: 6, height: 6)
                                Text(item.0)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.ink2)
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                Text("\(Int(item.1 / total * 100))%")
                                    .font(.num(10.5, .semibold))
                                    .foregroundStyle(Theme.inkSoft)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .card(padding: 18)
    }

    // MARK: recent

    private var recentCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("最近流水")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button("查看全部") { store.route = .ledger }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.blue)
            }

            let recent = Array(store.entries.prefix(7))
            if recent.isEmpty {
                EmptyHint(symbol: "tray", title: "还没有记录", detail: "点击左侧「记一笔」开始记账")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(recent.enumerated()), id: \.element.id) { i, e in
                        HStack(spacing: 10) {
                            IconBadge(symbol: Categories.symbol(for: e.category),
                                      tint: e.kind.tint, size: 30)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(e.category)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Theme.ink)
                                Text((e.note.isEmpty ? e.wallet : e.note) + " · " + Fmt.day.string(from: e.date))
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(Theme.inkFaint)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(e.kind.sign + Fmt.amount(e.amount))
                                .font(.num(12, .semibold))
                                .foregroundStyle(e.kind == .income ? Theme.blue : Theme.ink)
                                .monospacedDigit()
                        }
                        .padding(.vertical, 7)
                        if i < recent.count - 1 {
                            Rectangle().fill(Theme.lineSoft).frame(height: 1)
                        }
                    }
                }
            }
        }
        .card(padding: 18)
        .frame(maxWidth: .infinity)
    }

    // MARK: budget

    private var budgetCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("预算执行")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button("管理") { store.route = .budget }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.blue)
            }

            let total = statuses.first { $0.budget.scope == .total }
            if let total {
                HStack(spacing: 14) {
                    BudgetRing(progress: total.progress,
                               tint: total.over ? Theme.warn : (total.warned ? Theme.amber : Theme.blue),
                               size: 72, label: total.over ? "超支" : "已用")
                    VStack(alignment: .leading, spacing: 5) {
                        Text("已支出 " + total.spent.yuan)
                            .font(.num(13, .semibold))
                            .foregroundStyle(Theme.ink)
                        Text("预算 " + total.budget.amount.yuan)
                            .font(.system(size: 10.5))
                            .foregroundStyle(Theme.inkFaint)
                        Text(total.over
                             ? "已超出 " + abs(total.remaining).yuan
                             : "剩余 " + total.remaining.yuan)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(total.over ? Theme.warn : Theme.ok)
                        Text("剩余 \(max(0, now.daysInMonth - Calendar.current.component(.day, from: now))) 天 · 日均可用 "
                             + (total.over ? "¥0.00" : (total.remaining / Double(max(1, now.daysInMonth - Calendar.current.component(.day, from: now)))).yuan))
                            .font(.system(size: 9.5))
                            .foregroundStyle(Theme.inkFaint)
                    }
                    Spacer(minLength: 0)
                }
            } else {
                EmptyHint(symbol: "target", title: "尚未设置预算", detail: "设置后可获得超支推送")
            }

            if statuses.count > 1 {
                VStack(spacing: 9) {
                    ForEach(statuses.filter { $0.budget.scope == .category }.prefix(3)) { s in
                        VStack(spacing: 4) {
                            HStack {
                                Text(s.budget.category)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Theme.ink2)
                                Spacer()
                                Text("\(Int(min(999, s.progress * 100)))%")
                                    .font(.num(10, .semibold))
                                    .foregroundStyle(s.over ? Theme.warn : Theme.inkFaint)
                            }
                            ProgressTrack(progress: s.progress,
                                          tint: s.over ? Theme.warn : (s.warned ? Theme.amber : Theme.blue),
                                          height: 5)
                        }
                    }
                }
            }
        }
        .card(padding: 16)
    }

    // MARK: debt

    private var debtCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("债务概览")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button("明细") { store.route = .debt }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.blue)
            }

            HStack(spacing: 10) {
                miniStat("待偿还", store.totalPayable, Theme.warn)
                miniStat("待收回", store.totalReceivable, Theme.ok)
            }

            if let next = store.debts.filter({ $0.direction == .liability && !$0.isSettled }).sorted(by: { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }).first {
                HStack(spacing: 8) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.blue)
                    Text("\(next.title) 到期 \(next.dueDate.map { Fmt.day.string(from: $0) } ?? "未设定")")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.inkSoft)
                        .lineLimit(1)
                }
                .padding(.top, 2)
            }
        }
        .card(padding: 16)
    }

    private func miniStat(_ title: String, _ value: Double, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9.5))
                .foregroundStyle(Theme.inkFaint)
            Text(Fmt.compact(value))
                .font(.num(14, .bold))
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(tint.opacity(0.07))
        )
    }

    // MARK: footer

    private var footerStrip: some View {
        HStack(spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.blue)
                Text("数据库 \(store.vaultStats.records) 条密文记录 · \(bytes(store.vaultStats.bytes)) · " + VaultCrypto.algorithmLabel)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer()
            Text("日均支出 " + store.thisMonthDailyAvg.yuan)
                .font(.system(size: 10))
                .foregroundStyle(Theme.inkFaint)
            Text("结余率 \(Int(store.savingsRate * 100))%")
                .font(.system(size: 10))
                .foregroundStyle(Theme.inkFaint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color(hex: 0xF8FBFF))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 1)
        )
    }

    private func bytes(_ b: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: b, countStyle: .file)
    }
}

// MARK: - Stat card

struct StatCard: View {
    var title: String
    var value: String
    var icon: String
    var tint: Color
    var delta: Double?
    var spark: [Double]
    var hint: String
    var isRate: Bool = false
    var invertDelta: Bool = false
    var subtitle: String? = nil

    private var deltaText: String? {
        guard let delta else { return nil }
        if isRate { return "\(Int(delta * 100))%" }
        return String(format: "%@%.1f%%", delta >= 0 ? "+" : "", delta * 100)
    }

    private var deltaTint: Color {
        guard let delta else { return Theme.inkFaint }
        if invertDelta { return delta > 0 ? Theme.warn : Theme.ok }
        return delta >= 0 ? Theme.blue : Theme.inkFaint
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                IconBadge(symbol: icon, tint: tint, size: 28)
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.inkSoft)
                Spacer(minLength: 0)
            }

            Text(value)
                .font(.num(21, .bold))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            HStack(alignment: .bottom, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    if let deltaText {
                        Text(deltaText)
                            .font(.num(10, .semibold))
                            .foregroundStyle(deltaTint)
                    }
                    Text(subtitle ?? hint)
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.inkFaint)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Sparkline(values: spark, tint: tint)
                    .frame(width: 62, height: 26)
            }
        }
        .card(radius: 14, padding: 14)
        .frame(maxWidth: .infinity)
    }
}
