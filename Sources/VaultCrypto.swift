import Foundation
import CryptoKit
import CommonCrypto
import Security

enum VaultError: LocalizedError {
    case crypto(String)
    case db(String)
    case auth(String)
    case io(String)

    var errorDescription: String? {
        switch self {
        case .crypto(let m): return "加密模块异常：\(m)"
        case .db(let m): return "本地数据库异常：\(m)"
        case .auth(let m): return m
        case .io(let m): return "文件操作异常：\(m)"
        }
    }
}

/// AES-256-GCM 字段级加密 + PBKDF2-HMAC-SHA512 密钥派生
enum VaultCrypto {

    static let kdfIterations: UInt32 = 210_000
    static let keyBits = 32
    static let algorithmLabel = "AES-256-GCM"
    static let kdfLabel = "PBKDF2-HMAC-SHA512 · 210,000"
    /// 用于口令校验的固定明文（经 AES-GCM 加密后作为校验块，不泄露口令信息）
    static let canary = "VaultLedger::key-check::v1"

    // MARK: random

    static func randomBytes(_ count: Int) -> Data {
        var data = Data(count: count)
        let status = data.withUnsafeMutableBytes { buf -> Int32 in
            guard let base = buf.baseAddress else { return -1 }
            return SecRandomCopyBytes(kSecRandomDefault, count, base)
        }
        if status != errSecSuccess {
            // 极端情况下的兜底（系统熵源不可用）
            return Data((0..<count).map { _ in UInt8.random(in: 0...255) })
        }
        return data
    }

    // MARK: key derivation

    static func deriveKey(password: String, salt: Data) -> SymmetricKey {
        var derived = [UInt8](repeating: 0, count: keyBits)
        let saltBytes = [UInt8](salt)
        let pwdBytes = Array(password.utf8) + [0]
        let pwdLen = pwdBytes.count - 1

        let status = pwdBytes.withUnsafeBufferPointer { pwdBuf -> Int32 in
            saltBytes.withUnsafeBufferPointer { saltBuf -> Int32 in
                derived.withUnsafeMutableBufferPointer { outBuf -> Int32 in
                    guard let pwdBase = pwdBuf.baseAddress,
                          let saltBase = saltBuf.baseAddress,
                          let outBase = outBuf.baseAddress else { return -1 }
                    return CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        UnsafeRawPointer(pwdBase).assumingMemoryBound(to: Int8.self), pwdLen,
                        saltBase, saltBytes.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512),
                        kdfIterations,
                        outBase, keyBits
                    )
                }
            }
        }
        guard status == kCCSuccess else {
            // 不静默降级：用随机密钥保证安全（会导致无法解密，需重新登录）
            return SymmetricKey(data: randomBytes(keyBits))
        }
        return SymmetricKey(data: Data(derived))
    }

    // MARK: seal / open

    static func seal(_ plain: Data, key: SymmetricKey) throws -> Data {
        do {
            let box = try AES.GCM.seal(plain, using: key)
            guard let combined = box.combined else {
                throw VaultError.crypto("密文组装失败")
            }
            return combined
        } catch let e as VaultError {
            throw e
        } catch {
            throw VaultError.crypto("加密失败 \(error.localizedDescription)")
        }
    }

    static func seal(string: String, key: SymmetricKey) throws -> Data {
        try seal(Data(string.utf8), key: key)
    }

    static func open(_ cipher: Data, key: SymmetricKey) throws -> Data {
        do {
            let box = try AES.GCM.SealedBox(combined: cipher)
            return try AES.GCM.open(box, using: key)
        } catch let e as VaultError {
            throw e
        } catch {
            throw VaultError.crypto("解密失败（密钥不匹配或数据损坏）")
        }
    }

    static func openString(_ cipher: Data, key: SymmetricKey) throws -> String {
        let data = try open(cipher, key: key)
        guard let s = String(data: data, encoding: .utf8) else {
            throw VaultError.crypto("明文编码异常")
        }
        return s
    }

    // MARK: verifier

    static func verifier(key: SymmetricKey) throws -> Data {
        try seal(string: canary, key: key)
    }

    static func verify(_ verifierData: Data, key: SymmetricKey) -> Bool {
        guard let plain = try? openString(verifierData, key: key) else { return false }
        return plain == canary
    }

    static func fingerprint(key: SymmetricKey) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for: Data("VaultLedger.fp".utf8), using: key)
        return mac.prefix(8).map { String(format: "%02X", $0) }.joined()
    }

    static func sha256Hex(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

