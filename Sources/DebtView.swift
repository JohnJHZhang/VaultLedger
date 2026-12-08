import SwiftUI

struct DebtView: View {
    @EnvironmentObject var store: AppStore

    @State private var creatingDebt = false
    @State private var editingDebt: Debt?
    @State private var payingDebt: Debt?
    @State private var expanded: Set<UUID> = []

    private var liabilities: [Debt] { store.debts.filter { $0.direction == .liability } }
    private var receivables: [Debt] { store.debts.filter { $0.direction == .receivable } }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 14) {
                summaryRow
                section(title: "待偿还债务", subtitle: "贷款 / 信用卡 / 借款", debts: liabilities,
                        emptyText: "没有待偿还债务，保持住 👍")
                section(title: "待收回债权", subtitle: "别人欠你的钱", debts: receivables,
                        emptyText: "暂无借出记录")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .sheet(isPresented: $creatingDebt) {
            DebtEditor(debt: nil) { store.saveDebt($0); creatingDebt = false }
                .environmentObject(store)
        }
        .sheet(item: $editingDebt) { d in
            DebtEditor(debt: d) { store.saveDebt($0); editingDebt = nil }
                .environmentObject(store)
        }
        .sheet(item: $payingDebt) { d in
            PaymentEditor(debt: d) { payment in
                store.addPayment(payment, to: d)
                payingDebt = nil
            }
            .environmentObject(store)
        }
    }

    // MARK: summary

    private var summaryRow: some View {
        HStack(spacing: 12) {
            sumCard("待偿还本金", liabilities.reduce(0) { $0 + $1.outstanding },
                    "arrow.up.right.circle.fill", Theme.warn,
                    "\(liabilities.filter { !$0.isSettled }.count) 笔未结清")
            sumCard("剩余待还总额", liabilities.reduce(0) { $0 + $1.remainingAmount },
                    "calendar.badge.clock", Theme.amber,
                    "含未付利息")
            sumCard("待收回", store.totalReceivable, "arrow.down.left.circle.fill", Theme.ok,
                    "\(receivables.filter { !$0.isSettled }.count) 笔在外")
            sumCard("本月已还", thisMonthPaid, "checkmark.circle.fill", Theme.blue,
                    "含所有债务还款")
            Button {
                creatingDebt = true
            } label: {
                VStack(spacing: 7) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 20))
                    Text("新增债务 / 借出")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 78)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.brandGradient))
                .shadow(color: Theme.blue.opacity(0.3), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .frame(width: 156)
        }
    }

    private var thisMonthPaid: Double {
        let interval = Calendar.current.dateInterval(of: .month, for: Date())
        return store.debts.flatMap { $0.payments }.filter {
            guard let interval else { return false }
            return interval.contains($0.date)
        }.reduce(0) { $0 + $1.amount }
    }

    private func sumCard(_ title: String, _ value: Double, _ icon: String,
                         _ tint: Color, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                IconBadge(symbol: icon, tint: tint, size: 26)
                Text(title).font(.system(size: 11)).foregroundStyle(Theme.inkSoft)
                Spacer()
            }
            Text(Fmt.amount(value))
                .font(.num(19, .bold))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(detail).font(.system(size: 9)).foregroundStyle(Theme.inkFaint)
        }
        .card(radius: 14, padding: 13)
        .frame(maxWidth: .infinity)
    }

    // MARK: sections

    private func section(title: String, subtitle: String, debts: [Debt], emptyText: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.inkFaint)
                Spacer()
                Text("\(debts.count) 笔")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.inkFaint)
            }

            if debts.isEmpty {
                EmptyHint(symbol: "checkmark.seal", title: emptyText, detail: "点击右上角「新增」开始登记")
                    .card(padding: 6)
            } else {
                VStack(spacing: 10) {
                    ForEach(debts) { d in
                        debtCard(d)
                    }
                }
            }
        }
    }

    private func debtCard(_ d: Debt) -> some View {
        let tint = d.direction.tint
        let isOpen = expanded.contains(d.id)
        return VStack(alignment: .leading, spacing: 11) {
            header(d, tint: tint)
            amountBlock(d, tint: tint)
            ProgressTrack(progress: d.progress, tint: tint, height: 6)
            metaRow(d, tint: tint)
            actionRow(d, tint: tint, isOpen: isOpen)
            if isOpen {
                scheduleSection(d, tint: tint)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .card(radius: 14, padding: 15)
        .contextMenu {
            Button("记一笔自定义还款") { payingDebt = d }
            Button("编辑") { editingDebt = d }
            Button("删除", role: .destructive) { store.deleteDebt(d) }
        }
    }

    // MARK: card pieces

    private func header(_ d: Debt, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            IconBadge(symbol: d.direction == .liability ? "creditcard.fill" : "person.2.fill",
                      tint: tint, size: 30)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(d.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    if d.isSettled {
                        TagChip(text: "已结清", tint: Theme.ok)
                    } else if d.remainingPeriods == 0 {
                        TagChip(text: "按期还完", tint: Theme.ok)
                    }
                }
                HStack(spacing: 6) {
                    Text(d.counterparty.isEmpty ? d.kind : "\(d.counterparty) · \(d.kind)")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Theme.inkFaint)
                        .lineLimit(1)
                    TagChip(text: d.method.label, tint: Theme.blueDeep)
                    if d.annualRate > 0 {
                        TagChip(text: String(format: "%.2f%%", d.annualRate), tint: Theme.amber)
                    } else {
                        TagChip(text: "免息", tint: Theme.ok)
                    }
                }
            }
            Spacer()
            Button {
                editingDebt = d
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.inkFaint)
            }
            .buttonStyle(.plain)
        }
    }

    private func amountBlock(_ d: Debt, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text("剩余待还").font(.system(size: 9)).foregroundStyle(Theme.inkFaint)
                Text(Fmt.amount(d.remainingAmount))
                    .font(.num(18, .bold))
                    .foregroundStyle(d.isSettled ? Theme.inkFaint : Theme.ink)
                    .monospacedDigit()
                Text("本金余额 " + Fmt.amount(d.outstanding))
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.inkFaint)
            }
            Rectangle().fill(Theme.lineSoft).frame(width: 1, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(d.method == .equalPrincipal ? "首期应还" : "每期应还")
                    .font(.system(size: 9)).foregroundStyle(Theme.inkFaint)
                Text(Fmt.amount(d.installmentAmount))
                    .font(.num(18, .bold))
                    .foregroundStyle(tint)
                    .monospacedDigit()
                Text("共 \(d.terms) 期")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.inkFaint)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("已还 \(d.paidPeriods)/\(d.terms) 期")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Theme.inkSoft)
                Text("\(Int(d.progress * 100))%")
                    .font(.num(15, .bold))
                    .foregroundStyle(tint)
                Text("剩余 \(d.remainingPeriods) 期")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.inkFaint)
            }
        }
    }

    private func metaRow(_ d: Debt, tint: Color) -> some View {
        HStack(spacing: 12) {
            Label(d.nextDueDate.map { "下期 " + Fmt.day.string(from: $0) } ?? "已还完",
                  systemImage: "calendar")
                .font(.system(size: 9))
                .foregroundStyle(Theme.inkFaint)
            Label("总还款 " + Fmt.compact(d.totalRepayment), systemImage: "sum")
                .font(.system(size: 9))
                .foregroundStyle(Theme.inkFaint)
            Label("利息 " + Fmt.compact(d.totalInterest), systemImage: "percent")
                .font(.system(size: 9))
                .foregroundStyle(Theme.inkFaint)
            Spacer()
        }
    }

    private func actionRow(_ d: Debt, tint: Color, isOpen: Bool) -> some View {
        HStack(spacing: 8) {
            if !d.isSettled && d.remainingPeriods > 0 {
                Button {
                    if let next = d.nextPeriod {
                        markPaid(d, period: next)
                    }
                } label: {
                    Label("本期还款", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(PrimaryButtonStyle(height: 27))
            }
            Button {
                payingDebt = d
            } label: {
                Label("自定义还款", systemImage: "plus")
                    .font(.system(size: 10, weight: .medium))
            }
            .buttonStyle(GhostButtonStyle(height: 27))

            Spacer()

            Button {
                withAnimation(.easeOut(duration: 0.18)) {
                    if isOpen { expanded.remove(d.id) } else { expanded.insert(d.id) }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(isOpen ? "收起分期计划" : "分期计划与记录")
                        .font(.system(size: 10, weight: .medium))
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(Theme.blue)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: schedule

    private func scheduleSection(_ d: Debt, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("分期计划")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text("\(d.method.label) · \(d.terms) 期")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.inkFaint)
                Spacer()
                Text("已还 " + Fmt.amount(d.paid))
                    .font(.num(9.5, .semibold))
                    .foregroundStyle(Theme.ok)
                Text("待还 " + Fmt.amount(d.remainingAmount))
                    .font(.num(9.5, .semibold))
                    .foregroundStyle(Theme.warn)
            }

            ScheduleTable(debt: d, tint: tint) { period in
                togglePeriod(d, period: period)
            }

            if !d.payments.filter({ $0.period == nil }).isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("自定义还款记录")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.inkFaint)
                    ForEach(d.payments.filter { $0.period == nil }) { p in
                        HStack(spacing: 6) {
                            Circle().fill(tint.opacity(0.5)).frame(width: 4, height: 4)
                            Text(Fmt.dayFull.string(from: p.date))
                                .font(.system(size: 9.5))
                                .foregroundStyle(Theme.inkSoft)
                            if !p.note.isEmpty {
                                Text(p.note).font(.system(size: 9)).foregroundStyle(Theme.inkFaint)
                            }
                            Spacer()
                            Text(Fmt.amount(p.amount))
                                .font(.num(10, .semibold))
                                .foregroundStyle(Theme.ink)
                            Button {
                                store.removePayment(p.id, from: d)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 7, weight: .bold))
                                    .foregroundStyle(Theme.inkFaint)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.lineSoft.opacity(0.45)))
    }

    // MARK: actions

    private func togglePeriod(_ d: Debt, period: Int) {
        if d.paidPeriodSet.contains(period) {
            if let p = d.payments.first(where: { $0.period == period }) {
                store.removePayment(p.id, from: d)
            }
        } else {
            markPaid(d, period: period)
        }
    }

    private func markPaid(_ d: Debt, period: Int) {
        guard let item = d.schedule.first(where: { $0.period == period }) else { return }
        let payment = DebtPayment(date: min(item.dueDate, Date().addingDays(400)),
                                  amount: item.payment,
                                  note: "第 \(period) 期",
                                  period: period)
        store.addPayment(payment, to: d)
    }
}

// MARK: - 分期计划表

struct ScheduleTable: View {
    var debt: Debt
    var tint: Color
    var onToggle: (Int) -> Void

    private var paid: Set<Int> { debt.paidPeriodSet }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 0) {
                    ForEach(debt.schedule) { item in
                        row(item)
                        if item.period != debt.schedule.count {
                            Rectangle().fill(Theme.lineSoft.opacity(0.7)).frame(height: 1)
                        }
                    }
                }
            }
            .frame(maxHeight: 196)
        }
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 1)
        )
    }

    private var header: some View {
        HStack(spacing: 0) {
            Text("期").frame(width: 34, alignment: .center)
            Text("到期日").frame(width: 92, alignment: .leading)
            Text("应还").frame(maxWidth: .infinity, alignment: .trailing)
            Text("本金").frame(maxWidth: .infinity, alignment: .trailing)
            Text("利息").frame(maxWidth: .infinity, alignment: .trailing)
            Text("余额").frame(maxWidth: .infinity, alignment: .trailing)
            Text("状态").frame(width: 44, alignment: .center)
        }
        .font(.system(size: 9, weight: .semibold))
        .foregroundStyle(Theme.inkFaint)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color(hex: 0xF8FBFF))
    }

    private func row(_ item: Installment) -> some View {
        let isPaid = paid.contains(item.period)
        let isNext = debt.nextPeriod == item.period
        return HStack(spacing: 0) {
            Text("\(item.period)")
                .font(.num(9.5, .semibold))
                .foregroundStyle(isPaid ? Theme.inkFaint : Theme.ink2)
                .frame(width: 34, alignment: .center)
            Text(Fmt.dayFull.string(from: item.dueDate))
                .font(.system(size: 9))
                .foregroundStyle(isPaid ? Theme.inkFaint : Theme.inkSoft)
                .frame(width: 92, alignment: .leading)
            Text(Fmt.amount(item.payment))
                .font(.num(9.5, .semibold))
                .foregroundStyle(isPaid ? Theme.inkFaint : Theme.ink)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text(Fmt.amount(item.principalPart))
                .font(.num(9))
                .foregroundStyle(Theme.inkFaint)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text(Fmt.amount(item.interestPart))
                .font(.num(9))
                .foregroundStyle(Theme.amber)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text(Fmt.amount(item.remaining))
                .font(.num(9))
                .foregroundStyle(Theme.inkFaint)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Button {
                onToggle(item.period)
            } label: {
                ZStack {
                    Circle()
                        .fill(isPaid ? Theme.ok : (isNext ? Theme.blue.opacity(0.14) : Color.white))
                    Circle()
                        .strokeBorder(isPaid ? Theme.ok : (isNext ? Theme.blue : Theme.line), lineWidth: 1)
                    if isPaid {
                        Image(systemName: "checkmark")
                            .font(.system(size: 7, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 15, height: 15)
            }
            .buttonStyle(.plain)
            .frame(width: 44)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(isPaid ? Theme.ok.opacity(0.045) : (isNext ? Theme.blue.opacity(0.04) : Color.white))
    }
}
