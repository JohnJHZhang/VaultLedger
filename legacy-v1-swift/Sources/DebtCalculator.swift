import Foundation

// ─────────────────────────────────────────────────────────────
// 债务计算引擎
//
// 支持三种还款方式：
//   · 等额本息 equalInstallment —— 每期还款额固定
//   · 等额本金 equalPrincipal   —— 每期本金固定，月供递减
//   · 先息后本 interestFirst    —— 每月付息，到期还本
//
// 核心能力：
//   1. 由「本金 + 年利率 + 期数」正向算出每期还款 / 总利息 / 总还款
//   2. 由「本金 + 总还款额 + 期数」反向解出隐含年利率（三种方式均可精确求解）
//   3. 生成逐期还款计划表（含本金、利息、剩余本金、到期日）
// ─────────────────────────────────────────────────────────────

/// 单期还款明细
struct Installment: Identifiable, Hashable {
    var id: Int { period }
    var period: Int            // 第几期（从 1 开始）
    var dueDate: Date
    var payment: Double        // 本期应还总额
    var principalPart: Double  // 本期还本金
    var interestPart: Double   // 本期还利息
    var remaining: Double      // 本期还完后的剩余本金
}

/// 某个期数的试算结果
struct PlanQuote: Identifiable, Hashable {
    var id: Int { terms }
    var terms: Int
    var method: RepaymentMethod
    var firstPayment: Double   // 首期应还（等额本金最高）
    var lastPayment: Double    // 末期应还
    var totalPayment: Double
    var totalInterest: Double

    /// 月供是否固定（等额本息 / 先息后本）
    var isFlat: Bool { abs(firstPayment - lastPayment) < 0.01 }

    var monthlyText: String {
        isFlat ? Fmt.amount(firstPayment)
               : "\(Fmt.amount(firstPayment)) → \(Fmt.amount(lastPayment))"
    }
}

enum DebtCalculator {

    /// 界面上的快捷期数
    static let presetTerms = [3, 6, 9, 12, 24, 36, 48, 60]

    static let maxTerms = 600

    // MARK: - 基础

    /// 月利率（由年利率百分数换算）
    static func monthlyRate(annualRate: Double) -> Double {
        max(0, annualRate) / 100.0 / 12.0
    }

    /// 等额本息每期还款额
    static func annuityPayment(principal: Double, monthlyRate r: Double, terms n: Int) -> Double {
        guard principal > 0, n > 0 else { return 0 }
        if r <= 0 { return principal / Double(n) }
        let f = pow(1 + r, Double(n))
        return principal * r * f / (f - 1)
    }

    /// 等额本金第 k 期还款额
    static func equalPrincipalPayment(principal: Double, monthlyRate r: Double,
                                      terms n: Int, period k: Int) -> Double {
        guard principal > 0, n > 0, k >= 1, k <= n else { return 0 }
        let principalPart = principal / Double(n)
        let interest = principal * r * Double(n - k + 1) / Double(n)
        return principalPart + interest
    }

    // MARK: - 正向：按方案试算

    static func quote(principal: Double, annualRate: Double,
                      terms n: Int, method: RepaymentMethod) -> PlanQuote {
        let p = max(0, principal)
        let r = monthlyRate(annualRate: annualRate)
        let n = max(1, min(n, maxTerms))

        guard p > 0 else {
            return PlanQuote(terms: n, method: method, firstPayment: 0,
                             lastPayment: 0, totalPayment: 0, totalInterest: 0)
        }

        switch method {
        case .equalInstallment:
            let a = annuityPayment(principal: p, monthlyRate: r, terms: n)
            // 末期微调保证本金正好还完
            let total = round2(a * Double(n))
            return PlanQuote(terms: n, method: method, firstPayment: a, lastPayment: a,
                             totalPayment: total, totalInterest: max(0, total - p))

        case .equalPrincipal:
            let first = equalPrincipalPayment(principal: p, monthlyRate: r, terms: n, period: 1)
            let last = equalPrincipalPayment(principal: p, monthlyRate: r, terms: n, period: n)
            let totalInterest = p * r * Double(n + 1) / 2
            let total = p + totalInterest
            return PlanQuote(terms: n, method: method,
                             firstPayment: first, lastPayment: last,
                             totalPayment: round2(total),
                             totalInterest: round2(totalInterest))

        case .interestFirst:
            let monthlyInterest = p * r
            let last = monthlyInterest + p
            let total = p + monthlyInterest * Double(n)
            return PlanQuote(terms: n, method: method,
                             firstPayment: monthlyInterest, lastPayment: last,
                             totalPayment: round2(total),
                             totalInterest: round2(monthlyInterest * Double(n)))
        }
    }

