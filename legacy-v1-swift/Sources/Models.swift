import Foundation
import SwiftUI

// MARK: - Entry

enum EntryKind: String, Codable, CaseIterable, Hashable, Identifiable {
    case expense
    case income

    var id: String { rawValue }
    var label: String { self == .income ? "收入" : "支出" }
    var sign: String { self == .income ? "+" : "-" }
    var symbol: String { self == .income ? "arrow.down.left" : "arrow.up.right" }
    var tint: Color { self == .income ? Theme.blue : Color(hex: 0x475569) }
}

enum Categories {
    static let expense: [String] = [
        "餐饮", "交通", "购物", "居住", "水电燃气", "通讯",
        "娱乐", "医疗", "教育", "人情往来", "旅行", "保险",
        "宠物", "数码", "其他支出"
    ]
    static let income: [String] = [
        "工资薪金", "奖金绩效", "副业收入", "投资收益", "报销",
        "红包礼金", "退款", "利息", "其他收入"
    ]
    static let wallets: [String] = ["现金", "微信", "支付宝", "银行卡", "信用卡"]

    static func list(_ kind: EntryKind) -> [String] {
        kind == .income ? income : expense
    }

    static func symbol(for category: String) -> String {
        switch category {
        case "餐饮": return "fork.knife"
        case "交通": return "car.fill"
        case "购物": return "bag.fill"
        case "居住": return "house.fill"
        case "水电燃气": return "bolt.fill"
        case "通讯": return "antenna.radiowaves.left.and.right"
        case "娱乐": return "gamecontroller.fill"
        case "医疗": return "cross.case.fill"
        case "教育": return "book.fill"
        case "人情往来": return "gift.fill"
        case "旅行": return "airplane"
        case "保险": return "shield.lefthalf.filled"
        case "宠物": return "pawprint.fill"
        case "数码": return "desktopcomputer"
        case "工资薪金": return "briefcase.fill"
        case "奖金绩效": return "rosette"
        case "副业收入": return "laptopcomputer"
        case "投资收益": return "chart.line.uptrend.xyaxis"
        case "报销": return "doc.text.fill"
        case "红包礼金": return "gift"
        case "退款": return "arrow.uturn.backward"
        case "利息": return "percent"
        default: return "ellipsis.circle.fill"
        }
    }
}

struct LedgerEntry: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var kind: EntryKind
    var amount: Double
    var category: String
    var wallet: String
    var note: String
    var date: Date
    var createdAt: Date = Date()
}

// MARK: - 自定义分类

extension Categories {
    /// 需要用户补充具体名称的占位分类
    static let customSentinels: [String] = ["其他支出", "其他收入", "其他"]

    static func isCustomSentinel(_ s: String) -> Bool {
        customSentinels.contains(s)
    }

    /// "其他支出" → "其他支出"，自定义后为 "其他支出 · 宠物医疗"
    static func display(_ raw: String) -> String { raw }

    /// 从 "其他支出 · 宠物医疗" 解析出详情部分
    static func customDetail(from raw: String) -> String? {
        guard let idx = raw.range(of: " · ") else { return nil }
        let base = String(raw[raw.startIndex..<idx.lowerBound])
        guard isCustomSentinel(base) else { return nil }
        let detail = String(raw[idx.upperBound...])
        return detail.isEmpty ? nil : detail
    }

    /// 把占位分类与自定义名合成为最终分类串
    static func compose(_ sentinel: String, detail: String) -> String {
        let d = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        return d.isEmpty ? sentinel : "\(sentinel) · \(d)"
    }
}

// MARK: - Budget

enum BudgetScope: String, Codable, Hashable {
    case total
    case category
}

struct Budget: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var scope: BudgetScope
    var category: String
    var amount: Double
    /// 预警阈值（占预算比例，0.5 ~ 1.0）
    var threshold: Double = 0.8
    var createdAt: Date = Date()

    var title: String { scope == .total ? "月度总预算" : category }
}

struct BudgetStatus: Identifiable {
    var id: UUID
    var budget: Budget
    var spent: Double
    var progress: Double
    var remaining: Double
    var over: Bool
    var warned: Bool
}

// MARK: - Debt

enum DebtDirection: String, Codable, Hashable {
    case liability   // 我欠别人 / 贷款
    case receivable  // 别人欠我

    var label: String { self == .liability ? "待偿还" : "待收回" }
    var tint: Color { self == .liability ? Theme.warn : Theme.ok }
}

/// 还款方式
enum RepaymentMethod: String, Codable, CaseIterable, Hashable, Identifiable {
    case equalInstallment   // 等额本息
    case equalPrincipal     // 等额本金
    case interestFirst      // 先息后本

    var id: String { rawValue }

