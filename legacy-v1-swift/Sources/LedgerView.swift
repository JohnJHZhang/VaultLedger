import SwiftUI

struct LedgerView: View {
    @EnvironmentObject var store: AppStore

    enum Filter: String, CaseIterable, Hashable { case all, income, expense }

    @State private var month = Date()
    @State private var filter: Filter = .all
    @State private var search = ""
    @State private var editing: LedgerEntry?
    @Namespace private var seg

    private var monthEntries: [LedgerEntry] { store.entries.inMonth(month) }

    private var filtered: [LedgerEntry] {
        var list = monthEntries
        switch filter {
        case .income: list = list.filter { $0.kind == .income }
        case .expense: list = list.filter { $0.kind == .expense }
        case .all: break
        }
        let key = search.trimmingCharacters(in: .whitespaces).lowercased()
        if !key.isEmpty {
            list = list.filter {
                $0.category.lowercased().contains(key)
                || $0.note.lowercased().contains(key)
                || $0.wallet.lowercased().contains(key)
                || String(format: "%.2f", $0.amount).contains(key)
            }
        }
        return list
    }

    var body: some View {
        VStack(spacing: 14) {
            filterBar
            summaryStrip
            listCard
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 22)
        .sheet(item: $editing) { entry in
            VStack(spacing: 0) {
                EntryForm(mode: .edit, original: entry) { updated in
                    store.saveEntry(updated)
                    store.notifyInline("记录已更新")
                    editing = nil
                } onCancel: {
                    editing = nil
                }
                .frame(width: 640)
                .padding(22)
            }
            .background(Theme.canvas)
        }
    }

    // MARK: filter bar

    private var filterBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                Button {
                    withAnimation(.easeOut(duration: 0.18)) { month = month.addingMonths(-1) }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.inkSoft)
                        .frame(width: 26, height: 28)
                }
                .buttonStyle(.plain)

                Text(Fmt.month.string(from: month))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 100)

                Button {
                    withAnimation(.easeOut(duration: 0.18)) { month = month.addingMonths(1) }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.inkSoft)
                        .frame(width: 26, height: 28)
                }
                .buttonStyle(.plain)

                if !Calendar.current.isDate(month, equalTo: Date(), toGranularity: .month) {
                    Button("回到本月") {
                        withAnimation { month = Date() }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.blue)
                    .padding(.leading, 2)
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 32)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.line, lineWidth: 1)
            )

            PillSegment(items: [(Filter.all, "全部"), (Filter.income, "收入"), (Filter.expense, "支出")],
                        selection: $filter, namespace: seg,
                        tint: { f in
                            switch f {
                            case .income: return Theme.blue
                            case .expense: return Theme.blueDeep
                            case .all: return Color(hex: 0x334155)
                            }
                        })

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.inkFaint)
                TextField("搜索分类 / 备注 / 金额", text: $search)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                if !search.isEmpty {
                    Button {
                        search = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.inkFaint)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .frame(width: 220, height: 32)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))

            Spacer()

            Button {
                store.route = .entry
            } label: {
                Label("记一笔", systemImage: "plus")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(PrimaryButtonStyle(height: 32))
        }
    }

    private var summaryStrip: some View {
        HStack(spacing: 14) {
            sumCell("收入", filtered.filter { $0.kind == .income }.reduce(0) { $0 + $1.amount }, Theme.blue)
            sumCell("支出", filtered.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amount }, Color(hex: 0x475569))
            sumCell("结余", filtered.total, Theme.sky)
            sumCell("记录", Double(filtered.count), Theme.blueDeep, isCount: true)
            Spacer()
            if !search.isEmpty {
                TagChip(text: "搜索中：\(search)", tint: Theme.blue)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 1)
        )
    }

    private func sumCell(_ title: String, _ value: Double, _ tint: Color, isCount: Bool = false) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 10)).foregroundStyle(Theme.inkFaint)
            Text(isCount ? "\(Int(value)) 笔" : Fmt.amount(value))
                .font(.num(13, .bold))
                .foregroundStyle(tint)
                .monospacedDigit()
        }
        .padding(.trailing, 8)
    }

    // MARK: list

    private var listCard: some View {
        VStack(spacing: 0) {
            if filtered.isEmpty {
                EmptyHint(symbol: "text.magnifyingglass", title: "没有符合条件的记录",
                          detail: "换个筛选条件，或去「记一笔」新增一条")
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0, pinnedViews: []) {
                        ForEach(Array(filtered.groupedByDay().enumerated()), id: \.offset) { _, group in
                            dayHeader(group.0, group.1)
                            ForEach(group.1) { e in
                                row(e)
                                if e.id != group.1.last?.id {
                                    Rectangle().fill(Theme.lineSoft).frame(height: 1)
                                        .padding(.leading, 54)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 10)
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.line, lineWidth: 1)
        )
        .frame(maxHeight: .infinity)
    }

    private func dayHeader(_ day: Date, _ entries: [LedgerEntry]) -> some View {
        let exp = entries.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amount }
        let inc = entries.filter { $0.kind == .income }.reduce(0) { $0 + $1.amount }
        return HStack(spacing: 8) {
            Text(Fmt.day.string(from: day))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Text(Fmt.weekday.string(from: day))
                .font(.system(size: 9.5))
                .foregroundStyle(Theme.inkFaint)
            Spacer()
            if inc > 0 {
                Text("收 ¥" + Fmt.amount(inc))
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.blue)
            }
            if exp > 0 {
                Text("支 ¥" + Fmt.amount(exp))
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .background(Color(hex: 0xF8FBFF))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.lineSoft).frame(height: 1)
        }
    }

    private func row(_ e: LedgerEntry) -> some View {
        HStack(spacing: 11) {
            IconBadge(symbol: Categories.symbol(for: e.category), tint: e.kind.tint, size: 30)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(e.category)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.ink)
                    if !e.note.isEmpty {
                        Text(e.note)
                            .font(.system(size: 10.5))
                            .foregroundStyle(Theme.inkFaint)
                            .lineLimit(1)
                    }
                }
                Text(e.wallet + " · " + Fmt.iso.string(from: e.createdAt).prefix(16))
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.inkFaint)
            }

            Spacer()

            Text(e.kind.sign + Fmt.amount(e.amount))
                .font(.num(13, .semibold))
                .foregroundStyle(e.kind == .income ? Theme.blue : Theme.ink)
                .monospacedDigit()

            Button {
                editing = e
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.inkFaint)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Theme.lineSoft.opacity(0.7)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .contextMenu {
            Button("编辑") { editing = e }
            Button("删除", role: .destructive) {
                store.deleteEntry(e)
            }
        }
        .onTapGesture(count: 2) { editing = e }
    }
}