    /// 总还款额
    static func totalPayment(principal: Double, annualRate: Double,
                             terms: Int, method: RepaymentMethod) -> Double {
        quote(principal: principal, annualRate: annualRate,
              terms: terms, method: method).totalPayment
    }

    /// 快捷期数批量试算（用于对比表）
    static func quotes(principal: Double, annualRate: Double,
                       method: RepaymentMethod, termsList: [Int] = presetTerms) -> [PlanQuote] {
        termsList.map {
            quote(principal: principal, annualRate: annualRate, terms: $0, method: method)
        }
    }

    // MARK: - 反向：由总还款额解出年利率

    /// 返回年利率百分数；无法求解（总还款 ≤ 本金）时返回 nil
    static func impliedAnnualRate(principal: Double, totalRepayment: Double,
                                  terms n: Int, method: RepaymentMethod) -> Double? {
        let p = max(0, principal)
        let t = totalRepayment
        let n = max(1, min(n, maxTerms))
        guard p > 0, t > p + 0.005 else { return nil }

        switch method {
        case .interestFirst:
            // 总利息 = P * r * n
            let r = (t - p) / (p * Double(n))
            return sanitize(r * 12 * 100)

        case .equalPrincipal:
            // 总利息 = P * r * (n+1)/2
            let r = 2 * (t - p) / (p * Double(n + 1))
            return sanitize(r * 12 * 100)

        case .equalInstallment:
            // 每期固定 A = T / n，解 P = A * (1-(1+r)^-n)/r
            let a = t / Double(n)
            guard a > p / Double(n) else { return nil }

            // F(r) = annuity(P, r, n) - A，在 r 上单调递增
            func f(_ r: Double) -> Double {
                annuityPayment(principal: p, monthlyRate: r, terms: n) - a
            }
            var lo = 0.0
            var hi = 1.0            // 月利率 100% 已极不合理，作为上界
            if f(hi) < 0 { return nil }
            for _ in 0..<200 {
                let mid = (lo + hi) / 2
                if f(mid) < 0 { lo = mid } else { hi = mid }
            }
            return sanitize((lo + hi) / 2 * 12 * 100)
        }
    }

    private static func round2(_ v: Double) -> Double {
        (v * 100).rounded() / 100
    }

    private static func sanitize(_ rate: Double) -> Double? {
        guard rate.isFinite, rate >= 0, rate < 1000 else { return nil }
        return (rate * 10000).rounded() / 10000
    }

    // MARK: - 还款计划表

    static func schedule(principal: Double, annualRate: Double, terms n: Int,
                         method: RepaymentMethod, startDate: Date) -> [Installment] {
        let p = max(0, principal)
        let r = monthlyRate(annualRate: annualRate)
        let n = max(1, min(n, maxTerms))
        guard p > 0 else { return [] }

        var out: [Installment] = []
        out.reserveCapacity(n)
        var remaining = p

        for k in 1...n {
            let due = startDate.addingMonths(k)
            var pay: Double
            var principalPart: Double
            var interestPart: Double

            switch method {
            case .equalInstallment:
                let a = annuityPayment(principal: p, monthlyRate: r, terms: n)
                interestPart = remaining * r
                principalPart = a - interestPart
                if k == n { principalPart = remaining; pay = principalPart + interestPart }
                else { pay = a }

            case .equalPrincipal:
                principalPart = p / Double(n)
                interestPart = remaining * r
                if k == n { principalPart = remaining }
                pay = principalPart + interestPart

            case .interestFirst:
                interestPart = p * r
                principalPart = (k == n) ? remaining : 0
                pay = principalPart + interestPart
            }

            remaining = max(0, remaining - principalPart)
            out.append(Installment(period: k,
                                   dueDate: due,
                                   payment: max(0, pay),
                                   principalPart: max(0, principalPart),
                                   interestPart: max(0, interestPart),
                                   remaining: remaining))
        }
        return out
    }

    // MARK: - 期数的到期日

    static func dueDate(start: Date, terms: Int) -> Date {
        start.addingMonths(max(1, terms))
    }

    // MARK: - 文案

    static func rateText(_ rate: Double) -> String {
        String(format: "%.2f%%", rate)
    }

    /// 利率合理性提示（用于界面提醒）
    static func rateRemark(_ rate: Double) -> String? {
        if rate <= 0.0001 { return "零利率 / 免息" }
        if rate < 3 { return "低于常见水平，请确认是否含贴息" }
        if rate <= 6 { return "常见优质贷款区间" }
        if rate <= 10 { return "正常消费贷区间" }
        if rate <= 24 { return "利率偏高，注意资金成本" }
        return "超过 24%，已属高成本借贷"
    }
}
