import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

enum AppPaths {
    static var root: URL {
        // 允许通过 VL_ROOT 环境变量重定向（自动化测试 / 多实例隔离用）
        if let override = ProcessInfo.processInfo.environment["VL_ROOT"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        return base.appendingPathComponent("VaultLedger", isDirectory: true)
    }

    static var db: URL { root.appendingPathComponent("vault.db") }
    static var accounts: URL { root.appendingPathComponent("accounts.json") }
    static var exports: URL { root.appendingPathComponent("Exports", isDirectory: true) }

    static func ensure() throws {
        let fm = FileManager.default
        for dir in [root, exports] {
            if !fm.fileExists(atPath: dir.path) {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            }
        }
    }
}

/// 内置数据库：SQLite 仅存储「账号标识 + 密文 BLOB」。
/// 任何业务字段（金额、分类、备注、日期、债务、预算…）都以 AES-256-GCM 整包加密后落盘，
/// 明文字段不进入磁盘，数据库被直接拷贝也无法读出内容。
final class VaultStore {
    private var db: OpaquePointer?
    let path: String

    init(path: String) throws {
        self.path = path
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(path, &handle, flags, nil) == SQLITE_OK, let h = handle else {
            let msg = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "无法打开数据库"
            if handle != nil { sqlite3_close(handle) }
            throw VaultError.db(msg)
        }
        self.db = h
        sqlite3_busy_timeout(h, 3000)
        try exec("PRAGMA journal_mode = WAL;")
        try exec("PRAGMA synchronous = NORMAL;")
        try exec("""
        CREATE TABLE IF NOT EXISTS vault (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            acct TEXT NOT NULL,
            cipher BLOB NOT NULL,
            created REAL NOT NULL
        );
        """)
        try exec("CREATE INDEX IF NOT EXISTS idx_vault_acct ON vault(acct);")
        try exec("""
        CREATE TABLE IF NOT EXISTS vault_meta (
            k TEXT PRIMARY KEY,
            v TEXT NOT NULL
        );
        """)
    }

    deinit {
        if let db { sqlite3_close(db) }
    }

    // MARK: primitives

    private func exec(_ sql: String) throws {
        guard let db else { throw VaultError.db("连接已关闭") }
        var err: UnsafeMutablePointer<Int8>?
        if sqlite3_exec(db, sql, nil, nil, &err) != SQLITE_OK {
            let msg = err.map { String(cString: $0) } ?? "未知错误"
            if let err { sqlite3_free(err) }
            throw VaultError.db(msg)
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        guard let db else { throw VaultError.db("连接已关闭") }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let s = stmt else {
            throw VaultError.db(String(cString: sqlite3_errmsg(db)))
        }
        return s
    }

    // MARK: CRUD

    @discardableResult
    func insert(acct: UUID, cipher: Data) throws -> Int64 {
        let stmt = try prepare("INSERT INTO vault(acct, cipher, created) VALUES(?, ?, ?);")
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, (acct.uuidString as NSString).utf8String, -1, SQLITE_TRANSIENT)
        cipher.withUnsafeBytes { buf in
            _ = sqlite3_bind_blob(stmt, 2, buf.baseAddress, Int32(cipher.count), SQLITE_TRANSIENT)
        }
        sqlite3_bind_double(stmt, 3, Date().timeIntervalSince1970)
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw VaultError.db(String(cString: sqlite3_errmsg(db)))
        }
        return sqlite3_last_insert_rowid(db)
    }

    func update(rowID: Int64, cipher: Data) throws {
        let stmt = try prepare("UPDATE vault SET cipher = ? WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        cipher.withUnsafeBytes { buf in
            _ = sqlite3_bind_blob(stmt, 1, buf.baseAddress, Int32(cipher.count), SQLITE_TRANSIENT)
        }
        sqlite3_bind_int64(stmt, 2, rowID)
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw VaultError.db(String(cString: sqlite3_errmsg(db)))
        }
    }

    func delete(rowID: Int64) throws {
        let stmt = try prepare("DELETE FROM vault WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int64(stmt, 1, rowID)
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw VaultError.db(String(cString: sqlite3_errmsg(db)))
        }
    }

    func rows(acct: UUID) throws -> [(Int64, Data)] {
        let stmt = try prepare("SELECT id, cipher FROM vault WHERE acct = ? ORDER BY id ASC;")
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, (acct.uuidString as NSString).utf8String, -1, SQLITE_TRANSIENT)
        var out: [(Int64, Data)] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let rowID = sqlite3_column_int64(stmt, 0)
            let bytes = sqlite3_column_bytes(stmt, 1)
            if let blob = sqlite3_column_blob(stmt, 1), bytes > 0 {
                out.append((rowID, Data(bytes: blob, count: Int(bytes))))
            }
        }
        return out
    }

    func purge(acct: UUID) throws {
        let stmt = try prepare("DELETE FROM vault WHERE acct = ?;")
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, (acct.uuidString as NSString).utf8String, -1, SQLITE_TRANSIENT)
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw VaultError.db(String(cString: sqlite3_errmsg(db)))
        }
    }

    func stats() -> (records: Int, bytes: Int64) {
        var count = 0
        var size: Int64 = 0
        if let stmt = try? prepare("SELECT COUNT(*) FROM vault;") {
            if sqlite3_step(stmt) == SQLITE_ROW { count = Int(sqlite3_column_int64(stmt, 0)) }
            sqlite3_finalize(stmt)
        }
        let attrs = try? FileManager.default.attributesOfItem(atPath: path)
        size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        return (count, size)
    }

    func vacuum() {
        try? exec("VACUUM;")
    }
}
