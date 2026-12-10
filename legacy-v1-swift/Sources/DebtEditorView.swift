import SwiftUI

// MARK: - 债务 / 借出 编辑器

struct DebtEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var debt: Debt?
    var onSave: (Debt) -> Void

    enum RateMode { case byRate, byTotal }

    @State private var title = ""
    @State private var counterparty = ""
    @State private var direction: DebtDirection = .liability
    @State private var kind = "房贷"
    @State private var customKind = ""
    @State private var principalText = ""
    @State private var startDate = Date()
    @State private var method: RepaymentMethod = .equalInstallment
    @State private var terms = 12
    @State private var customTermText = ""
    @State private var rateMode: RateMode = .byRate
    @State private var rateText = "0"
    @State private var totalText = ""
    @State private var note = ""

    @State private var syncing = false

    private let kinds = ["房贷", "车贷", "信用卡", "消费贷", "花呗借呗", "亲友借款", "其他"]

    // MARK: derived

    private var principal: Double { Double(principalText) ?? 0 }
    private var rate: Double { Double(rateText) ?? 0 }
    private var totalInput: Double { Double(totalText) ?? 0 }

    private var validTerms: Int { max(1, min(terms, DebtCalculator.maxTerms)) }

    private var quote: PlanQuote {
        DebtCalculator.quote(principal: principal, annualRate: rate,
                             terms: validTerms, method: method)
    }

    /// 用于对比的期数（去重排序，含当前自定义值）
    private var compareTerms: [Int] {
        var list = DebtCalculator.presetTerms
        if !list.contains(validTerms) { list.append(validTerms); list.sort() }
        return list
    }

    private var canSave: Bool {
        principal > 0 && validTerms > 0
    }

    // MARK: body

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider().overlay(Theme.lineSoft)
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 14) {
                    basicSection
                    amountSection
                    planSection
                    compareSection
                    noteSection
                }
                .padding(18)
            }
            Divider().overlay(Theme.lineSoft)
            bottomBar
        }
        .frame(width: 700, height: 720)
        .background(Theme.canvas)
        .onAppear(perform: load)
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            IconBadge(symbol: debt == nil ? "plus.circle.fill" : "square.and.pencil",
                      tint: Theme.blue, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(debt == nil ? "新增债务 / 借出" : "编辑债务")
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text("填写本金与期数，自动算出每期应还与年利率")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.inkFaint)
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.inkSoft)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(Color.white)
    }

    // MARK: sections

    private var basicSection: some View {
        sectionCard("基本信息", icon: "doc.text.fill") {
            VStack(alignment: .leading, spacing: 11) {
                Picker("", selection: $direction) {
                    Text("我欠他人 / 贷款").tag(DebtDirection.liability)
                    Text("他人欠我").tag(DebtDirection.receivable)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                HStack(spacing: 10) {
                    labeled("名称") {
                        TextField(direction == .liability ? "例如：车贷 / 信用卡分期"
                                                          : "例如：借给同事",
                                  text: $title)
                            .fieldBox(height: 32)
                    }
                    labeled("关联方") {
                        TextField("例如：招商银行 / 王同学", text: $counterparty)
                            .fieldBox(height: 32)
                    }
                }

                HStack(spacing: 8) {
                    labeled("类型") {
                        Picker("", selection: $kind) {
                            ForEach(kinds, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 132)
                    }
                    if kind == "其他" {
                        labeled("自定义类型") {
                            TextField("输入具体类型，如：装修贷", text: $customKind)
                                .fieldBox(height: 32)
                        }
                        .transition(.opacity.combined(with: .move(edge: .leading)))
                    } else {
                        Spacer(minLength: 0)
                    }
                }
                .animation(.easeOut(duration: 0.16), value: kind)

                HStack(spacing: 10) {
                    labeled("本金") {
                        moneyField($principalText, placeholder: "0.00")
                    }
                    labeled("起始日期") {
                        DatePicker("", selection: $startDate, displayedComponents: [.date])
                            .datePickerStyle(.field)
                            .labelsHidden()
                            .frame(width: 124)
                    }
                }
            }
        }
    }

    private var amountSection: some View {
        sectionCard("还款方式与期数", icon: "calendar.badge.clock") {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 8) {
                    ForEach(RepaymentMethod.allCases) { m in
                        methodChip(m)
                    }
                }

                Text(method.hint)
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.inkFaint)

                HStack(spacing: 6) {
                    Text("期数")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.inkFaint)
                        .frame(width: 30, alignment: .leading)
                    ForEach(DebtCalculator.presetTerms, id: \.self) { t in
                        termChip(t)
                    }
                    Spacer(minLength: 0)
                }

                HStack(spacing: 6) {
                    Text("自定义")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Theme.inkFaint)
                    TextField("1–600", text: $customTermText)
                        .fieldBox(height: 26)
                        .frame(width: 66)
                        .onChange(of: customTermText) { v in
                            let digits = v.filter { $0.isNumber }
                            if digits != v { customTermText = digits }
                            if let n = Int(digits), n >= 1, n <= DebtCalculator.maxTerms {
                                terms = n
                                syncFromRate()
                            }
                        }
                    Text("当前 \(validTerms) 期")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Theme.blue)
                    Spacer()
                }
            }
        }
    }

    private var planSection: some View {
        sectionCard("利率与还款额", icon: "percent") {
            VStack(alignment: .leading, spacing: 11) {
                // 双通道输入
                HStack(spacing: 10) {
                    rateField
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.blue.opacity(0.55))
                    totalField
                }

                if let remark = DebtCalculator.rateRemark(rate) {
                    HStack(spacing: 5) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 8.5))
                            .foregroundStyle(Theme.blue.opacity(0.7))
                        Text(remark)
                            .font(.system(size: 9))
                            .foregroundStyle(Theme.inkFaint)
                        Spacer()
                    }
                }

                // 核心试算结果
                HStack(spacing: 0) {
                    metric("每期应还",
                           method == .equalPrincipal
                            ? "\(Fmt.amount(quote.firstPayment)) → \(Fmt.amount(quote.lastPayment))"
                            : Fmt.amount(quote.firstPayment),
                           Theme.blue, emphasis: true)
                    metricDivider
                    metric("总利息", Fmt.amount(quote.totalInterest), Theme.amber)
                    metricDivider
                    metric("总还款", Fmt.amount(quote.totalPayment), Theme.ink2)
                    metricDivider
                    metric("总期数", "\(validTerms) 期", Theme.ink2)
                }
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.blue.opacity(0.045)))

                if principal > 0 {
                    let lastDate = DebtCalculator.dueDate(start: startDate, terms: validTerms)
                    HStack(spacing: 5) {
                        Image(systemName: "flag.checkered")
                            .font(.system(size: 8.5))
                            .foregroundStyle(Theme.inkFaint)
                        Text("最后一期到期日 " + Fmt.dayFull.string(from: lastDate))
                            .font(.system(size: 9))
                            .foregroundStyle(Theme.inkFaint)
                        Spacer()
                    }
                }
            }
        }
    }

    private var rateField: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text("年利率")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(rateMode == .byRate ? Theme.blue : Theme.inkFaint)
                Text("%").font(.system(size: 9)).foregroundStyle(Theme.inkFaint)
                Spacer()
                if rateMode == .byTotal {
                    TagChip(text: "已反算", tint: Theme.ok)
                }
            }
            TextField("0.00", text: $rateText)
                .textFieldStyle(.plain)
                .font(.num(15, .semibold))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .padding(.horizontal, 10)
                .frame(height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(rateMode == .byRate ? Theme.blue.opacity(0.06) : Color(hex: 0xF8FBFF))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(rateMode == .byRate ? Theme.blue.opacity(0.45) : Theme.line, lineWidth: 1)
                )
                .onChange(of: rateText) { v in
                    let filtered = filterNumber(v)
                    if filtered != v { rateText = filtered; return }
                    guard !syncing else { return }
                    rateMode = .byRate
                    syncFromRate()
                }
        }
    }

    private var totalField: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text("总还款额")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(rateMode == .byTotal ? Theme.blue : Theme.inkFaint)
                Spacer()
                if rateMode == .byTotal {
                    TagChip(text: "据此算利率", tint: Theme.blueDeep)
                }
            }
            TextField("本金 + 全部利息", text: $totalText)
                .textFieldStyle(.plain)
                .font(.num(15, .semibold))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .padding(.horizontal, 10)
                .frame(height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(rateMode == .byTotal ? Theme.blue.opacity(0.06) : Color(hex: 0xF8FBFF))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(rateMode == .byTotal ? Theme.blue.opacity(0.45) : Theme.line, lineWidth: 1)
                )
                .onChange(of: totalText) { v in
                    let filtered = filterNumber(v)
                    if filtered != v { totalText = filtered; return }
                    guard !syncing else { return }
                    rateMode = .byTotal
                    syncFromTotal()
                }
        }
    }

    private func metric(_ title: String, _ value: String, _ tint: Color,
                        emphasis: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 9)).foregroundStyle(Theme.inkFaint)
            Text(value)
                .font(.num(emphasis ? 14 : 12.5, .bold))
                .foregroundStyle(tint)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity)
    }

    private var metricDivider: some View {
        Rectangle().fill(Theme.lineSoft).frame(width: 1, height: 24)
    }

    private var compareSection: some View {
        sectionCard("各期数试算对比", icon: "tablecells") {
            VStack(spacing: 0) {
                compareHeader
                ForEach(compareTerms, id: \.self) { t in
                    compareRow(t)
                    if t != compareTerms.last {
                        Rectangle().fill(Theme.lineSoft).frame(height: 1)
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            )
        }
    }

    private var compareHeader: some View {
        HStack(spacing: 0) {
            Text("期数").frame(width: 66, alignment: .leading)
            Text("每期应还").frame(maxWidth: .infinity, alignment: .trailing)
            Text("总利息").frame(maxWidth: .infinity, alignment: .trailing)
            Text("总还款").frame(maxWidth: .infinity, alignment: .trailing)
            Text("操作").frame(width: 46, alignment: .trailing)
        }
        .font(.system(size: 9, weight: .semibold))
        .foregroundStyle(Theme.inkFaint)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(Color(hex: 0xF8FBFF))
    }

    private func compareRow(_ t: Int) -> some View {
        let q = DebtCalculator.quote(principal: principal, annualRate: rate,
                                     terms: t, method: method)
        let selected = t == validTerms
        return HStack(spacing: 0) {
            HStack(spacing: 4) {
                Text("\(t)")
                    .font(.num(10, .semibold))
                    .foregroundStyle(selected ? Theme.blue : Theme.ink)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(Theme.blue)
                }
            }
            .frame(width: 66, alignment: .leading)

            Text(q.isFlat ? Fmt.amount(q.firstPayment) : q.monthlyText)
                .font(.num(10, selected ? .bold : .medium))
                .foregroundStyle(selected ? Theme.blue : Theme.ink)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text(Fmt.amount(q.totalInterest))
                .font(.num(10))
                .foregroundStyle(Theme.amber)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text(Fmt.amount(q.totalPayment))
                .font(.num(10))
                .foregroundStyle(Theme.ink2)
                .frame(maxWidth: .infinity, alignment: .trailing)

            Button {
                terms = t
                customTermText = ""
                syncFromRate()
            } label: {
                Text(selected ? "已选" : "选用")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(selected ? Theme.inkFaint : Theme.blue)
            }
            .buttonStyle(.plain)
            .disabled(selected)
            .frame(width: 46, alignment: .trailing)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(selected ? Theme.blue.opacity(0.05) : Color.white)
    }

    private var noteSection: some View {
        sectionCard("备注", icon: "text.alignleft") {
            TextField("可选，例如：首付 30%，剩余分 36 期", text: $note)
                .fieldBox(height: 32)
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 10) {
            if let debt {
                Button(role: .destructive) {
                    store.deleteDebt(debt)
                    dismiss()
                } label: {
                    Image(systemName: "trash").font(.system(size: 11))
                }
                .buttonStyle(GhostButtonStyle(height: 34, tint: Theme.warn))
            }
            Button("取消") { dismiss() }
                .buttonStyle(GhostButtonStyle(height: 34))

            Spacer()

            if principal > 0 {
                Text("每期 " + Fmt.amount(quote.firstPayment) + " × " + "\(validTerms) 期")
                    .font(.num(10.5, .medium))
                    .foregroundStyle(Theme.inkSoft)
                    .monospacedDigit()
            }

            Button(debt == nil ? "创建" : "保存") { save() }
                .buttonStyle(PrimaryButtonStyle(height: 34))
                .disabled(!canSave)
                .opacity(canSave ? 1 : 0.55)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .background(Color.white)
    }

    // MARK: pieces

    private func sectionCard<C: View>(_ title: String, icon: String,
                                      @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.blue)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
            }
            content()
        }
        .padding(13)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 1)
        )
    }

    private func labeled<C: View>(_ label: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(Theme.inkFaint)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func moneyField(_ text: Binding<String>, placeholder: String) -> some View {
        HStack(spacing: 4) {
            Text("¥").font(.num(11, .medium)).foregroundStyle(Theme.inkFaint)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.num(13, .semibold))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .onChange(of: text.wrappedValue) { v in
                    let filtered = filterNumber(v)
                    if filtered != v { text.wrappedValue = filtered; return }
                    guard !syncing else { return }
                    if rateMode == .byRate { syncFromRate() } else { syncFromTotal() }
                }
        }
        .padding(.horizontal, 9)
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0xF8FBFF)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
    }

    private func methodChip(_ m: RepaymentMethod) -> some View {
        let on = method == m
        return Button {
            method = m
            rateMode = .byRate
            syncFromRate()
        } label: {
            VStack(spacing: 2) {
                Text(m.label)
                    .font(.system(size: 10.5, weight: on ? .semibold : .regular))
                Text(m == .equalInstallment ? "月供固定"
                     : (m == .equalPrincipal ? "月供递减" : "到期还本"))
                    .font(.system(size: 8))
                    .opacity(0.75)
            }
            .foregroundStyle(on ? Color.white : Theme.ink2)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(on ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(Color(hex: 0xF7FAFF)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(on ? Color.clear : Theme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func termChip(_ t: Int) -> some View {
        let on = terms == t
        return Button {
            terms = t
            customTermText = ""
            syncFromRate()
        } label: {
            Text("\(t)")
                .font(.num(10.5, on ? .bold : .medium))
                .foregroundStyle(on ? Color.white : Theme.inkSoft)
                .frame(width: 34, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(on ? Theme.blue : Color(hex: 0xF2F6FD))
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: sync

    private func filterNumber(_ s: String) -> String {
        var out = s.filter { "0123456789.".contains($0) }
        if out.components(separatedBy: ".").count > 2 {
            out = String(out.dropLast())
        }
        return out
    }

    private func syncFromRate() {
        guard !syncing else { return }
        syncing = true
        let q = quote
        totalText = q.totalPayment > 0 ? String(format: "%.2f", q.totalPayment) : ""
        syncing = false
    }

    private func syncFromTotal() {
        guard !syncing else { return }
        guard principal > 0, totalInput > principal else { return }
        syncing = true
        if let r = DebtCalculator.impliedAnnualRate(principal: principal,
                                                    totalRepayment: totalInput,
                                                    terms: validTerms,
                                                    method: method) {
            rateText = trimmedNumber(r)
        }
        syncing = false
    }

    private func trimmedNumber(_ v: Double) -> String {
        let s = String(format: "%.4f", v)
        var t = s
        while t.contains(".") && (t.hasSuffix("0") || t.hasSuffix(".")) {
            t.removeLast()
        }
        return t
    }

    // MARK: load / save

    private func load() {
        guard let d = debt else {
            rateText = "0"
            rateMode = .byRate
            terms = 12
            return
        }
        title = d.title
        counterparty = d.counterparty
        direction = d.direction
        if kinds.contains(d.kind) {
            kind = d.kind
        } else {
            kind = "其他"
            customKind = d.kind
        }
        principalText = String(format: "%.2f", d.principal)
        startDate = d.startDate
        method = d.effectivePlan.method
        terms = d.effectivePlan.terms
        rateText = trimmedNumber(d.annualRate)
        note = d.note
        rateMode = .byRate
        if d.effectivePlan.totalRepayment > d.principal + 0.005 {
            totalText = String(format: "%.2f", d.effectivePlan.totalRepayment)
        } else {
            syncFromRate()
        }
    }

    private func save() {
        let finalKind = kind == "其他"
            ? Categories.compose("其他", detail: customKind)
            : kind
        let finalRate = rate

        var d = debt ?? Debt(title: title, counterparty: counterparty, direction: direction,
                             kind: finalKind, principal: principal, startDate: startDate,
                             dueDate: DebtCalculator.dueDate(start: startDate, terms: validTerms),
                             annualRate: finalRate, note: note)
        d.title = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (customKind.isEmpty ? finalKind : customKind)
            : title.trimmingCharacters(in: .whitespacesAndNewlines)
        d.counterparty = counterparty.trimmingCharacters(in: .whitespacesAndNewlines)
        d.direction = direction
        d.kind = finalKind
        d.principal = principal
        d.startDate = startDate
        d.annualRate = finalRate
        d.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        d.dueDate = DebtCalculator.dueDate(start: startDate, terms: validTerms)
        d.plan = DebtPlan(terms: validTerms, method: method,
                          totalRepayment: quote.totalPayment)
        onSave(d)
        dismiss()
    }
}

// MARK: - 还款记录 / 自定义还款

struct PaymentEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var debt: Debt
    var onSave: (DebtPayment) -> Void

    @State private var amountText = ""
    @State private var date = Date()
    @State private var note = ""
    @State private var period: Int?

    private var amount: Double { Double(amountText) ?? 0 }

    /// 可选的未还期
    private var openPeriods: [Installment] {
        debt.schedule.filter { !debt.paidPeriodSet.contains($0.period) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if !openPeriods.isEmpty {
                periodPicker
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("还款金额")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Theme.inkFaint)
                    Spacer()
                    if let p = period,
                       let item = openPeriods.first(where: { $0.period == p }) {
                        Text("本期应还 " + Fmt.amount(item.payment))
                            .font(.system(size: 9))
                            .foregroundStyle(Theme.inkFaint)
                    }
                }
                HStack(spacing: 4) {
                    Text("¥").font(.num(13, .medium)).foregroundStyle(Theme.inkFaint)
                    TextField("0.00", text: $amountText)
                        .textFieldStyle(.plain)
                        .font(.num(18, .bold))
                        .foregroundStyle(Theme.ink)
                        .monospacedDigit()
                        .onChange(of: amountText) { v in
                            let f = v.filter { "0123456789.".contains($0) }
                            if f != v { amountText = f }
                        }
                }
                .padding(.horizontal, 10)
                .frame(height: 42)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: 0xF8FBFF)))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("日期").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.inkFaint)
                    DatePicker("", selection: $date, displayedComponents: [.date])
                        .datePickerStyle(.field).labelsHidden().frame(width: 120)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text("备注").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.inkFaint)
                    TextField("可选", text: $note).fieldBox(height: 30)
                }
            }

            HStack(spacing: 8) {
                Button("全额结清") {
                    amountText = String(format: "%.2f", debt.remainingAmount)
                    period = nil
                }
                .buttonStyle(GhostButtonStyle(height: 30))
                Spacer()
                Button("取消") { dismiss() }.buttonStyle(GhostButtonStyle(height: 30))
                Button("保存") {
                    onSave(DebtPayment(date: date, amount: amount,
                                       note: note.isEmpty ? (period.map { "第 \($0) 期" } ?? "") : note,
                                       period: period))
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle(height: 30))
                .disabled(amount <= 0)
            }
        }
        .padding(20)
        .frame(width: 420)
        .background(Theme.canvas)
        .onAppear {
            if let next = debt.nextPeriod,
               let item = openPeriods.first(where: { $0.period == next }) {
                period = next
                amountText = String(format: "%.2f", item.payment)
                date = item.dueDate
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("记录还款")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.ink)
            HStack(spacing: 8) {
                Text(debt.title)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.inkSoft)
                TagChip(text: "剩余待还 " + Fmt.amount(debt.remainingAmount), tint: Theme.warn)
                TagChip(text: "\(debt.remainingPeriods) 期未还", tint: Theme.blueDeep)
            }
        }
    }

    private var periodPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("关联分期")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.inkFaint)
                Spacer()
                Button(period == nil ? "不关联" : "取消关联") {
                    period = nil
                }
                .buttonStyle(.plain)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(Theme.blue)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(openPeriods.prefix(60)) { item in
                        let on = period == item.period
                        Button {
                            period = item.period
                            amountText = String(format: "%.2f", item.payment)
                            date = item.dueDate
                        } label: {
                            VStack(spacing: 1) {
                                Text("第 \(item.period) 期")
                                    .font(.system(size: 9.5, weight: on ? .semibold : .regular))
                                Text(Fmt.amount(item.payment))
                                    .font(.num(9, on ? .semibold : .regular))
                            }
                            .foregroundStyle(on ? Color.white : Theme.ink2)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(on ? Theme.blue : Color(hex: 0xF2F6FD))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
