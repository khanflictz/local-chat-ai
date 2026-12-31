import Foundation
import SQLite3

struct Conversation: Identifiable {
    var id: String, title: String, body: String, stamp = Date()
}
final class ChatStore {
    var db: OpaquePointer?
    init(_ file: URL) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard sqlite3_open(file.path, &db) == SQLITE_OK else { throw ChatError("History unavailable") }
        sqlite3_busy_timeout(db, 2000)
        _ = try query("CREATE TABLE IF NOT EXISTS chat(id TEXT PRIMARY KEY,title TEXT,body TEXT,stamp REAL)")
        _ = try query("PRAGMA secure_delete=ON")
    }
    deinit { sqlite3_close(db) }
    func query(_ sql: String, _ values: [String] = []) throws -> [Conversation] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw ChatError("Cannot open local history.") }
        defer { sqlite3_finalize(stmt) }
        for (i, v) in values.enumerated() {
            _ = v.withCString { sqlite3_bind_text(stmt, Int32(i + 1), $0, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) }
        }
        var rows = [Conversation]()
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_DONE { return rows }
            guard rc == SQLITE_ROW else { throw ChatError("History unavailable. Check free space.") }
            if sqlite3_column_count(stmt) < 3 { continue }
            func field(_ n: Int32) -> String { String(cString: sqlite3_column_text(stmt, n)) }
            rows.append(
                .init(
                    id: field(0), title: field(1), body: field(2),
                    stamp: Date(timeIntervalSince1970: sqlite3_column_count(stmt) > 3 ? sqlite3_column_double(stmt, 3) : 0)))
        }
    }
    func save(_ c: Conversation) throws {
        _ = try query(
            "INSERT OR REPLACE INTO chat VALUES(?,?,?,CAST(? AS REAL))", [c.id, c.title, c.body, String(Date().timeIntervalSince1970)])
    }
    func remove(_ id: String) throws { _ = try query("DELETE FROM chat WHERE id=?", [id]) }
    func all() throws -> [Conversation] { try query("SELECT id,title,body,stamp FROM chat ORDER BY stamp DESC") }
}
