import SwiftUI

// MARK: - 计算模型

struct InsuranceItem: Identifiable {
    var id: String { name }
    var name: String
    var personalRate: Double      // 个人比例（%）
    var companyRate: Double       // 单位比例（%）
    var fixedPersonal: Double = 0 // 个人固定额（如大病互助 3 元）
    var base: Double
    var note: String = ""

    var personal: Double { base * personalRate / 100 + fixedPersonal }
    var company: Double { base * companyRate / 100 }
}

struct InsuranceResult {
    var items: [InsuranceItem]
    var gross: Double
    var personalTotal: Double
    var companyTotal: Double
    var taxable: Double
    var tax: Double
    var net: Double
    var companyCost: Double

    var effectiveRate: Double { gross > 0 ? (gross - net) / gross : 0 }
}

enum InsuranceEngine {
    /// 各地常用缴费基数参考区间（仅作默认值，可在界面手动调整）
    static let presets: [(String, Double, Double)] = [
        ("北京", 6821, 35283),
        ("上海", 7384, 36921),
        ("广州", 5284, 26421),
        ("深圳", 4492, 27501),
        ("杭州", 4462, 24930),
        ("成都", 4071, 20355),
        ("南京", 4494, 24042),
        ("自定义", 6000, 40000)
    ]

    static func range(for city: String) -> (Double, Double) {
        presets.first { $0.0 == city }.map { ($0.1, $0.2) } ?? (6000, 40000)
    }

    static func calculate(params: InsuranceParams, gross: Double) -> InsuranceResult {
        // 基数区间：自定义优先
        let (low, high) = params.custom.map { ($0.baseLow, $0.baseHigh) } ?? range(for: params.city)
        let base = min(max(params.base, max(low, 0)), max(high, low))

        var items: [InsuranceItem]

        if params.customRates {
            let cfg = params.custom ?? InsuranceCustom()
            items = cfg.rates.map {
                InsuranceItem(name: $0.name.isEmpty ? "未命名" : $0.name,
                              personalRate: $0.personal,
                              companyRate: $0.company,
                              fixedPersonal: $0.fixedPersonal,
                              base: base)
            }
            for e in cfg.extra where !e.name.trimmingCharacters(in: .whitespaces).isEmpty {
                items.append(InsuranceItem(name: e.name,
                                           personalRate: e.personal,
                                           companyRate: e.company,
                                           fixedPersonal: e.fixed,
                                           base: base,
                                           note: "附加项目"))
            }
        } else {
            items = [
                InsuranceItem(name: "养老保险", personalRate: 8, companyRate: 16, base: base),
                InsuranceItem(name: "医疗保险", personalRate: 2, companyRate: 9.5, fixedPersonal: 3,
                              base: base, note: "个人另缴大病互助 3 元"),
                InsuranceItem(name: "失业保险", personalRate: 0.5, companyRate: 0.5, base: base),
                InsuranceItem(name: "工伤保险", personalRate: 0, companyRate: 0.4, base: base,
                              note: "单位按行业浮动 0.2%–1.9%"),
                InsuranceItem(name: "生育保险", personalRate: 0, companyRate: 0.8, base: base,
                              note: "部分地区已并入医疗保险"),
                InsuranceItem(name: "住房公积金", personalRate: params.housingRate,
                              companyRate: params.housingRate, base: base,
                              note: "比例 5%–12%，个人与单位同比例")
            ]
        }

        let personalTotal = items.reduce(0) { $0 + $1.personal }
        let companyTotal = items.reduce(0) { $0 + $1.company }
        let threshold = params.custom?.taxThreshold ?? 5000
        let taxable = max(0, gross - personalTotal - threshold - params.specialDeduction)
        let tax = taxFor(taxable)
        let net = gross - personalTotal - tax

        return InsuranceResult(items: items,
                               gross: gross,
                               personalTotal: personalTotal,
                               companyTotal: companyTotal,
                               taxable: taxable,
                               tax: tax,
                               net: net,
                               companyCost: gross + companyTotal)
    }

