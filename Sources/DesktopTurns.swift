import Foundation
import SQLite3

struct DesktopTurn {
    let sessionID: String
    let turnID: String
    let startedAt: TimeInterval
    let completedAt: TimeInterval?
    var project = ""

    // 完成回合独立读取，即使同一会话在两次轮询之间已开始下一轮也能收到。
    static func recent(at databasePath: String, now: TimeInterval, completedSince: TimeInterval,
                       includeHistory: Bool) -> [DesktopTurn]? {
        var database: OpaquePointer?
        let result = sqlite3_open_v2(databasePath, &database, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(database) }
        guard result == SQLITE_OK else { return nil }

        // 新版 Codex 的内部子回合不单独提醒；旧数据库没有 root_turn_id。
        let hasRootID = sqlite3_table_column_metadata(database, nil, "thread_turns", "root_turn_id", nil, nil, nil, nil, nil) == SQLITE_OK
        func rootFilter(_ alias: String) -> String {
            if hasRootID { return "AND (\(alias).root_turn_id IS NULL OR \(alias).root_turn_id = \(alias).turn_id)" }
            return ""
        }
        let columns = "t.thread_id, t.turn_id, t.started_at, t.completed_at"
        var sql = """
            SELECT \(columns) FROM thread_turns t WHERE t.status = 'inProgress'
            AND t.completed_at IS NULL AND t.started_at >= ?1 \(rootFilter("t"))
            AND NOT EXISTS (SELECT 1 FROM thread_turns newer WHERE newer.thread_id = t.thread_id
                AND newer.rollout_ordinal > t.rollout_ordinal \(rootFilter("newer")))
            UNION ALL
            SELECT \(columns) FROM thread_turns t WHERE t.status = 'completed'
            AND t.completed_at >= ?2 \(rootFilter("t"))
            """
        if includeHistory {
            sql += """

                UNION ALL SELECT * FROM (SELECT \(columns) FROM thread_turns t
                WHERE t.status = 'completed' AND t.completed_at < ?2 \(rootFilter("t"))
                ORDER BY t.completed_at DESC LIMIT \(CompletionInbox.historyLimit))
                """
        }
        sql += " ORDER BY started_at DESC"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_double(statement, 1, now - 86_400)
        sqlite3_bind_double(statement, 2, completedSince)
        var turns: [DesktopTurn] = []
        var step = sqlite3_step(statement)
        while step == SQLITE_ROW {
            if let id = sqlite3_column_text(statement, 0), let turnID = sqlite3_column_text(statement, 1) {
                let startedAt = sqlite3_column_double(statement, 2)
                let completedAt = sqlite3_column_type(statement, 3) == SQLITE_NULL ? nil : sqlite3_column_double(statement, 3)
                turns.append(DesktopTurn(sessionID: String(cString: id), turnID: String(cString: turnID),
                                         startedAt: startedAt, completedAt: completedAt))
            }
            step = sqlite3_step(statement)
        }
        guard step == SQLITE_DONE else { return nil }
        let directory = URL(fileURLWithPath: databasePath).deletingLastPathComponent()
        let projects = projectNames(for: Set(turns.filter { $0.completedAt != nil }.map(\.sessionID)),
                                    at: directory.appendingPathComponent("state_5.sqlite").path)
        for index in turns.indices { turns[index].project = projects[turns[index].sessionID] ?? "" }
        return turns
    }

    // 用工作目录的末级名称标识任务；目录不可用时界面仍能显示会话短号。
    private static func projectNames(for sessions: Set<String>, at path: String) -> [String: String] {
        guard !sessions.isEmpty else { return [:] }
        var db: OpaquePointer?
        let result = sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(db) }
        guard result == SQLITE_OK else { return [:] }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT cwd FROM threads WHERE id = ?", -1, &statement, nil) == SQLITE_OK else { return [:] }
        defer { sqlite3_finalize(statement) }
        var projects: [String: String] = [:]
        for session in sessions {
            session.withCString { id in
                sqlite3_bind_text(statement, 1, id, -1, nil)
                if sqlite3_step(statement) == SQLITE_ROW, let cwd = sqlite3_column_text(statement, 0) {
                    projects[session] = (String(cString: cwd) as NSString).lastPathComponent
                }
                sqlite3_reset(statement)
                sqlite3_clear_bindings(statement)
            }
        }
        return projects
    }
}