    var label: String {
        switch self {
        case .equalInstallment: return "等额本息"
        case .equalPrincipal:   return "等额本金"
        case .interestFirst:    return "先息后本"
        }
    }

    var hint: String {
        switch self {
        case .equalInstallment: return "每期还款额相同，前期利息占比高"
        case .equalPrincipal:   return "每期本金相同，月供逐月递减"
        case .interestFirst:    return "每月只还利息，到期一次还本"
        }
    }
}

/// 分期计划（可选嵌套，保证历史数据仍可解码）
struct DebtPlan: Codable, Hashable {
    var terms: Int              // 总期数
    var method: RepaymentMethod
    var totalRepayment: Double  // 总还款额（本金 + 利息）

    static let `default` = DebtPlan(terms: 12, method: .equalInstallment, totalRepayment: 0)
}

struct DebtPayment: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var date: Date
    var amount: Double
    var note: String
    /// 对应的分期期号（nil 表示自由还款）
    var period: Int? = nil
}

struct Debt: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var title: String
    var counterparty: String
    var direction: DebtDirection
    var kind: String        // 房贷 / 车贷 / 信用卡 / 亲友借款 ...
    var principal: Double
    var startDate: Date
    var dueDate: Date?
    var annualRate: Double
    var note: String
    var payments: [DebtPayment] = []
    var createdAt: Date = Date()
    /// 分期计划（历史数据为 nil）
    var plan: DebtPlan? = nil

    // MARK: 分期相关派生值

    var effectivePlan: DebtPlan {
        plan ?? DebtPlan(terms: 12, method: .equalInstallment, totalRepayment: 0)
    }

    var terms: Int { max(1, effectivePlan.terms) }
    var method: RepaymentMethod { effectivePlan.method }

    /// 总还款额：优先取计划中记录的值，否则按利率现算
    var totalRepayment: Double {
        let recorded = effectivePlan.totalRepayment
        if recorded > principal + 0.005 { return recorded }
        return DebtCalculator.totalPayment(principal: principal,
                                           annualRate: annualRate,
                                           terms: terms,
                                           method: method)
    }

    var totalInterest: Double { max(0, totalRepayment - principal) }

    /// 每期应还（等额本息/先息后本取固定额；等额本金取首期最高额）
    var installmentAmount: Double {
        DebtCalculator.quote(principal: principal, annualRate: annualRate,
                             terms: terms, method: method).firstPayment
    }

    var schedule: [Installment] {
        DebtCalculator.schedule(principal: principal, annualRate: annualRate,
                                terms: terms, method: method, startDate: startDate)
    }

    var paid: Double { payments.reduce(0) { $0 + $1.amount } }

    /// 是否按期计划还款（配置了分期计划）
    var isInstallment: Bool { plan != nil }

    /// 已还本金：分期按计划表逐期本金累计；自由还款按还款额视为冲抵本金
    var paidPrincipal: Double {
        guard isInstallment else { return paid }
        let paidSet = paidPeriodSet
        if paidSet.isEmpty { return 0 }
        return schedule.filter { paidSet.contains($0.period) }
            .reduce(0) { $0 + $1.principalPart }
    }

    /// 剩余本金余额
    var outstanding: Double { max(0, principal - paidPrincipal) }

    /// 还款进度（已还本金占比）
    var progress: Double { principal <= 0 ? 0 : min(1, paidPrincipal / principal) }

    /// 是否已结清：分期看剩余期数，自由还款看本金
    var isSettled: Bool {
        if isInstallment { return remainingPeriods == 0 || outstanding <= 0.005 }
        return outstanding <= 0.005
    }

    /// 已还款期数（按 period 标记）
    var paidPeriods: Int { paidPeriodSet.count }

    /// 剩余待还期数
    var remainingPeriods: Int { max(0, terms - paidPeriods) }

    /// 剩余待还金额（含未付利息）
    var remainingAmount: Double { max(0, totalRepayment - paid) }

    /// 各期是否已还
    var paidPeriodSet: Set<Int> { Set(payments.compactMap { $0.period }) }

    /// 下期待还期号
    var nextPeriod: Int? {
        let paidSet = paidPeriodSet
        return schedule.first { !paidSet.contains($0.period) }?.period
    }

    /// 下一期到期日
    var nextDueDate: Date? {
        guard let next = nextPeriod else { return nil }
        return schedule.first { $0.period == next }?.dueDate
    }
}

// MARK: - Settings

/// 单项保险比例（可自定义）
struct InsRate: Codable, Equatable, Hashable, Identifiable {
    var name: String
    var personal: Double        // 个人比例 %
    var company: Double         // 单位比例 %
    var fixedPersonal: Double = 0  // 个人定额（如大病互助 3 元）

    var id: String { name }