    /// 月度综合所得个税（按速算扣除数）
    static func taxFor(_ taxable: Double) -> Double {
        let brackets: [(Double, Double, Double)] = [
            (3000, 0.03, 0),
            (12000, 0.10, 210),
            (25000, 0.20, 1410),
            (35000, 0.25, 2660),
            (55000, 0.30, 4410),
            (80000, 0.35, 7160),
            (Double.greatestFiniteMagnitude, 0.45, 15160)
        ]
        for b in brackets where taxable <= b.0 {
            return max(0, taxable * b.1 - b.2)
        }
        return 0
    }
}

// MARK: - View

struct InsuranceView: View {
    @EnvironmentObject var store: AppStore

    @State private var grossText = "20000"
    @State private var params = InsuranceParams()
    @State private var saveTask: DispatchWorkItem?
    @State private var showRates = true

    private var gross: Double { Double(grossText) ?? 0 }
    private var result: InsuranceResult { InsuranceEngine.calculate(params: params, gross: gross) }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    paramsCard.frame(width: 330)
                    resultCards
                }
                customCard
                detailTable
                footnote
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .onAppear {
            params = store.settings.insurance
            if params.custom == nil { params.custom = defaultCustom() }
        }
        .onChange(of: params) { newValue in
            store.settings.insurance = newValue
            // 输入过程中防抖，避免每次按键都落库
            saveTask?.cancel()
            let task = DispatchWorkItem { store.saveSettings() }
            saveTask = task
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: task)
        }
    }

    /// 基于当前城市与比例初始化自定义配置
    private func defaultCustom() -> InsuranceCustom {
        var cfg = InsuranceCustom()
        let (low, high) = InsuranceEngine.range(for: params.city)
        cfg.baseLow = low
        cfg.baseHigh = high
        var rates = InsRate.defaults
        if let idx = rates.firstIndex(where: { $0.name == "住房公积金" }) {
            rates[idx].personal = params.housingRate
            rates[idx].company = params.housingRate
        }
        cfg.rates = rates
        return cfg
    }

    // MARK: 自定义配置面板

    private var customBinding: Binding<InsuranceCustom> {
        Binding(
            get: { params.custom ?? InsuranceCustom() },
            set: { params.custom = $0 }
        )
    }

    private var customCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.blue)
                Text("自定义缴费配置")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                TagChip(text: params.customRates ? "已启用" : "使用标准比例",
                        tint: params.customRates ? Theme.ok : Theme.inkFaint)
                Spacer()

                if params.customRates {
                    Button {
                        withAnimation(.easeOut(duration: 0.18)) {
                            params.custom = defaultCustom()
                        }
                    } label: {
                        Label("重置为标准比例", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 9.5, weight: .medium))
                    }
                    .buttonStyle(GhostButtonStyle(height: 24))
                }

                Toggle(isOn: $params.customRates) {
                    Text("启用自定义")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.ink2)
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
            }

            // 基数区间 + 个税起征点
            HStack(spacing: 16) {
                HStack(spacing: 6) {
                    Text("缴费基数区间")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Theme.inkFaint)
                    NumField(value: customBinding.baseLow, width: 74, height: 24, suffix: "元")
                    Text("–").font(.system(size: 9)).foregroundStyle(Theme.inkFaint)
                    NumField(value: customBinding.baseHigh, width: 80, height: 24, suffix: "元")
                }
                HStack(spacing: 6) {
                    Text("个税起征点")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Theme.inkFaint)
                    NumField(value: customBinding.taxThreshold, width: 66, height: 24, suffix: "元")
                }
                if !params.customRates {
                    Text("（开启「启用自定义」后生效）")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.amber.opacity(0.85))
                }
                Spacer()
            }

            Divider().overlay(Theme.lineSoft)

            rateEditor
            extraEditor
        }
        .padding(15)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(params.customRates ? Theme.blue.opacity(0.28) : Theme.line,
                              lineWidth: 1)
        )
    }

    private var rateEditor: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text("各项比例")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text("个人 / 单位，单位为 %")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.inkFaint)
                Spacer()
                Text("合计 个人 \(String(format: "%.2f", personalRateSum))% · 单位 \(String(format: "%.2f", companyRateSum))%")
                    .font(.num(9.5, .semibold))
                    .foregroundStyle(Theme.blue)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 2),
                      spacing: 6) {
                ForEach(rateIndices, id: \.self) { i in
                    rateRow(i)
                }
            }
        }
    }

    private var rateIndices: [Int] {
        Array((params.custom?.rates ?? InsuranceCustom().rates).indices)
    }

    private var personalRateSum: Double {
        (params.custom?.rates ?? []).reduce(0) { $0 + $1.personal }
    }

    private var companyRateSum: Double {
        (params.custom?.rates ?? []).reduce(0) { $0 + $1.company }
    }

    private func rateRow(_ i: Int) -> some View {
        HStack(spacing: 5) {
            Text(params.custom?.rates[i].name ?? "")
                .font(.system(size: 10))
                .foregroundStyle(params.customRates ? Theme.ink2 : Theme.inkFaint)
                .frame(width: 66, alignment: .leading)
                .lineLimit(1)

            NumField(value: Binding(
                get: { params.custom?.rates[i].personal ?? 0 },
                set: { if params.custom != nil { params.custom!.rates[i].personal = $0 } }
            ), width: 50, height: 24, suffix: "")

            Text("/").font(.system(size: 8)).foregroundStyle(Theme.line)

            NumField(value: Binding(
                get: { params.custom?.rates[i].company ?? 0 },
                set: { if params.custom != nil { params.custom!.rates[i].company = $0 } }
            ), width: 50, height: 24, suffix: "")

            NumField(value: Binding(
                get: { params.custom?.rates[i].fixedPersonal ?? 0 },
                set: { if params.custom != nil { params.custom!.rates[i].fixedPersonal = $0 } }
            ), width: 44, height: 24, suffix: "元")

            Spacer(minLength: 0)
        }
        .opacity(params.customRates ? 1 : 0.55)
    }

    private var extraEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("附加缴费项目")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text("如企业年金、补充公积金、商业补充医疗")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.inkFaint)
                Spacer()
                Button {
                    addExtra()
                } label: {
                    Label("添加项目", systemImage: "plus")
                        .font(.system(size: 9.5, weight: .medium))
                }
                .buttonStyle(GhostButtonStyle(height: 24))
            }

            let extras = params.custom?.extra ?? []
            if extras.isEmpty {
                Text("暂无附加项目")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.inkFaint)
                    .padding(.vertical, 3)
            } else {
                VStack(spacing: 5) {
                    ForEach(extras.indices, id: \.self) { i in
                        extraRow(i)
                    }
                }
            }
        }
    }

    private func extraRow(_ i: Int) -> some View {
        HStack(spacing: 6) {
            TextField("项目名称", text: Binding(
                get: { params.custom?.extra[safe: i]?.name ?? "" },
                set: { if params.custom != nil { params.custom!.extra[i].name = $0 } }
            ))
            .textFieldStyle(.plain)
            .font(.system(size: 10.5))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 7)
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(hex: 0xF8FBFF)))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))

            Text("个人").font(.system(size: 9)).foregroundStyle(Theme.inkFaint)
            NumField(value: Binding(
                get: { params.custom?.extra[safe: i]?.personal ?? 0 },
                set: { if params.custom != nil { params.custom!.extra[i].personal = $0 } }
            ), width: 52, height: 24, suffix: "%")

            Text("单位").font(.system(size: 9)).foregroundStyle(Theme.inkFaint)
            NumField(value: Binding(
                get: { params.custom?.extra[safe: i]?.company ?? 0 },
                set: { if params.custom != nil { params.custom!.extra[i].company = $0 } }
            ), width: 52, height: 24, suffix: "%")

            Text("定额").font(.system(size: 9)).foregroundStyle(Theme.inkFaint)
            NumField(value: Binding(
                get: { params.custom?.extra[safe: i]?.fixed ?? 0 },
                set: { if params.custom != nil { params.custom!.extra[i].fixed = $0 } }
            ), width: 48, height: 24, suffix: "元")

            Button {
                withAnimation(.easeOut(duration: 0.15)) {
                    params.custom?.extra.remove(at: i)
                }
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.warn.opacity(0.8))
            }
            .buttonStyle(.plain)
        }
    }

    private func addExtra() {
        if params.custom == nil { params.custom = defaultCustom() }
        withAnimation(.easeOut(duration: 0.15)) {
            params.custom?.extra.append(InsExtra(name: "补充公积金", personal: 5, company: 5))
        }
    }

    // MARK: params

    private var paramsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 7) {
                Image(systemName: "building.columns.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.blue)
                Text("缴费参数")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("税前月薪").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.inkFaint)
                HStack(spacing: 6) {
                    Text("¥").font(.num(13, .medium)).foregroundStyle(Theme.inkFaint)
                    TextField("20000", text: $grossText)
                        .fieldBox(height: 34)
                        .onChange(of: grossText) { v in
                            let f = v.filter { "0123456789.".contains($0) }
                            if f != v { grossText = f }
                        }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("城市").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.inkFaint)
                Picker("", selection: $params.city) {
                    ForEach(InsuranceEngine.presets.map { $0.0 }, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .onChange(of: params.city) { city in
                    let (low, high) = InsuranceEngine.range(for: city)
                    params.base = min(max(params.base, low), high)
                    if params.base == 0 { params.base = low }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("缴费基数").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.inkFaint)
                    Spacer()
                    Text("区间 \(Int(InsuranceEngine.range(for: params.city).0))–\(Int(InsuranceEngine.range(for: params.city).1))")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.inkFaint)
                }
                TextField("缴费基数", text: Binding(
                    get: { String(format: "%.0f", params.base) },
                    set: { params.base = Double($0.filter { "0123456789.".contains($0) }) ?? 0 }
                ))
                .fieldBox(height: 34)
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("公积金比例").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.inkFaint)
                    Spacer()
                    Text("\(Int(params.housingRate))%")
                        .font(.num(11, .semibold))
                        .foregroundStyle(Theme.blue)
                }
                Slider(value: $params.housingRate, in: 5...12, step: 1).tint(Theme.blue)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("专项附加扣除（月）").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.inkFaint)
                TextField("子女教育 / 房贷 / 赡养老人…", text: Binding(
                    get: { String(format: "%.0f", params.specialDeduction) },
                    set: { params.specialDeduction = Double($0.filter { "0123456789.".contains($0) }) ?? 0 }
                ))
                .fieldBox(height: 34)
            }

            Divider().overlay(Theme.lineSoft)

            HStack(spacing: 10) {
                miniResult("个人合计", result.personalTotal, Theme.blue)
                miniResult("单位合计", result.companyTotal, Theme.blueDeep)
            }
        }
        .card(padding: 16)
    }

    private func miniResult(_ t: String, _ v: Double, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(t).font(.system(size: 9)).foregroundStyle(Theme.inkFaint)
            Text(Fmt.amount(v)).font(.num(13, .bold)).foregroundStyle(c)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(c.opacity(0.06)))
    }

    // MARK: results

    private var resultCards: some View {
        let r = result
        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                bigStat("税后到手", r.net, Theme.blue, "hand.thumbsup.fill",
                        "扣除社保公积金与个税")
                bigStat("月度个税", r.tax, Theme.amber, "percent",
                        "应纳税所得额 \(Fmt.amount(r.taxable))")
                bigStat("企业总成本", r.companyCost, Theme.blueDeep, "building.2.fill",
                        "工资 + 单位缴纳部分")
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 9) {
                    Text("缴费构成")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    HStack(spacing: 14) {
                        DonutChart(slices: r.items.map { ($0.name, $0.personal) },
                                   lineWidth: 13,
                                   centerTitle: "个人合计",
                                   centerValue: Fmt.compact(r.personalTotal))
                            .frame(width: 104, height: 104)
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(0..<r.items.count, id: \.self) { i in
                        let item = r.items[i]
                                HStack(spacing: 5) {
                                    Circle().fill(Theme.donut[i % Theme.donut.count]).frame(width: 5, height: 5)
                                    Text(item.name).font(.system(size: 9.5)).foregroundStyle(Theme.inkSoft)
                                    Spacer(minLength: 4)
                                    Text("\(Int(item.personalRate))%")
                                        .font(.num(9.5, .semibold))
                                        .foregroundStyle(Theme.inkFaint)
                                }
                            }
                        }
                    }
                }
                .card(padding: 14)
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 9) {
                    Text("到手与总成本")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    ratioLine("到手工资", r.net, r.companyCost, Theme.blue)
                    ratioLine("个人社保公积金", r.personalTotal, r.companyCost, Theme.sky)
                    ratioLine("个人所得税", r.tax, r.companyCost, Theme.amber)
                    ratioLine("单位缴纳", r.companyTotal, r.companyCost, Theme.blueDeep)
                    Text("实际负担率 \(Int(r.effectiveRate * 100))% · 单位为你额外支付 \(Fmt.amount(r.companyTotal))")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.inkFaint)
                }
                .card(padding: 14)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func ratioLine(_ t: String, _ v: Double, _ total: Double, _ c: Color) -> some View {
        HStack(spacing: 7) {
            Text(t).font(.system(size: 9.5)).foregroundStyle(Theme.inkSoft).frame(width: 96, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.lineSoft)
                    Capsule().fill(c)
                        .frame(width: max(2, CGFloat(v / max(total, 1)) * geo.size.width))
                }
            }
            .frame(height: 6)
            Text(Fmt.compact(v))
                .font(.num(9.5, .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 54, alignment: .trailing)
        }
    }

    private func bigStat(_ title: String, _ value: Double, _ tint: Color, _ icon: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                IconBadge(symbol: icon, tint: tint, size: 24)
                Text(title).font(.system(size: 10.5)).foregroundStyle(Theme.inkSoft)
                Spacer()
            }
            Text(value.yuan)
                .font(.num(20, .bold))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(detail).font(.system(size: 9)).foregroundStyle(Theme.inkFaint).lineLimit(1)
        }
        .card(radius: 14, padding: 13)
        .frame(maxWidth: .infinity)
    }

    // MARK: table

    private var detailTable: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("缴纳明细")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("基数 \(Fmt.amount(result.items.first?.base ?? 0))")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.inkFaint)
            }

            VStack(spacing: 0) {
                headerRow
                ForEach(0..<result.items.count, id: \.self) { i in
                        let item = result.items[i]
                    HStack(spacing: 8) {
                        Text(item.name)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 96, alignment: .leading)
                        if !item.note.isEmpty {
                            Text(item.note)
                                .font(.system(size: 8.5))
                                .foregroundStyle(Theme.inkFaint)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(String(format: "%.1f%%", item.personalRate))
                            .font(.num(10))
                            .foregroundStyle(Theme.inkSoft)
                            .frame(width: 50, alignment: .trailing)
                        Text(Fmt.amount(item.personal))
                            .font(.num(10.5, .semibold))
                            .foregroundStyle(Theme.blue)
                            .frame(width: 76, alignment: .trailing)
                        Text(String(format: "%.1f%%", item.companyRate))
                            .font(.num(10))
                            .foregroundStyle(Theme.inkSoft)
                            .frame(width: 50, alignment: .trailing)
                        Text(Fmt.amount(item.company))
                            .font(.num(10.5, .semibold))
                            .foregroundStyle(Theme.blueDeep)
                            .frame(width: 76, alignment: .trailing)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    if i < result.items.count - 1 {
                        Rectangle().fill(Theme.lineSoft).frame(height: 1)
                    }
                }
                Rectangle().fill(Theme.line).frame(height: 1)
                HStack(spacing: 8) {
                    Text("合计").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.ink)
                    Spacer()
                    Text(Fmt.amount(result.personalTotal))
                        .font(.num(11.5, .bold)).foregroundStyle(Theme.blue)
                        .frame(width: 76, alignment: .trailing)
                    Text(" ")
                        .frame(width: 50)
                    Text(Fmt.amount(result.companyTotal))
                        .font(.num(11.5, .bold)).foregroundStyle(Theme.blueDeep)
                        .frame(width: 76, alignment: .trailing)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Color(hex: 0xF8FBFF))
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
        }
        .card(padding: 16)
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            Text("项目").frame(width: 96, alignment: .leading)
            Spacer()
            Text("个人比例").frame(width: 50, alignment: .trailing)
            Text("个人缴纳").frame(width: 76, alignment: .trailing)
            Text("单位比例").frame(width: 50, alignment: .trailing)
            Text("单位缴纳").frame(width: 76, alignment: .trailing)
        }
        .font(.system(size: 9.5, weight: .semibold))
        .foregroundStyle(Theme.inkFaint)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(hex: 0xF8FBFF))
    }

    private var footnote: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 9))
                .foregroundStyle(Theme.inkFaint)
            Text("比例与基数为通用参考值（各地政策存在差异），个税按月度综合所得税率表估算，结果仅供参考，请以当地社保与税务部门口径为准。")
                .font(.system(size: 9))
                .foregroundStyle(Theme.inkFaint)
                .lineLimit(2)
        }
        .padding(.horizontal, 4)
    }
}
