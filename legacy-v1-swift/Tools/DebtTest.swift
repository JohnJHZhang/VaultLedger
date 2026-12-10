import Foundation

// 债务计算引擎数值验证

var pass = 0
var fail = 0

func check(_ name: String, _ ok: Bool, _ detail: String = "") {
    if ok { pass += 1; print("✓ " + name) }
    else { fail += 1; print("✗ " + name + (detail.isEmpty ? "" : "  → " + detail)) }
}

func approx(_ a: Double, _ b: Double, _ tol: Double = 0.01) -> Bool {
    abs(a - b) <= tol
}

// ── 1. 等额本息公式对照 ──
do {
    let p = 100_000.0, rate = 4.9, n = 60
    let q = DebtCalculator.quote(principal: p, annualRate: rate, terms: n, method: .equalInstallment)
    // 手算：(1+r)^60
    let r = rate / 100 / 12
    let f = pow(1 + r, Double(n))
    let expect = p * r * f / (f - 1)
    check("等额本息每期 = 公式值", approx(q.firstPayment, expect),
          "got \(q.firstPayment) want \(expect)")
    check("等额本息月供固定", q.isFlat)
    check("等额本息总还款 = 每期 × 期数", approx(q.totalPayment, q.firstPayment * Double(n), 0.5))
    print("   → 100000 元 / 4.9% / 60 期：每期 \(String(format: "%.2f", q.firstPayment))，总利息 \(String(format: "%.2f", q.totalInterest))")
}

// ── 2. 零利率 ──
do {
    let q = DebtCalculator.quote(principal: 12_000, annualRate: 0, terms: 12, method: .equalInstallment)
    check("零利率 12000/12期 = 1000", approx(q.firstPayment, 1000))
    check("零利率总利息 = 0", approx(q.totalInterest, 0))
}

// ── 3. 先息后本 ──
do {
    let q = DebtCalculator.quote(principal: 100_000, annualRate: 12, terms: 12, method: .interestFirst)
    check("先息后本每月利息 = 1000", approx(q.firstPayment, 1000))
    check("先息后本末期 = 101000", approx(q.lastPayment, 101_000))
    check("先息后本总还款 = 112000", approx(q.totalPayment, 112_000))
}

// ── 4. 等额本金 ──
do {
    let q = DebtCalculator.quote(principal: 120_000, annualRate: 6, terms: 12, method: .equalPrincipal)
    // 首期 = 10000 + 120000*0.005 = 10600
    check("等额本金首期 = 10600", approx(q.firstPayment, 10_600))
    // 末期 = 10000 + 10000*0.005 = 10050
    check("等额本金末期 = 10050", approx(q.lastPayment, 10_050))
    // 总利息 = P*r*(n+1)/2 = 120000*0.005*6.5 = 3900
    check("等额本金总利息 = 3900", approx(q.totalInterest, 3_900))
    check("等额本金月供递减", !q.isFlat)
}

// ── 5. 反向解利率：三种方式都要能还原 ──
for method in RepaymentMethod.allCases {
    let p = 80_000.0
    let rate = 6.8
    let n = 36
    let total = DebtCalculator.totalPayment(principal: p, annualRate: rate, terms: n, method: method)
    let back = DebtCalculator.impliedAnnualRate(principal: p, totalRepayment: total, terms: n, method: method)
    check("反算利率还原 [\(method.label)]",
          back.map { approx($0, rate, 0.02) } ?? false,
          "got \(back.map { String(format: "%.4f", $0) } ?? "nil") want \(rate)")
}

// ── 6. 无息/异常输入 ──
do {
    check("总还款 ≤ 本金时返回 nil",
          DebtCalculator.impliedAnnualRate(principal: 10000, totalRepayment: 9000,
                                           terms: 12, method: .equalInstallment) == nil)
    check("零本金返回 nil",
          DebtCalculator.impliedAnnualRate(principal: 0, totalRepayment: 1000,
                                           terms: 12, method: .equalInstallment) == nil)
}

// ── 7. 计划表自洽：本金合计 = 本金，余额单调递减 ──
for method in RepaymentMethod.allCases {
    let p = 50_000.0
    let list = DebtCalculator.schedule(principal: p, annualRate: 5.5, terms: 24,
                                       method: method, startDate: Date())
    check("计划表期数 [\(method.label)]", list.count == 24)
    let principalSum = list.reduce(0) { $0 + $1.principalPart }
    check("计划表本金合计 = 本金 [\(method.label)]", approx(principalSum, p, 0.5),
          "got \(principalSum)")
    check("计划表末期余额 = 0 [\(method.label)]", approx(list.last!.remaining, 0, 0.5))
    let monotonic = zip(list, list.dropFirst()).allSatisfy { $0.remaining >= $1.remaining - 0.005 }
    check("计划表余额单调递减 [\(method.label)]", monotonic)
    let paySum = list.reduce(0) { $0 + $1.payment }
    let total = DebtCalculator.totalPayment(principal: p, annualRate: 5.5, terms: 24, method: method)
    check("计划表应还合计 ≈ 总还款 [\(method.label)]", approx(paySum, total, total * 0.002),
          "pay \(String(format: "%.2f", paySum)) vs \(String(format: "%.2f", total))")
}

// ── 8. 各期数档位试算 ──
do {
    let quotes = DebtCalculator.quotes(principal: 100_000, annualRate: 6, method: .equalInstallment)
    check("快捷档位共 8 个", quotes.count == 8)
    check("期数越多每期越低", zip(quotes, quotes.dropFirst()).allSatisfy { $0.firstPayment > $1.firstPayment })
    check("期数越多总利息越高", zip(quotes, quotes.dropFirst()).allSatisfy { $0.totalInterest < $1.totalInterest })
    for q in quotes {
        print("   \(q.terms) 期：每期 \(String(format: "%10.2f", q.firstPayment))  总利息 \(String(format: "%10.2f", q.totalInterest))")
    }
}

// ── 9. 自定义分类合成/解析 ──
do {
    let composed = Categories.compose("其他支出", detail: "宠物医疗")
    check("自定义分类合成", composed == "其他支出 · 宠物医疗", composed)
    check("自定义分类解析", Categories.customDetail(from: composed) == "宠物医疗")
    check("占位为空时保留占位", Categories.compose("其他支出", detail: "  ") == "其他支出")
    check("普通分类不误判", Categories.customDetail(from: "餐饮") == nil)
    check("识别占位分类", Categories.isCustomSentinel("其他支出") && !Categories.isCustomSentinel("餐饮"))
}

print("\n通过 \(pass) / 失败 \(fail)")
exit(fail == 0 ? 0 : 1)
