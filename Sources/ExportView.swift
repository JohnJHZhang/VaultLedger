import SwiftUI
import AppKit

struct ExportView: View {
    @EnvironmentObject var store: AppStore

    enum Range: String, CaseIterable, Hashable { case thisMonth, threeMonths, sixMonths, all }

    @State private var range: Range = .thisMonth
    @State private var includeLedger = true
    @State private var includeSummary = true
    @State private var includeCategory = true
    @State private var includeBudget = true
    @State private var includeDebt = true
    @State private var lastExport: URL?
    @State private var status: String?
    @Namespace private var seg

    private var scopedEntries: [LedgerEntry] {
        switch range {
        case .thisMonth:
            return store.entries.inMonth(Date())
        case .threeMonths:
            let start = Date().addingMonths(-2).startOfMonth
            return store.entries.filter { $0.date >= start }
        case .sixMonths:
            let start = Date().addingMonths(-5).startOfMonth
            return store.entries.filter { $0.date >= start }
        case .all:
            return store.entries
        }
    }

    private var rangeLabel: String {
        switch range {
        case .thisMonth: return Fmt.month.string(from: Date())
        case .threeMonths: return "近 3 个月"
        case .sixMonths: return "近 6 个月"
        case .all: return "全部数据"
        }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            HStack(alignment: .top, spacing: 16) {
                options.frame(maxWidth: .infinity)
                VStack(spacing: 16) {
                    preview
                    securityNote
                }
                .frame(width: 330)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 7) {
                Image(systemName: "square.and.arrow.up.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.blue)
                Text("导出设置")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("导出前在内存中解密")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.inkFaint)
            }

            VStack(alignment: .leading, spacing: 7) {
                Text("时间范围").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.inkFaint)
                PillSegment(items: [(Range.thisMonth, "本月"), (Range.threeMonths, "近 3 月"),
                                    (Range.sixMonths, "近 6 月"), (Range.all, "全部")],
                            selection: $range, namespace: seg,
                            tint: { _ in Color(hex: 0x334155) })
            }

