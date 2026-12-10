import SwiftUI

struct EntryView: View {
    @EnvironmentObject var store: AppStore
    @State private var savedCount = 0

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            HStack(alignment: .top, spacing: 16) {
                EntryForm(mode: .create) { entry in
                    store.saveEntry(entry)
                    store.notifyInline("已记入\(entry.kind.label) \(entry.amount.yuan) · \(entry.category)")
                    savedCount += 1
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 16) {
                    monthSummary
                    quickStats
                    securityNote
                }
                .frame(width: 300)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    private var monthSummary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("本月摘要")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Theme.ink)

            HStack(spacing: 8) {
                summaryCell("收入", store.income(), Theme.blue)
                summaryCell("支出", store.expense(), Color(hex: 0x475569))
            }
            HStack(spacing: 8) {
                summaryCell("结余", store.balance(), Theme.sky)
                summaryCell("笔数", Double(store.entries.inMonth(Date()).count), Theme.blueDeep, isCount: true)
            }

            if savedCount > 0 {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Theme.ok)
                    Text("本次登录已登记 \(savedCount) 笔")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Theme.inkSoft)
                }
            }
        }
        .card(padding: 16)
    }

    private func summaryCell(_ title: String, _ value: Double, _ tint: Color, isCount: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9.5))
                .foregroundStyle(Theme.inkFaint)
            Text(isCount ? "\(Int(value))" : Fmt.compact(value))
                .font(.num(14, .bold))
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(tint.opacity(0.06)))
    }

    private var quickStats: some View {
        let top = Array(store.entries.groupedByCategory(.expense).prefix(4))
        return VStack(alignment: .leading, spacing: 10) {
            Text("高频支出分类")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Theme.ink)
            if top.isEmpty {
                Text("暂无数据")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.inkFaint)
            } else {
                let maxV = max(top.first?.1 ?? 1, 1)
                ForEach(0..<top.count, id: \.self) { idx in
                        let item = top[idx]
                    RatioBar(label: item.0,
                             value: item.1,
                             ratio: item.1 / maxV,
                             tint: Theme.blue,
                             symbol: Categories.symbol(for: item.0))
                }
            }
        }
        .card(padding: 16)
    }

    private var securityNote: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.blue)
                Text("写入前先加密")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
            Text("本条记录序列化后由 AES-256-GCM 整包加密（随机 96 位 nonce），以密文 BLOB 写入本地 SQLite；密钥不落盘。")
                .font(.system(size: 10))
                .foregroundStyle(Theme.inkSoft)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            Text("KEY " + store.keyFingerprint)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(Theme.inkFaint)
        }
        .card(padding: 16)
    }
}

// MARK: - Form

struct EntryForm: View {
    enum Mode { case create, edit }

    @EnvironmentObject var store: AppStore
    var mode: Mode
    var original: LedgerEntry?
    var onSave: (LedgerEntry) -> Void
    var onCancel: (() -> Void)? = nil

    @State private var kind: EntryKind = .expense
    @State private var amountText = ""
    @State private var category = "餐饮"
    @State private var customCategory = ""
    @State private var wallet = "微信"
    @State private var note = ""
    @State private var date = Date()
    @State private var error: String?
    @State private var flash = false
    @Namespace private var seg

    init(mode: Mode, original: LedgerEntry? = nil,
         onSave: @escaping (LedgerEntry) -> Void,
         onCancel: (() -> Void)? = nil) {
        self.mode = mode
        self.original = original
        self.onSave = onSave
        self.onCancel = onCancel
        _kind = State(initialValue: original?.kind ?? .expense)
        _amountText = State(initialValue: original.map { String(format: "%.2f", $0.amount) } ?? "")
        let raw = original?.category ?? "餐饮"
        if let detail = Categories.customDetail(from: raw),
           let sentinel = Categories.customSentinels.first(where: { raw.hasPrefix($0) }) {
            _category = State(initialValue: sentinel)
            _customCategory = State(initialValue: detail)
        } else {
            _category = State(initialValue: Categories.isCustomSentinel(raw) ? raw : raw)
            _customCategory = State(initialValue: "")
        }
        _wallet = State(initialValue: original?.wallet ?? "微信")
        _note = State(initialValue: original?.note ?? "")
        _date = State(initialValue: original?.date ?? Date())
    }

    private var amount: Double { Double(amountText) ?? 0 }

