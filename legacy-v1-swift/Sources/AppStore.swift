import Foundation
import CryptoKit
import SwiftUI
import AppKit
import UserNotifications

enum Route: String, CaseIterable, Identifiable, Hashable {
    case dashboard, entry, ledger, reports, budget, debt, insurance, export, security
    var id: String { rawValue }
}

struct Payload: Codable {
    var kind: String
    var entry: LedgerEntry?
    var budget: Budget?
    var debt: Debt?
    var settings: UserSettings?
}

struct Session {
    var meta: AccountMeta
    var key: SymmetricKey
}

@MainActor
final class AppStore: ObservableObject {

    // MARK: published state

    @Published var accounts: [AccountMeta] = []
    @Published var session: Session?
    @Published var entries: [LedgerEntry] = []
    @Published var budgets: [Budget] = []
    @Published var debts: [Debt] = []
    @Published var settings = UserSettings()
    @Published var alerts: [AppAlert] = []
    @Published var banner: AppAlert?
    @Published var route: Route = .dashboard
    @Published var authError: String?
    @Published var authBusy = false
    @Published var showAlertCenter = false
    @Published var toast: String?

    // MARK: private

    private var vault: VaultStore?
    private var rowMap: [UUID: Int64] = [:]
    private var settingsRow: Int64?
    private var firedAlerts: Set<String> = []
    private var bannerTask: DispatchWorkItem?

    let appVersion = "1.0.0"
    let authorID = "©️JohnJHZhang"

    /// 仅测试用：绕过账户流程直接拿到一个隔离的存储实例
    static func __testVault(path: String) -> VaultStore {
        try! VaultStore(path: path)
    }

    init() {
        try? AppPaths.ensure()
        loadAccounts()
        do {
            vault = try VaultStore(path: AppPaths.db.path)
        } catch {
            authError = error.localizedDescription
        }
    }

    // MARK: - Accounts

    private func loadAccounts() {
        guard let data = try? Data(contentsOf: AppPaths.accounts) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        accounts = (try? decoder.decode([AccountMeta].self, from: data)) ?? []
    }