            VStack(alignment: .leading, spacing: 9) {
                Text("包含工作表").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.inkFaint)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 2), spacing: 9) {
                    checkRow("收支流水", "list.bullet.rectangle", $includeLedger)
                    checkRow("汇总概览", "chart.pie.fill", $includeSummary)
                    checkRow("分类统计", "square.grid.3x3.fill", $includeCategory)
                    checkRow("预算执行", "target", $includeBudget)
                    checkRow("债务台账", "creditcard.fill", $includeDebt)
                }
            }

            Divider().overlay(Theme.lineSoft)

            HStack(spacing: 10) {
                Button {
                    exportXLSX()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "tablecells.fill").font(.system(size: 11))
                        Text("导出 Excel (.xlsx)")
                    }
                }
                .buttonStyle(PrimaryButtonStyle(fullWidth: true, height: 38))

                Button {
                    exportCSV()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.plaintext").font(.system(size: 11))
                        Text("导出 CSV")
                    }
                }
                .buttonStyle(GhostButtonStyle(height: 38))
                .frame(width: 130)
            }

            HStack(spacing: 6) {
                Image(systemName: "folder")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.inkFaint)
                Text(AppPaths.exports.path)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(Theme.inkFaint)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("打开目录") {
                    NSWorkspace.shared.open(AppPaths.exports)
                }
                .buttonStyle(.plain)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(Theme.blue)
            }

            if let status {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.ok)
                    Text(status)
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.ink2)
                    Spacer()
                    if let lastExport {
                        Button("在 Finder 中显示") {
                            NSWorkspace.shared.activateFileViewerSelecting([lastExport])
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.blue)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.ok.opacity(0.07)))
            }
        }
        .card(radius: 16, padding: 20)
    }

    private func checkRow(_ title: String, _ icon: String, _ binding: Binding<Bool>) -> some View {
        Button {
            binding.wrappedValue.toggle()
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(binding.wrappedValue ? Theme.blue : Color(hex: 0xEFF4FC))
                    if binding.wrappedValue {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 15, height: 15)
                Image(systemName: icon)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.inkFaint)
                Text(title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.ink2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .frame(height: 32)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(binding.wrappedValue ? Theme.blue.opacity(0.06) : Color(hex: 0xF8FBFF))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(binding.wrappedValue ? Theme.blue.opacity(0.3) : Theme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("本次导出预览")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Theme.ink)

            HStack(spacing: 8) {
                statBox("范围", rangeLabel)
                statBox("记录", "\(scopedEntries.count) 笔")
            }
            HStack(spacing: 8) {
                statBox("收入", Fmt.compact(scopedEntries.sum(.income)))
                statBox("支出", Fmt.compact(scopedEntries.sum(.expense)))
            }

            VStack(alignment: .leading, spacing: 6) {
                ForEach(sheetPreview, id: \.0) { item in
                    HStack(spacing: 7) {
                        Circle().fill(Theme.blue.opacity(0.55)).frame(width: 4, height: 4)
                        Text(item.0)
                            .font(.system(size: 10.5))
                            .foregroundStyle(Theme.ink2)
                        Spacer()
                        Text(item.1)
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(Theme.inkFaint)
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: 0xF8FBFF)))
        }
        .card(padding: 16)
    }

    private var sheetPreview: [(String, String)] {
        var out: [(String, String)] = []
        if includeSummary { out.append(("汇总概览", "2 × 12")) }
        if includeLedger { out.append(("收支流水", "\(scopedEntries.count + 1) 行")) }
        if includeCategory { out.append(("分类统计", "\(scopedEntries.groupedByCategory(.expense).count + 1) 行")) }
        if includeBudget { out.append(("预算执行", "\(store.budgets.count + 1) 行")) }
        if includeDebt { out.append(("债务台账", "\(store.debts.count + 1) 行")) }
        return out
    }

    private func statBox(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(t).font(.system(size: 9)).foregroundStyle(Theme.inkFaint)
            Text(v).font(.num(12.5, .bold)).foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.lineSoft.opacity(0.55)))
    }

    private var securityNote: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.amber)
                Text("关于导出的安全提示")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
            Text("导出的 xlsx / csv 为解密后的明文文件，请自行妥善保管；建议存放在加密磁盘或及时删除。数据库本身始终保持 AES-256-GCM 密文状态。")
                .font(.system(size: 9.8))
                .foregroundStyle(Theme.inkSoft)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 16)
    }

    // MARK: - export actions

    private func exportXLSX() {
        var sheets: [XSheet] = []

        if includeSummary {
            sheets.append(XSheet(name: "汇总概览", rows: [
                [.header("项目"), .header("数值")],
                [.text("导出范围"), .text(rangeLabel)],
                [.text("导出时间"), .text(Fmt.iso.string(from: Date()))],
                [.text("记录笔数"), .number(Double(scopedEntries.count))],
                [.text("收入合计"), .number(scopedEntries.sum(.income))],
                [.text("支出合计"), .number(scopedEntries.sum(.expense))],
                [.text("结余"), .number(scopedEntries.sum(.income) - scopedEntries.sum(.expense))],
                [.text("净资产"), .number(store.netWorth)],
                [.text("待偿还债务"), .number(store.totalPayable)],
                [.text("待收回债权"), .number(store.totalReceivable)],
                [.text("账户"), .text(store.session?.meta.name ?? "-")]
            ], columnWidths: [22, 28]))
        }

        if includeLedger {
            var rows: [[XCell]] = [[.header("日期"), .header("类型"), .header("分类"),
                                    .header("支付账户"), .header("备注"), .header("金额"), .header("登记时间")]]
            for e in scopedEntries.sorted(by: { $0.date > $1.date }) {
                rows.append([.text(Fmt.iso.string(from: e.date).prefix(10).description),
                             .text(e.kind.label),
                             .text(e.category),
                             .text(e.wallet),
                             .text(e.note),
                             .number(e.kind == .expense ? -e.amount : e.amount),
                             .text(Fmt.iso.string(from: e.createdAt))])
            }
            sheets.append(XSheet(name: "收支流水", rows: rows,
                                 columnWidths: [14, 10, 14, 12, 30, 14, 22]))
        }

        if includeCategory {
            let cats = scopedEntries.groupedByCategory(.expense)
            let total = max(cats.reduce(0) { $0 + $1.1 }, 0.001)
            var rows: [[XCell]] = [[.header("支出分类"), .header("金额"), .header("占比")]]
            for c in cats {
                rows.append([.text(c.0), .number(c.1), .text(String(format: "%.1f%%", c.1 / total * 100))])
            }
            rows.append([.header("合计"), .number(total), .header("100%")])
            sheets.append(XSheet(name: "分类统计", rows: rows, columnWidths: [16, 14, 12]))
        }

        if includeBudget {
            var rows: [[XCell]] = [[.header("预算类型"), .header("对象"), .header("额度"),
                                    .header("已支出"), .header("执行率"), .header("状态")]]
            for s in store.budgetStatus() {
                rows.append([.text(s.budget.scope == .total ? "总预算" : "分类预算"),
                             .text(s.budget.scope == .total ? "全部支出" : s.budget.category),
                             .number(s.budget.amount),
                             .number(s.spent),
                             .text("\(Int(min(999, s.progress * 100)))%"),
                             .text(s.over ? "超支" : (s.warned ? "预警" : "正常"))])
            }
            sheets.append(XSheet(name: "预算执行", rows: rows, columnWidths: [12, 16, 14, 14, 10, 10]))
        }

        if includeDebt {
            var rows: [[XCell]] = [[.header("名称"), .header("关联方"), .header("方向"), .header("类型"),
                                    .header("本金"), .header("已还/已收"), .header("余额"),
                                    .header("到期日"), .header("还款笔数")]]
            for d in store.debts {
                rows.append([.text(d.title), .text(d.counterparty),
                             .text(d.direction == .liability ? "待偿还" : "待收回"),
                             .text(d.kind), .number(d.principal), .number(d.paid),
                             .number(d.outstanding),
                             .text(d.dueDate.map { Fmt.iso.string(from: $0).prefix(10).description } ?? "-"),
                             .number(Double(d.payments.count))])
            }
            sheets.append(XSheet(name: "债务台账", rows: rows,
                                 columnWidths: [22, 18, 10, 14, 14, 14, 14, 14, 10]))
        }

        guard !sheets.isEmpty else {
            status = "请至少选择一个工作表"
            return
        }

        let data = XLSXWriter.build(sheets)
        let name = "VaultLedger_\(Fmt.monthKey.string(from: Date()))_\(stamp()).xlsx"
        write(data, name: name, label: "Excel")
    }

    private func exportCSV() {
        var csv = "\u{FEFF}日期,类型,分类,支付账户,备注,金额\n"
        for e in scopedEntries.sorted(by: { $0.date > $1.date }) {
            let note = e.note.replacingOccurrences(of: ",", with: "，")
            csv += "\(Fmt.iso.string(from: e.date).prefix(10)),\(e.kind.label),\(e.category),\(e.wallet),\(note),\(String(format: "%.2f", e.kind == .expense ? -e.amount : e.amount))\n"
        }
        let name = "VaultLedger_\(Fmt.monthKey.string(from: Date()))_\(stamp()).csv"
        write(Data(csv.utf8), name: name, label: "CSV")
    }

    private func stamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "HHmmss"
        return f.string(from: Date())
    }

    private func write(_ data: Data, name: String, label: String) {
        do {
            try AppPaths.ensure()
            let url = AppPaths.exports.appendingPathComponent(name)
            try data.write(to: url, options: [.atomic])
            lastExport = url
            status = "\(label) 已导出 · \(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file))"
        } catch {
            status = "导出失败：\(error.localizedDescription)"
        }
    }
}