    static let defaults: [InsRate] = [
        InsRate(name: "养老保险", personal: 8, company: 16),
        InsRate(name: "医疗保险", personal: 2, company: 9.5, fixedPersonal: 3),
        InsRate(name: "失业保险", personal: 0.5, company: 0.5),
        InsRate(name: "工伤保险", personal: 0, company: 0.4),
        InsRate(name: "生育保险", personal: 0, company: 0.8),
        InsRate(name: "住房公积金", personal: 12, company: 12)
    ]
}

/// 附加缴费项目（企业年金、补充公积金等）
struct InsExtra: Codable, Equatable, Hashable, Identifiable {
    var id: UUID = UUID()
    var name: String = ""
    var personal: Double = 0
    var company: Double = 0
    var fixed: Double = 0
}

/// 自定义缴费配置
struct InsuranceCustom: Codable, Equatable {
    var rates: [InsRate] = InsRate.defaults
    var extra: [InsExtra] = []
    var baseLow: Double = 6000
    var baseHigh: Double = 40000
    var taxThreshold: Double = 5000
}

struct InsuranceParams: Codable, Equatable {
    var city: String = "北京"
    var base: Double = 12000
    var housingRate: Double = 12
    var specialDeduction: Double = 0
    var customRates: Bool = false
    /// 自定义配置（历史数据为 nil）
    var custom: InsuranceCustom? = nil
}

struct UserSettings: Codable, Equatable {
    var nickname: String = ""
    var currency: String = "¥"
    var notifyEnabled: Bool = true
    var insurance = InsuranceParams()
    var createdAt: Date = Date()
}

// MARK: - Alerts

struct AppAlert: Identifiable, Hashable {
    enum Level: String {
        case info, warning, critical
        var tint: Color {
            switch self {
            case .info: return Theme.blue
            case .warning: return Theme.amber
            case .critical: return Theme.warn
            }
        }
        var symbol: String {
            switch self {
            case .info: return "bell.badge.fill"
            case .warning: return "exclamationmark.triangle.fill"
            case .critical: return "exclamationmark.octagon.fill"
            }
        }
        var label: String {
            switch self {
            case .info: return "提示"
            case .warning: return "预警"
            case .critical: return "超支"
            }
        }
    }

    var id = UUID()
    var title: String
    var message: String
    var level: Level
    var date = Date()
}

// MARK: - Account

struct AccountMeta: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var saltBase64: String
    var verifierBase64: String
    var createdAt: Date = Date()
    var colorSeed: Int = 0
}

// MARK: - Aggregation helpers

extension Array where Element == LedgerEntry {
    func inMonth(_ date: Date) -> [LedgerEntry] {
        guard let interval = Calendar.current.dateInterval(of: .month, for: date) else { return [] }
        return filter { interval.contains($0.date) }
    }

    func inRange(_ start: Date, _ end: Date) -> [LedgerEntry] {
        filter { $0.date >= start && $0.date < end }
    }

    func sum(_ kind: EntryKind) -> Double {
        reduce(0) { $0 + ($1.kind == kind ? $1.amount : 0) }
    }

    var total: Double { reduce(0) { $0 + ($1.kind == .income ? $1.amount : -$1.amount) } }

    func groupedByCategory(_ kind: EntryKind) -> [(String, Double)] {
        var map: [String: Double] = [:]
        for e in self where e.kind == kind { map[e.category, default: 0] += e.amount }
        return map.sorted { $0.value > $1.value }.map { ($0.key, $0.value) }
    }

    func groupedByDay() -> [(Date, [LedgerEntry])] {
        let cal = Calendar.current
        var map: [Date: [LedgerEntry]] = [:]
        for e in self {
            let day = cal.startOfDay(for: e.date)
            map[day, default: []].append(e)
        }
        return map.sorted { $0.key > $1.key }
            .map { ($0.key, $0.value.sorted { $0.createdAt > $1.createdAt }) }
    }
}

extension Double {
    var yuan: String { "¥" + Fmt.amount(self) }
    var yuanSigned: String { self < 0 ? "-¥" + Fmt.amount(abs(self)) : "¥" + Fmt.amount(self) }
}

extension Date {
    var monthKey: String { Fmt.monthKey.string(from: self) }
    var startOfDay: Date { Calendar.current.startOfDay(for: self) }
    var startOfMonth: Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: self)) ?? self
    }
    func addingMonths(_ n: Int) -> Date {
        Calendar.current.date(byAdding: .month, value: n, to: self) ?? self
    }
    func addingDays(_ n: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: n, to: self) ?? self
    }
    var daysInMonth: Int {
        Calendar.current.range(of: .day, in: .month, for: self)?.count ?? 30
    }
}

// MARK: - 安全下标

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