    private var accent: Color { kind == .income ? Theme.blue : Theme.blueDeep }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            amountBlock
            Divider().overlay(Theme.lineSoft)
            categoryBlock
            Divider().overlay(Theme.lineSoft)
            detailBlock
            if let error {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.circle.fill").font(.system(size: 10))
                    Text(error).font(.system(size: 11))
                }
                .foregroundStyle(Theme.warn)
            }
            actionBar
        }
        .card(radius: 18, padding: 22)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(mode == .create ? "登记一笔" : "编辑记录")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(mode == .create ? "金额、分类、日期，三步结束" : "修改后将重新加密写入数据库")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.inkFaint)
            }
            Spacer()
            PillSegment(items: [(EntryKind.expense, "支出"), (EntryKind.income, "收入")],
                        selection: $kind, namespace: seg,
                        tint: { $0 == .income ? Theme.blue : Theme.blueDeep })
                .onChange(of: kind) { newValue in
                    if !Categories.list(newValue).contains(category) {
                        category = Categories.list(newValue).first ?? ""
                    }
                    customCategory = ""
                }
        }
    }

    private var amountBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("金额")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Theme.inkFaint)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("¥")
                    .font(.num(22, .medium))
                    .foregroundStyle(kind.tint.opacity(0.65))
                TextField("0.00", text: $amountText)
                    .textFieldStyle(.plain)
                    .font(.num(34, .bold))
                    .foregroundStyle(flash ? Theme.ok : Theme.ink)
                    .monospacedDigit()
                    .frame(maxWidth: 300)
                    .onChange(of: amountText) { newValue in
                        let filtered = newValue.filter { "0123456789.".contains($0) }
                        if filtered != newValue { amountText = filtered }
                        if filtered.components(separatedBy: ".").count > 2 {
                            amountText = String(filtered.dropLast())
                        }
                    }
                Spacer()
                HStack(spacing: 6) {
                    ForEach([50.0, 100.0, 200.0, 500.0], id: \.self) { v in
                        Button("\(Int(v))") {
                            let cur = Double(amountText) ?? 0
                            amountText = String(format: "%.2f", cur + v)
                        }
                        .buttonStyle(.plain)
                        .font(.num(10.5, .medium))
                        .foregroundStyle(Theme.ink2)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Theme.lineSoft))
                    }
                }
            }
            Rectangle()
                .fill(LinearGradient(colors: [kind.tint.opacity(0.6), Theme.lineSoft],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(height: 1.5)
        }
    }

    private var categoryBlock: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("分类")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.inkFaint)
                Spacer()
                Text("\(Categories.list(kind).count) 个可选")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.inkFaint)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 5), spacing: 7) {
                ForEach(Categories.list(kind), id: \.self) { cat in
                    let on = cat == category
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { category = cat }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: Categories.symbol(for: cat))
                                .font(.system(size: 13, weight: .medium))
                            Text(cat)
                                .font(.system(size: 10.5, weight: on ? .semibold : .regular))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 51)
                        .foregroundStyle(on ? Color.white : Theme.ink2)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(on ? AnyShapeStyle(Theme.brandGradient)
                                      : AnyShapeStyle(Color(hex: 0xF7FAFF)))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(on ? Color.clear : Theme.line, lineWidth: 1)
                        )
                        .shadow(color: on ? Theme.blue.opacity(0.25) : .clear, radius: 6, y: 2)
                    }
                    .buttonStyle(.plain)
                }
            }

            // 「其他支出 / 其他收入」→ 补充自定义名称
            if Categories.isCustomSentinel(category) {
                HStack(spacing: 7) {
                    Image(systemName: "pencil.line")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.blue)
                    TextField("补充具体分类，如：宠物医疗 / 装修材料",
                              text: $customCategory)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.ink)
                    if !customCategory.isEmpty {
                        Button {
                            customCategory = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.inkFaint)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.blue.opacity(0.055))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Theme.blue.opacity(0.32), lineWidth: 1)
                )
                .transition(.opacity.combined(with: .move(edge: .top)))

                if !customCategory.isEmpty {
                    HStack(spacing: 4) {
                        Text("将记为")
                            .font(.system(size: 9))
                            .foregroundStyle(Theme.inkFaint)
                        TagChip(text: Categories.compose(category, detail: customCategory), tint: Theme.blue)
                        Spacer()
                    }
                }
            }
        }
        .animation(.easeOut(duration: 0.16), value: category)
    }

    private var detailBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("日期")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Theme.inkFaint)
                    DatePicker("", selection: $date, displayedComponents: [.date])
                        .datePickerStyle(.field)
                        .labelsHidden()
                        .frame(width: 132)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("支付账户")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Theme.inkFaint)
                    HStack(spacing: 5) {
                        ForEach(Categories.wallets, id: \.self) { w in
                            let on = w == wallet
                            Button {
                                wallet = w
                            } label: {
                                Text(w)
                                    .font(.system(size: 10))
                                    .foregroundStyle(on ? Color.white : Theme.inkSoft)
                                    .padding(.horizontal, 8)
                                    .frame(height: 24)
                                    .background(
                                        Capsule().fill(on ? Theme.blueDeep : Color(hex: 0xF2F6FD))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("备注")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.inkFaint)
                TextField("可选，例如：和朋友聚餐", text: $note)
                    .fieldBox(height: 36)
            }
        }
    }

    private var actionBar: some View {
        HStack(spacing: 10) {
            if let onCancel {
                Button("取消") { onCancel() }
                    .buttonStyle(GhostButtonStyle(height: 36))
            }
            Button(mode == .create ? "保存并继续记账" : "保存修改") {
                submit()
            }
            .buttonStyle(PrimaryButtonStyle(fullWidth: true, height: 38))

            if mode == .edit, let original {
                Button(role: .destructive) {
                    store.deleteEntry(original)
                    onCancel?()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11))
                }
                .buttonStyle(GhostButtonStyle(height: 38, tint: Theme.warn))
            }
        }
    }

    private func submit() {
        error = nil
        guard amount > 0 else {
            withAnimation { error = "请输入大于 0 的金额" }
            return
        }
        guard amount.isFinite, amount < 1_000_000_000 else {
            withAnimation { error = "金额超出可记录范围" }
            return
        }
        var entry = original ?? LedgerEntry(kind: kind, amount: amount, category: category,
                                           wallet: wallet, note: note, date: date)
        entry.kind = kind
        entry.amount = (amount * 100).rounded() / 100
        entry.category = Categories.isCustomSentinel(category)
            ? Categories.compose(category, detail: customCategory)
            : category
        entry.wallet = wallet
        entry.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.date = date

        onSave(entry)

        withAnimation(.easeOut(duration: 0.2)) { flash = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            withAnimation { flash = false }
        }
        if mode == .create {
            amountText = ""
            note = ""
            date = Date()
            customCategory = ""
        }
    }
}
