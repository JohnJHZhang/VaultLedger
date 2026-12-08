import SwiftUI

struct ReportsView: View {
    @EnvironmentObject var store: AppStore
    @State private var month = Date()
    @State private var span = 6
    @Namespace private var seg

    private var entries: [LedgerEntry] { store.entries.inMonth(month) }
    private var expense: Double { entries.sum(.expense) }
    private var income: Double { entries.sum(.income) }

    private var trendData: [(Date, Double, Double)] {
        var out: [(Date, Double, Double)] = []
        for i in stride(from: span - 1, through: 0, by: -1) {
            let d = month.addingMonths(-i)
            let slice = store.entries.inMonth(d)
            out.append((d, slice.sum(.income), slice.sum(.expense)))
        }
        return out
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 14) {
                toolbar
                kpiStrip
                HStack(alignment: .top, spacing: 14) {
                    trendCard
                    HStack(spacing: 14) {
                        expenseDonut
                        incomeDonut
                    }
                }
                HStack(alignment: .top, spacing: 14) {
                    categoryTable
                    insightCard.frame(width: 320)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                Button { month = month.addingMonths(-1) } label: {
                    Image(systemName: "chevron.left").font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.inkSoft).frame(width: 26, height: 28)
                }.buttonStyle(.plain)
                Text(Fmt.month.string(from: month))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.ink).frame(width: 100)
                Button { month = month.addingMonths(1) } label: {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.inkSoft).frame(width: 26, height: 28)
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 6).frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))

            PillSegment(items: [(6, "近 6 月"), (12, "近 12 月")], selection: $span, namespace: seg)

            Spacer()

            Button {
                store.route = .export
            } label: {
                Label("导出报表", systemImage: "square.and.arrow.up")
                    .font(.system(size: 11.5, weight: .medium))
            }
            .buttonStyle(GhostButtonStyle(height: 32))
        }
    }

    private var kpiStrip: some View {
        HStack(spacing: 0) {
            kpi("收入合计", income.yuanSigned, Theme.blue, "arrow.down.left")
            divider
            kpi("支出合计", expense.yuanSigned, Color(hex: 0x475569), "arrow.up.right")
            divider
            kpi("结余", (income - expense).yuanSigned, Theme.sky, "equal")
            divider
            kpi("结余率", "\(Int((income > 0 ? (income - expense) / income : 0) * 100))%", Theme.blueDeep, "percent")
            divider
            kpi("日均支出", (expense / Double(max(1, month.daysInMonth))).yuanSigned, Theme.amber, "calendar")
        }
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
    }

    private var divider: some View {
        Rectangle().fill(Theme.lineSoft).frame(width: 1, height: 30)
    }

    private func kpi(_ title: String, _ value: String, _ tint: Color, _ icon: String) -> some View {
        HStack(spacing: 9) {
            IconBadge(symbol: icon, tint: tint, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 9.5)).foregroundStyle(Theme.inkFaint)
                Text(value)
                    .font(.num(13.5, .bold))
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
    }

    private var trendCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("收支对比")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text("近 \(span) 个月")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.inkFaint)
                Spacer()
                HStack(spacing: 10) {
                    dot("收入", Theme.blue)
                    dot("支出", Theme.sky)
                }
            }
            TrendChart(data: trendData, height: 150)
        }
        .card(padding: 16)
        .frame(maxWidth: .infinity)
    }

    private func dot(_ t: String, _ c: Color) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 6, height: 6)
            Text(t).font(.system(size: 9.5)).foregroundStyle(Theme.inkSoft)
        }
    }

    private var expenseDonut: some View {
        let cats = entries.groupedByCategory(.expense)
        let top = Array(cats.prefix(6))
        return VStack(spacing: 10) {
            Text("支出结构")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.ink)
            DonutChart(slices: top, lineWidth: 14,
                       centerTitle: "支出", centerValue: Fmt.compact(expense))
                .frame(width: 116, height: 116)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(0..<top.count, id: \.self) { i in
                        let item = top[i]
                    HStack(spacing: 5) {
                        Circle().fill(Theme.donut[i % Theme.donut.count]).frame(width: 5, height: 5)
                        Text(item.0).font(.system(size: 9.5)).foregroundStyle(Theme.inkSoft).lineLimit(1)
                        Spacer(minLength: 0)
                        Text("\(Int(item.1 / max(expense, 0.001) * 100))%")
                            .font(.num(9.5, .semibold)).foregroundStyle(Theme.inkFaint)
                    }
                }
            }
        }
        .card(padding: 14)
        .frame(width: 210)
    }

    private var incomeDonut: some View {
        let cats = entries.groupedByCategory(.income)
        let top = Array(cats.prefix(6))
        return VStack(spacing: 10) {
            Text("收入构成")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.ink)
            DonutChart(slices: top, lineWidth: 14,
                       centerTitle: "收入", centerValue: Fmt.compact(income))
                .frame(width: 116, height: 116)
            VStack(alignment: .leading, spacing: 4) {
                if top.isEmpty {
                    Text("本月暂无收入").font(.system(size: 9.5)).foregroundStyle(Theme.inkFaint)
                } else {
                    ForEach(0..<top.count, id: \.self) { i in
                        let item = top[i]
                        HStack(spacing: 5) {
                            Circle().fill(Theme.donut[i % Theme.donut.count]).frame(width: 5, height: 5)
                            Text(item.0).font(.system(size: 9.5)).foregroundStyle(Theme.inkSoft).lineLimit(1)
                            Spacer(minLength: 0)
                            Text("\(Int(item.1 / max(income, 0.001) * 100))%")
                                .font(.num(9.5, .semibold)).foregroundStyle(Theme.inkFaint)
                        }
                    }
                }
            }
        }
        .card(padding: 14)
        .frame(width: 210)
    }

    private var categoryTable: some View {
        let cats = entries.groupedByCategory(.expense)
        let maxV = max(cats.first?.1 ?? 1, 1)
        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("支出分类明细")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("共 \(cats.count) 个分类")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.inkFaint)
            }
            if cats.isEmpty {
                EmptyHint(symbol: "chart.pie", title: "本月暂无支出", detail: "记录支出后自动生成结构分析")
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 9) {
                        ForEach(0..<cats.count, id: \.self) { idx in
                        let item = cats[idx]
                            HStack(spacing: 10) {
                                Text(String(format: "%02d", (cats.firstIndex { $0.0 == item.0 } ?? 0) + 1))
                                    .font(.num(9, .medium))
                                    .foregroundStyle(Theme.inkFaint)
                                    .frame(width: 18, alignment: .leading)
                                RatioBar(label: item.0, value: item.1,
                                         ratio: item.1 / maxV,
                                         tint: Theme.blue,
                                         symbol: Categories.symbol(for: item.0))
                                Text("\(Int(item.1 / max(expense, 0.001) * 100))%")
                                    .font(.num(10, .semibold))
                                    .foregroundStyle(Theme.inkSoft)
                                    .frame(width: 32, alignment: .trailing)
                            }
                        }
                    }
                }
                .frame(maxHeight: 232)
            }
        }
        .card(padding: 16)
        .frame(maxWidth: .infinity)
    }

    private var insightCard: some View {
        let largest = entries.filter { $0.kind == .expense }.max { $0.amount < $1.amount }
        let topCat = entries.groupedByCategory(.expense).first
        let overBudgets = store.budgetStatus(month).filter { $0.over }
        return VStack(alignment: .leading, spacing: 12) {
            Text("消费洞察")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Theme.ink)

            insightRow("最大单笔支出",
                       largest.map { "\($0.category) \($0.amount.yuan)" } ?? "—",
                       "arrow.up.forward", Theme.warn)
            insightRow("支出最多的分类",
                       topCat.map { "\($0.0) \(Fmt.compact($0.1))" } ?? "—",
                       "chart.bar.fill", Theme.blue)
            insightRow("超预算分类",
                       overBudgets.isEmpty ? "全部在预算内" : "\(overBudgets.count) 项已超支",
                       "exclamationmark.triangle.fill",
                       overBudgets.isEmpty ? Theme.ok : Theme.amber)
            insightRow("记账笔数",
                       "\(entries.count) 笔",
                       "number.square.fill", Theme.blueDeep)

            Divider().overlay(Theme.lineSoft)

            Text("提示：报表基于已解密的内存数据实时聚合，不产生任何明文缓存文件。")
                .font(.system(size: 9.5))
                .foregroundStyle(Theme.inkFaint)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 16)
    }

    private func insightRow(_ title: String, _ value: String, _ icon: String, _ tint: Color) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 10.5))
                .foregroundStyle(tint)
                .frame(width: 14)
            Text(title).font(.system(size: 10.5)).foregroundStyle(Theme.inkSoft)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
        }
    }
}
