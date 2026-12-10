import SwiftUI
import AppKit
import Foundation

// 端到端流程验证：建账户 → 记账 → 预算告警 → 导出 xlsx → 重新登录读回
@MainActor
func e2e() {
    NSApplication.shared.setActivationPolicy(.accessory)

    let root = URL(fileURLWithPath: "/tmp/vl_e2e")
    try? FileManager.default.removeItem(at: root)
    try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

    let store = AppStore()

    // 清理历史账户
    for a in store.accounts { store.deleteAccount(a) }

    // 1. 创建账户
    do {
        try store.createAccount(name: "E2E 测试账本", password: "Vault#2026")
        check("创建账户并自动解锁", store.session != nil)
    } catch {
        check("创建账户并自动解锁", false); print(error); return
    }

    guard let session = store.session else { return }
    let acctName = session.meta.name

    // 2. 弱密码拒绝
    var rejected = false
    do { try store.createAccount(name: "弱密码", password: "123") } catch { rejected = true }
    check("短密码被拒绝", rejected)

    // 3. 重复账户名拒绝
    rejected = false
    do { try store.createAccount(name: "E2E 测试账本", password: "abcdef") } catch { rejected = true }
    check("重名账户被拒绝", rejected)

    // 4. 记账
    let e1 = LedgerEntry(kind: .income, amount: 20000, category: "工资薪金", wallet: "银行卡",
                         note: "工资", date: Date())
    let e2 = LedgerEntry(kind: .expense, amount: 3500, category: "餐饮", wallet: "微信",
                         note: "本月餐饮合计", date: Date())
    let e3 = LedgerEntry(kind: .expense, amount: 8000, category: "购物", wallet: "信用卡",
                         note: "换电脑", date: Date())
    store.saveEntry(e1); store.saveEntry(e2); store.saveEntry(e3)
    check("记入 3 笔流水", store.entries.count == 3)
    check("本月收入 = 20000", abs(store.income() - 20000) < 0.01)
    check("本月支出 = 11500", abs(store.expense() - 11500) < 0.01)
    check("本月结余 = 8500", abs(store.balance() - 8500) < 0.01)

    // 5. 编辑流水
    var edited = e2
    edited.amount = 4000
    store.saveEntry(edited)
    check("编辑后支出 = 12000", abs(store.expense() - 12000) < 0.01)
    check("编辑不新增记录", store.entries.count == 3)

    // 6. 预算 + 超支推送
    store.alerts = []
    store.saveBudget(Budget(scope: .total, category: "", amount: 10000, threshold: 0.8))
    check("总预算超支触发告警", store.alerts.contains { $0.level == .critical })
    check("超支告警有横幅", store.banner != nil)

    store.saveBudget(Budget(scope: .category, category: "餐饮", amount: 5000, threshold: 0.8))
    let catStatus = store.budgetStatus().first { $0.budget.scope == .category }
    check("分类预算已用 4000/5000 = 80%", catStatus.map { abs($0.progress - 0.8) < 0.001 } ?? false)

    // 7. 债务与还款
    var debt = Debt(title: "测试车贷", counterparty: "某银行", direction: .liability, kind: "车贷",
                    principal: 100000, startDate: Date().addingMonths(-2),
                    dueDate: Date().addingMonths(22), annualRate: 4.5, note: "")
    store.saveDebt(debt)
    store.addPayment(DebtPayment(date: Date(), amount: 5000, note: "第 1 期"), to: debt)
    debt = store.debts.first { $0.title == "测试车贷" }!
    check("还款后余额 = 95000", abs(debt.outstanding - 95000) < 0.01)
    check("还款进度 = 5%", abs(debt.progress - 0.05) < 0.0001)
    check("待偿还合计 = 95000", abs(store.totalPayable - 95000) < 0.01)

    // 8. 净资产 = 现金流 + 债权 - 债务
    // 编辑后支出 12000，现金 = 20000 - 12000 = 8000；待偿还 95000
    let expected: Double = 8000 - 95000
    check("净资产 = 现金流 - 债务 = -87000", abs(store.netWorth - expected) < 0.01)

    // 9. 锁定清空内存
    store.lock()
    check("锁定后清空内存数据", store.entries.isEmpty && store.session == nil)

    // 10. 错误密码登录失败
    guard let meta = store.accounts.first(where: { $0.name == acctName }) else {
        check("找回账户", false); return
    }
    var loginFailed = false
    do { try store.login(account: meta, password: "wrongpass") } catch { loginFailed = true }
    check("错误密码无法登录", loginFailed)

    // 11. 正确密码登录，数据完整回路
    do {
        try store.login(account: meta, password: "Vault#2026")
        check("正确密码登录成功", store.session != nil)
        check("登录后读回 3 笔流水", store.entries.count == 3)
        check("登录后读回预算 2 条", store.budgets.count == 2)
        check("登录后读回债务 1 笔", store.debts.count == 1)
        check("登录后还款记录保留", store.debts.first?.payments.count == 1)
        check("备注解密正确", store.entries.contains { $0.note == "换电脑" })
    } catch {
        check("正确密码登录成功", false); print(error)
    }

    // 12. 修改密码并重加密
    let beforeFingerprint = store.keyFingerprint
    do {
        try store.changePassword(old: "Vault#2026", new: "NewVault#2027")
        check("改密后密钥指纹变化", store.keyFingerprint != beforeFingerprint)
        check("改密后数据仍在", store.entries.count == 3)
    } catch {
        check("改密成功", false); print(error)
    }

    // 13. 旧密码失效
    var oldFailed = false
    do {
        let scoped = store.accounts.first { $0.name == acctName }!
        try store.login(account: scoped, password: "Vault#2026")
    } catch { oldFailed = true }
    check("改密后旧密码失效", oldFailed)

    // 14. 导出 xlsx（走与 UI 相同的生成逻辑）
    var sheets: [XSheet] = []
    var rows: [[XCell]] = [[.header("日期"), .header("类型"), .header("分类"),
                            .header("支付账户"), .header("备注"), .header("金额")]]
    for e in store.entries {
        rows.append([.text(Fmt.iso.string(from: e.date).prefix(10).description), .text(e.kind.label),
                     .text(e.category), .text(e.wallet), .text(e.note),
                     .number(e.kind == .expense ? -e.amount : e.amount)])
    }
    sheets.append(XSheet(name: "收支流水", rows: rows, columnWidths: [14, 10, 14, 12, 30, 14]))
    sheets.append(XSheet(name: "汇总概览", rows: [
        [.header("项目"), .header("数值")],
        [.text("收入"), .number(store.income())],
        [.text("支出"), .number(store.expense())],
        [.text("待偿还"), .number(store.totalPayable)]
    ], columnWidths: [20, 16]))
    let data = XLSXWriter.build(sheets)
    try? data.write(to: URL(fileURLWithPath: "/tmp/vl_e2e/out.xlsx"))
    check("导出 xlsx 非空", data.count > 900)

    // 15. 删除记录
    if let last = store.entries.first {
        store.deleteEntry(last)
        check("删除一笔后剩 2 笔", store.entries.count == 2)
    }

    // 16. 删除账户
    store.deleteAccount(store.accounts.first { $0.name == acctName }!)
    check("删除账户后列表为空", store.accounts.isEmpty)

    print("\n导出文件：/tmp/vl_e2e/out.xlsx")
}

func check(_ name: String, _ ok: Bool) {
    print((ok ? "✓ " : "✗ ") + name)
}

MainActor.assumeIsolated { e2e() }