    private func persistAccounts() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(accounts) else { return }
        try? data.write(to: AppPaths.accounts, options: [.atomic])
    }

    var storagePath: String { AppPaths.db.path }
    var vaultStats: (records: Int, bytes: Int64) { vault?.stats() ?? (0, 0) }
    var keyFingerprint: String {
        guard let session else { return "—" }
        return VaultCrypto.fingerprint(key: session.key)
    }

    // MARK: - Auth

    func createAccount(name: String, password: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw VaultError.auth("请输入账户名称") }
        guard password.count >= 6 else { throw VaultError.auth("密码至少 6 位字符") }
        guard !accounts.contains(where: { $0.name.lowercased() == trimmed.lowercased() }) else {
            throw VaultError.auth("该账户名称已存在")
        }
        let salt = VaultCrypto.randomBytes(16)
        let key = VaultCrypto.deriveKey(password: password, salt: salt)
        let meta = AccountMeta(
            name: trimmed,
            saltBase64: salt.base64EncodedString(),
            verifierBase64: try VaultCrypto.verifier(key: key).base64EncodedString(),
            colorSeed: Int.random(in: 0...5)
        )
        accounts.append(meta)
        persistAccounts()
        try openSession(meta: meta, key: key)
    }

    func login(account: AccountMeta, password: String) throws {
        guard let salt = Data(base64Encoded: account.saltBase64),
              let verifier = Data(base64Encoded: account.verifierBase64) else {
            throw VaultError.auth("账户数据损坏，请重建账户")
        }
        let key = VaultCrypto.deriveKey(password: password, salt: salt)
        guard VaultCrypto.verify(verifier, key: key) else {
            throw VaultError.auth("密码不正确")
        }
        try openSession(meta: account, key: key)
    }

    private func openSession(meta: AccountMeta, key: SymmetricKey) throws {
        try loadVault(meta: meta, key: key)
        session = Session(meta: meta, key: key)
        authError = nil
        route = .dashboard
        refreshBudgetAlerts()
    }

    func lock() {
        session = nil
        entries = []
        budgets = []
        debts = []
        settings = UserSettings()
        rowMap = [:]
        settingsRow = nil
        firedAlerts = []
        alerts = []
        banner = nil
        route = .dashboard
    }

    func deleteAccount(_ meta: AccountMeta) {
        try? vault?.purge(acct: meta.id)
        accounts.removeAll { $0.id == meta.id }
        persistAccounts()
        if session?.meta.id == meta.id { lock() }
    }

    func changePassword(old: String, new: String) throws {
        guard let session else { throw VaultError.auth("未登录") }
        guard new.count >= 6 else { throw VaultError.auth("新密码至少 6 位字符") }
        guard let salt = Data(base64Encoded: session.meta.saltBase64) else {
            throw VaultError.auth("账户数据损坏")
        }
        let oldKey = VaultCrypto.deriveKey(password: old, salt: salt)
        guard VaultCrypto.verify(Data(base64Encoded: session.meta.verifierBase64) ?? Data(), key: oldKey) else {
            throw VaultError.auth("原密码不正确")
        }
        // 新盐 → 新密钥 → 全库重新加密
        let newSalt = VaultCrypto.randomBytes(16)
        let newKey = VaultCrypto.deriveKey(password: new, salt: newSalt)
        let rows = try vault?.rows(acct: session.meta.id) ?? []
        for (rowID, cipher) in rows {
            let plain = try VaultCrypto.open(cipher, key: oldKey)
            let reSealed = try VaultCrypto.seal(plain, key: newKey)
            try vault?.update(rowID: rowID, cipher: reSealed)
        }
        let newVerifier = try VaultCrypto.verifier(key: newKey)
        if let idx = accounts.firstIndex(where: { $0.id == session.meta.id }) {
            accounts[idx].saltBase64 = newSalt.base64EncodedString()
            accounts[idx].verifierBase64 = newVerifier.base64EncodedString()
            persistAccounts()
            self.session = Session(meta: accounts[idx], key: newKey)
        }
        notifyInline("密钥已轮换，全部 \(rows.count) 条记录已用新密钥重新加密")
    }

    // MARK: - Vault IO

    private func loadVault(meta: AccountMeta, key: SymmetricKey) throws {
        entries = []
        budgets = []
        debts = []
        rowMap = [:]
        settingsRow = nil
        let rows = try vault?.rows(acct: meta.id) ?? []
        let decoder = JSONDecoder()
        for (rowID, cipher) in rows {
            guard let plain = try? VaultCrypto.open(cipher, key: key) else { continue }
            guard let payload = try? decoder.decode(Payload.self, from: plain) else { continue }
            switch payload.kind {
            case "entry":
                if var e = payload.entry {
                    if e.category.isEmpty { e.category = "其他" }
                    entries.append(e)
                    rowMap[e.id] = rowID
                }
            case "budget":
                if let b = payload.budget {
                    budgets.append(b)
                    rowMap[b.id] = rowID
                }
            case "debt":
                if let d = payload.debt {
                    debts.append(d)
                    rowMap[d.id] = rowID
                }
            case "settings":
                if let s = payload.settings { settings = s }
                settingsRow = rowID
            default:
                break
            }
        }
        entries.sort { $0.date == $1.date ? $0.createdAt > $1.createdAt : $0.date > $1.date }
        debts.sort { $0.startDate > $1.startDate }
    }

    private func write(_ payload: Payload, id: UUID) throws {
        guard let session else { throw VaultError.auth("未登录") }
        let plain = try JSONEncoder().encode(payload)
        let cipher = try VaultCrypto.seal(plain, key: session.key)
        if let rowID = rowMap[id] {
            try vault?.update(rowID: rowID, cipher: cipher)
        } else {
            let newRow = try vault?.insert(acct: session.meta.id, cipher: cipher) ?? 0
            rowMap[id] = newRow
            if payload.kind == "settings" { settingsRow = newRow }
        }
    }

    private func removeRecord(id: UUID) throws {
        guard let rowID = rowMap[id] else { return }
        try vault?.delete(rowID: rowID)
        rowMap.removeValue(forKey: id)
    }

    // MARK: - Entries

    func saveEntry(_ entry: LedgerEntry) {
        guard session != nil else { return }
        do {
            try write(Payload(kind: "entry", entry: entry), id: entry.id)
            if let idx = entries.firstIndex(where: { $0.id == entry.id }) {
                entries[idx] = entry
            } else {
                entries.append(entry)
            }
            entries.sort { $0.date == $1.date ? $0.createdAt > $1.createdAt : $0.date > $1.date }
            evaluateBudgets(trigger: entry)
        } catch {
            notifyInline(error.localizedDescription)
        }
    }

    func deleteEntry(_ entry: LedgerEntry) {
        do {
            try removeRecord(id: entry.id)
            entries.removeAll { $0.id == entry.id }
            notifyInline("已删除一笔记录")
        } catch {
            notifyInline(error.localizedDescription)
        }
    }

    // MARK: - Budgets

    func saveBudget(_ budget: Budget) {
        do {
            try write(Payload(kind: "budget", budget: budget), id: budget.id)
            if let idx = budgets.firstIndex(where: { $0.id == budget.id }) {
                budgets[idx] = budget
            } else {
                budgets.append(budget)
            }
            budgets.sort { $0.scope == .total && $1.scope != .total }
            evaluateBudgets(trigger: nil)
        } catch {
            notifyInline(error.localizedDescription)
        }
    }

    func deleteBudget(_ budget: Budget) {
        do {
            try removeRecord(id: budget.id)
            budgets.removeAll { $0.id == budget.id }
        } catch {
            notifyInline(error.localizedDescription)
        }
    }

    // MARK: - Debts

    func saveDebt(_ debt: Debt) {
        do {
            try write(Payload(kind: "debt", debt: debt), id: debt.id)
            if let idx = debts.firstIndex(where: { $0.id == debt.id }) {
                debts[idx] = debt
            } else {
                debts.append(debt)
            }
            debts.sort { $0.startDate > $1.startDate }
        } catch {
            notifyInline(error.localizedDescription)
        }
    }

    func deleteDebt(_ debt: Debt) {
        do {
            try removeRecord(id: debt.id)
            debts.removeAll { $0.id == debt.id }
        } catch {
            notifyInline(error.localizedDescription)
        }
    }

    func addPayment(_ payment: DebtPayment, to debt: Debt) {
        var d = debt
        // 同一期不重复记账
        if let p = payment.period, d.payments.contains(where: { $0.period == p }) {
            notifyInline("第 \(p) 期已记录过还款")
            return
        }
        d.payments.append(payment)
        d.payments.sort { $0.date > $1.date }
        saveDebt(d)

        if d.remainingPeriods == 0 || d.isSettled {
            push(AppAlert(title: "债务已结清",
                          message: "「\(d.title)」已全部还清，做得好 👏",
                          level: .info))
        } else if d.payments.filter({ $0.period != nil }).count == d.paidPeriods,
                  d.paidPeriods > 0 {
            // 剩余期数提示
            let remain = d.remainingPeriods
            if remain <= 3 {
                push(AppAlert(title: "还款进度提醒",
                              message: "「\(d.title)」仅剩 \(remain) 期，剩余待还 \(d.remainingAmount.yuan)。",
                              level: .info))
            }
        }
    }

    func removePayment(_ paymentID: UUID, from debt: Debt) {
        var d = debt
        d.payments.removeAll { $0.id == paymentID }
        saveDebt(d)
    }

    // MARK: - Settings

    func saveSettings() {
        do {
            try write(Payload(kind: "settings", settings: settings), id: UUID())
        } catch {
            notifyInline(error.localizedDescription)
        }
    }

    // MARK: - Budget evaluation & push

    private func refreshBudgetAlerts() {
        evaluateBudgets(trigger: nil)
    }

    private func evaluateBudgets(trigger entry: LedgerEntry?) {
        let now = Date()
        let monthEntries = entries.inMonth(now)
        let totalSpent = monthEntries.sum(.expense)
        var newAlerts: [AppAlert] = []

        for b in budgets {
            let spent = b.scope == .total ? totalSpent
                : monthEntries.filter { $0.category == b.category && $0.kind == .expense }.reduce(0) { $0 + $1.amount }
            guard b.amount > 0 else { continue }
            let ratio = spent / b.amount
            let label = b.scope == .total ? "本月总支出" : "「\(b.category)」"
            if ratio >= 1 {
                let key = "\(now.monthKey)|\(b.id)|over"
                if !firedAlerts.contains(key) {
                    firedAlerts.insert(key)
                    newAlerts.append(AppAlert(
                        title: "预算超支提醒",
                        message: "\(label)已达 \(b.amount.yuan) 预算的 \(Int(ratio * 100))%，超出 \((spent - b.amount).yuan)。",
                        level: .critical))
                }
            } else if ratio >= b.threshold {
                let key = "\(now.monthKey)|\(b.id)|warn"
                if !firedAlerts.contains(key) {
                    firedAlerts.insert(key)
                    newAlerts.append(AppAlert(
                        title: "预算接近上限",
                        message: "\(label)已使用 \(Int(ratio * 100))%，剩余 \((b.amount - spent).yuan)。",
                        level: .warning))
                }
            }
        }

        for a in newAlerts {
            push(a)
        }
        _ = entry
    }

    private func push(_ alert: AppAlert) {
        alerts.insert(alert, at: 0)
        if alerts.count > 30 { alerts.removeLast(alerts.count - 30) }
        banner = alert
        if settings.notifyEnabled { postSystemNotification(alert) }
        bannerTask?.cancel()
        let task = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.banner?.id == alert.id {
                withAnimation(.easeInOut(duration: 0.25)) { self.banner = nil }
            }
        }
        bannerTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: task)
    }

    private func postSystemNotification(_ alert: AppAlert) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.message
            content.sound = .default
            let request = UNNotificationRequest(identifier: alert.id.uuidString,
                                                content: content,
                                                trigger: nil)
            center.add(request, withCompletionHandler: nil)
        }
    }

    func notifyInline(_ msg: String) {
        withAnimation(.easeOut(duration: 0.2)) { toast = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
            guard let self, self.toast == msg else { return }
            withAnimation(.easeIn(duration: 0.2)) { self.toast = nil }
        }
    }

    // MARK: - Derived stats

    func monthEntries(_ date: Date) -> [LedgerEntry] { entries.inMonth(date) }

    func income(_ date: Date = Date()) -> Double { entries.inMonth(date).sum(.income) }
    func expense(_ date: Date = Date()) -> Double { entries.inMonth(date).sum(.expense) }
    func balance(_ date: Date = Date()) -> Double { income(date) - expense(date) }

    var netWorth: Double {
        let cash = entries.total
        let receivable = debts.filter { $0.direction == .receivable }.reduce(0) { $0 + $1.outstanding }
        let payable = debts.filter { $0.direction == .liability }.reduce(0) { $0 + $1.outstanding }
        return cash + receivable - payable
    }

    var totalReceivable: Double {
        debts.filter { $0.direction == .receivable }.reduce(0) { $0 + $1.outstanding }
    }

    var totalPayable: Double {
        debts.filter { $0.direction == .liability }.reduce(0) { $0 + $1.outstanding }
    }

    func budgetStatus(_ month: Date = Date()) -> [BudgetStatus] {
        let monthEntries = entries.inMonth(month)
        let totalSpent = monthEntries.sum(.expense)
        return budgets.map { b in
            let spent = b.scope == .total ? totalSpent
                : monthEntries.filter { $0.category == b.category && $0.kind == .expense }.reduce(0) { $0 + $1.amount }
            let progress = b.amount > 0 ? spent / b.amount : 0
            return BudgetStatus(id: b.id, budget: b, spent: spent,
                                progress: progress,
                                remaining: b.amount - spent,
                                over: progress >= 1,
                                warned: progress >= b.threshold && progress < 1)
        }
    }

    func last12Months() -> [(Date, Double, Double)] {
        let cal = Calendar.current
        var out: [(Date, Double, Double)] = []
        for i in stride(from: 11, through: 0, by: -1) {
            let d = Date().addingMonths(-i)
            guard let interval = cal.dateInterval(of: .month, for: d) else { continue }
            let slice = entries.inRange(interval.start, interval.end)
            out.append((d, slice.sum(.income), slice.sum(.expense)))
        }
        return out
    }

    func topCategories(_ kind: EntryKind, month: Date, limit: Int = 5) -> [(String, Double)] {
        Array(entries.inMonth(month).groupedByCategory(kind).prefix(limit))
    }

    var thisMonthDailyAvg: Double {
        let day = Calendar.current.component(.day, from: Date())
        return expense() / Double(max(1, day))
    }

    var savingsRate: Double {
        let inc = income()
        guard inc > 0 else { return 0 }
        return (inc - expense()) / inc
    }

    // MARK: - Demo data

    func seedDemoData() {
        let now = Date()
        let today = now.startOfDay
        /// 只保留今天及以前，避免出现"未来流水"
        func clamp(_ d: Date) -> Date? {
            let day = d.startOfDay
            guard day <= today else { return nil }
            return day
        }

        let suffix = ["午餐 · 公司楼下", "地铁通勤", "咖啡", "超市采购", "外卖",
                      "健身月卡", "书店", "打车", "话费充值", "水果"]
        var demo: [LedgerEntry] = []
        let expenseCats: [(String, Double)] = [
            ("餐饮", 38), ("交通", 12), ("购物", 268), ("居住", 4800),
            ("水电燃气", 186), ("通讯", 59), ("娱乐", 128), ("医疗", 320),
            ("教育", 599), ("人情往来", 500), ("旅行", 1280), ("保险", 260)
        ]
        for monthOffset in stride(from: 5, through: 0, by: -1) {
            let base = now.addingMonths(-monthOffset)
            if let d = clamp(base.startOfMonth.addingDays(9)) {
                demo.append(LedgerEntry(kind: .income, amount: 18600 + Double(Int.random(in: 0...12)) * 100,
                                        category: "工资薪金", wallet: "银行卡",
                                        note: "月度薪资", date: d))
            }
            if monthOffset % 2 == 0, let d = clamp(base.startOfMonth.addingDays(17)) {
                demo.append(LedgerEntry(kind: .income, amount: Double(Int.random(in: 8...26)) * 100,
                                        category: "投资收益", wallet: "支付宝",
                                        note: "基金分红", date: d))
            }
            for (i, cat) in expenseCats.enumerated() {
                let day = min(i * 2 + 2, 26)
                let wobble = 1.0 + Double(Int.random(in: -18...22)) / 100
                if let d = clamp(base.startOfMonth.addingDays(day)) {
                    demo.append(LedgerEntry(kind: .expense,
                                            amount: (cat.1 * wobble).rounded(),
                                            category: cat.0,
                                            wallet: Categories.wallets[i % Categories.wallets.count],
                                            note: i % 3 == 0 ? "示例数据 · 可删除" : "",
                                            date: d))
                }
            }
            for (i, note) in suffix.enumerated() where monthOffset < 2 {
                if let d = clamp(now.addingDays(-(i + 1))) {
                    demo.append(LedgerEntry(kind: .expense,
                                            amount: Double(Int.random(in: 15...95)),
                                            category: i % 3 == 0 ? "餐饮" : "交通",
                                            wallet: "微信",
                                            note: note,
                                            date: d))
                }
            }
        }
        for e in demo { saveEntry(e) }

        saveBudget(Budget(scope: .total, category: "", amount: 12000, threshold: 0.8))
        for (cat, amt) in [("餐饮", 1800.0), ("购物", 2000.0), ("交通", 600.0), ("娱乐", 800.0)] {
            saveBudget(Budget(scope: .category, category: cat, amount: amt, threshold: 0.85))
        }

        // 示例：24 期分期，年利率 7.2%，已还 4 期
        var loan = Debt(title: "笔记本分期", counterparty: "招商银行",
                        direction: .liability, kind: "信用卡",
                        principal: 18000, startDate: now.addingMonths(-4),
                        dueDate: now.addingMonths(20), annualRate: 7.2,
                        note: "示例数据 · 可删除")
        loan.plan = DebtPlan(terms: 24, method: .equalInstallment,
                             totalRepayment: DebtCalculator.totalPayment(
                                principal: 18000, annualRate: 7.2,
                                terms: 24, method: .equalInstallment))
        loan.payments = (1...4).map { k in
            DebtPayment(date: loan.startDate.addingMonths(k),
                        amount: DebtCalculator.schedule(principal: 18000, annualRate: 7.2,
                                                        terms: 24, method: .equalInstallment,
                                                        startDate: loan.startDate)[k - 1].payment,
                        note: "第 \(k) 期", period: k)
        }
        saveDebt(loan)

        // 示例：等额本金车贷
        var car = Debt(title: "车贷", counterparty: "工商银行",
                       direction: .liability, kind: "车贷",
                       principal: 96000, startDate: now.addingMonths(-6),
                       dueDate: now.addingMonths(30), annualRate: 4.35,
                       note: "示例数据 · 等额本金 36 期")
        car.plan = DebtPlan(terms: 36, method: .equalPrincipal,
                            totalRepayment: DebtCalculator.totalPayment(
                                principal: 96000, annualRate: 4.35,
                                terms: 36, method: .equalPrincipal))
        car.payments = (1...6).map { k in
            DebtPayment(date: car.startDate.addingMonths(k),
                        amount: DebtCalculator.schedule(principal: 96000, annualRate: 4.35,
                                                        terms: 36, method: .equalPrincipal,
                                                        startDate: car.startDate)[k - 1].payment,
                        note: "第 \(k) 期", period: k)
        }
        saveDebt(car)

        // 示例：借出款，分 3 期等额本息、免息
        var lent = Debt(title: "借给同事", counterparty: "王同学",
                        direction: .receivable, kind: "亲友借款",
                        principal: 6000, startDate: now.addingMonths(-2),
                        dueDate: now.addingMonths(1), annualRate: 0,
                        note: "约定 3 个月归还，已收 1 期")
        lent.plan = DebtPlan(terms: 3, method: .equalInstallment, totalRepayment: 6000)
        lent.payments = [DebtPayment(date: now.addingMonths(-1), amount: 2000,
                                     note: "第 1 期", period: 1)]
        saveDebt(lent)

        notifyInline("示例数据已载入，可随时删除")
    }
}
