import Foundation
import SQLite3
import CryptoKit

// 功能自检：加密落库、解密还原、篡改检测、XLSX 结构、五险一金与个税
@MainActor
func selftest() {
    let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("vl_selftest")
    try? FileManager.default.removeItem(at: tmp)
    try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    let dbPath = tmp.appendingPathComponent("vault.db").path

    do {
        let store = AppStore.__testVault(path: dbPath)

        // 1. 密钥派生一致性
        let salt = VaultCrypto.randomBytes(16)
        let k1 = VaultCrypto.deriveKey(password: "Secret#2026", salt: salt)
        let k2 = VaultCrypto.deriveKey(password: "Secret#2026", salt: salt)
        let k3 = VaultCrypto.deriveKey(password: "Secret#2027", salt: salt)
        check("PBKDF2 同密码同盐一致", VaultCrypto.fingerprint(key: k1) == VaultCrypto.fingerprint(key: k2))
        check("PBKDF2 不同密码不同密钥", VaultCrypto.fingerprint(key: k1) != VaultCrypto.fingerprint(key: k3))

        // 2. GCM 往返
        let entry = LedgerEntry(kind: .expense, amount: 288.5, category: "餐饮",
                                wallet: "微信", note: "自检备注-唯一标记-9981", date: Date())
        let payload = Payload(kind: "entry", entry: entry)
        let plain = try JSONEncoder().encode(payload)
        let cipher = try VaultCrypto.seal(plain, key: k1)
        let back = try VaultCrypto.open(cipher, key: k1)
        check("AES-256-GCM 加解密往返一致", back == plain)
        check("密文长度 = 明文 + 16 tag + 12 nonce", cipher.count == plain.count + 28)

        // 3. 错误密钥必须失败
        var wrongFailed = false
        do { _ = try VaultCrypto.open(cipher, key: k3) } catch { wrongFailed = true }
        check("错误密钥解密被拒绝", wrongFailed)

        // 4. 篡改检测
        var tampered = cipher
        tampered[tampered.count - 1] ^= 0xFF
        var tamperFailed = false
        do { _ = try VaultCrypto.open(tampered, key: k1) } catch { tamperFailed = true }
        check("密文篡改被 GCM 拒绝", tamperFailed)

        // 5. 落库为密文，磁盘无明文
        let acct = UUID()
        try store.insert(acct: acct, cipher: cipher)
        _ = try store.insert(acct: acct, cipher: try VaultCrypto.seal(
            try JSONEncoder().encode(Payload(kind: "budget",
                                             budget: Budget(scope: .total, category: "", amount: 12000))),
            key: k1))
        let rows = try store.rows(acct: acct)
        check("数据库写入 2 条密文", rows.count == 2)

        let raw = try Data(contentsOf: URL(fileURLWithPath: dbPath))
        let rawText = String(decoding: raw, as: UTF8.self)
        check("磁盘不含明文备注", !rawText.contains("自检备注-唯一标记-9981"))
        check("磁盘不含明文字段名", !rawText.contains("\"expense\"") && !rawText.contains("\"kind\""))

        // 6. 重开数据库仍能解密
        try store.insert(acct: acct, cipher: try VaultCrypto.seal(
            try JSONEncoder().encode(Payload(kind: "entry", entry: entry)), key: k1))
        let reopened = AppStore.__testVault(path: dbPath)
        let rows2 = try reopened.rows(acct: acct)
        var decodeOK = false
        for (_, c) in rows2 {
            if let p = try? JSONDecoder().decode(Payload.self, from: try VaultCrypto.open(c, key: k1)),
               p.entry?.note == "自检备注-唯一标记-9981" {
                decodeOK = true
            }
        }
        check("重开数据库可正确解密", decodeOK)

        // 7. 账户隔离：另一个账户读不到
        let other = UUID()
        check("账户隔离（其他账户 0 条）", (try store.rows(acct: other)).isEmpty)

        // 8. XLSX 结构
        let sheet = XSheet(name: "测试", rows: [
            [.header("日期"), .header("金额"), .header("备注")],
            [.text("2026-11-10"), .number(-128.5), .text("含<特殊>字符&符号")]
        ], columnWidths: [14, 12, 24])
        let xlsx = XLSXWriter.build([sheet])
        check("XLSX 为 ZIP 容器(PK)", xlsx.count > 400 && xlsx[0] == 0x50 && xlsx[1] == 0x4B)
        let xlsxURL = tmp.appendingPathComponent("t.xlsx")
        try xlsx.write(to: xlsxURL)

        // 9. 五险一金
        var params = InsuranceParams()
        params.city = "北京"; params.base = 12000; params.housingRate = 12; params.specialDeduction = 0
        let r = InsuranceEngine.calculate(params: params, gross: 20000)
        check("养老个人 8% = 960", abs(r.items[0].personal - 960) < 0.01)
        check("公积金个人 12% = 1440", abs(r.items[5].personal - 1440) < 0.01)
        check("个人合计 = 2703", abs(r.personalTotal - 2703) < 0.01)
        check("应纳税所得额 = 12297", abs(r.taxable - 12297) < 0.01)
        check("个税 = 12297*20%-1410 = 1049.4", abs(r.tax - 1049.4) < 0.05)
        check("个税 3000 以内 = 3%", abs(InsuranceEngine.taxFor(3000) - 90) < 0.01)
        check("个税 0 收入 = 0", InsuranceEngine.taxFor(0) == 0)
        check("基数下限被夹紧", {
            var p = InsuranceParams(); p.city = "北京"; p.base = 100
            return InsuranceEngine.calculate(params: p, gross: 20000).items[0].base == 6821
        }())

        print("\n临时文件：\(tmp.path)")
    } catch {
        print("✗ 异常：\(error)")
    }
}

func check(_ name: String, _ ok: Bool) {
    print((ok ? "✓ " : "✗ ") + name)
}

MainActor.assumeIsolated { selftest() }
