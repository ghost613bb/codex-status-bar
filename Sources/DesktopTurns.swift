import Foundation
import SQLite3

// 只读 Codex 的回合状态列，用于补上应用启动前或 hook 未送达的事件。
struct DesktopTurn {
    let sessionID: String
    let startedAt: TimeInterval
    let completedAt: TimeInterval?

    static func recent(at databasePath: String, now: TimeInterval) -> [DesktopTurn]? {
        var database: OpaquePointer?
        let result = sqlite3_open_v2(databasePath, &database, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(database) }
        guard result == SQLITE_OK else { return nil }

        // 崩溃可能留下未结束的旧回合，只看一天内且仍是该会话最新的回合。
        let sql = """
            SELECT t.thread_id, t.started_at, t.completed_at FROM thread_turns t
            WHERE ((t.status = 'inProgress' AND t.completed_at IS NULL AND t.started_at >= ?)
                OR (t.status = 'completed' AND t.completed_at >= ?))
            AND NOT EXISTS (SELECT 1 FROM thread_turns newer
                WHERE newer.thread_id = t.thread_id AND newer.rollout_ordinal > t.rollout_ordinal)
            ORDER BY t.started_at DESC
            """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_double(statement, 1, now - 86_400)
        sqlite3_bind_double(statement, 2, now - SessionState.doneVisibleFor)
        var turns: [DesktopTurn] = []
        var step = sqlite3_step(statement)
        while step == SQLITE_ROW {
            if let id = sqlite3_column_text(statement, 0) {
                let startedAt = sqlite3_column_double(statement, 1)
                let completedAt = sqlite3_column_type(statement, 2) == SQLITE_NULL ? nil : sqlite3_column_double(statement, 2)
                turns.append(DesktopTurn(sessionID: String(cString: id), startedAt: startedAt, completedAt: completedAt))
            }
            step = sqlite3_step(statement)
        }
        return step == SQLITE_DONE ? turns : nil
    }
}
