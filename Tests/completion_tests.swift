import Foundation
import SQLite3

@main
struct CompletionTests {
    static func main() throws {
        let sessionID = UUID().uuidString
        let expectedLink = "codex://threads/\(sessionID.lowercased())"
        for turnID in ["first", "second"] {
            let task = FinishedTurn(sessionID: sessionID, turnID: turnID, completedAt: 1, project: "project")
            precondition(task.conversationURL?.absoluteString == expectedLink)
        }
        for invalidID in ["", "new", "123456", sessionID + "?prompt=test"] {
            let task = FinishedTurn(sessionID: invalidID, turnID: sessionID, completedAt: 1, project: "project")
            precondition(task.conversationURL == nil)
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("turns.sqlite").path
        var db: OpaquePointer?
        precondition(sqlite3_open(path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        let fixture = """
            CREATE TABLE thread_turns (thread_id, turn_id, started_at INTEGER, completed_at INTEGER,
                status TEXT, rollout_ordinal INTEGER, root_turn_id TEXT);
            INSERT INTO thread_turns VALUES ('a','a0',1,2,'completed',0,NULL),
                ('a','a1',50,101,'completed',1,'a1'), ('a','a2',101,101,'completed',2,'a2'),
                ('a','a3',101,NULL,'inProgress',3,'a3'), ('b','b1',51,101,'completed',1,'b1'),
                ('c','c1',80,NULL,'inProgress',1,'c1'), ('review','child',90,99,'completed',1,'c1'),
                ('d','failed',52,100,'failed',1,NULL);
            """
        precondition(sqlite3_exec(db, fixture, nil, nil, nil) == SQLITE_OK)
        let rows = DesktopTurn.recent(at: path, now: 103, completedSince: 100, includeHistory: true)!
        precondition(Set(rows.filter { $0.completedAt == nil }.map(\.turnID)) == ["a3", "c1"])
        let finished = rows.compactMap { row -> FinishedTurn? in
            guard let end = row.completedAt else { return nil }
            return FinishedTurn(sessionID: row.sessionID, turnID: row.turnID, completedAt: end, project: row.project)
        }
        var inbox = CompletionInbox(launchedAt: 100)
        inbox.record(finished)
        inbox.record(finished)
        inbox.record([FinishedTurn(sessionID: "b", turnID: "b1", completedAt: 102, project: "B")])
        precondition(inbox.recent.count == 4 && inbox.recent.first?.project == "B")
        var soundCount = 0
        let playSound = { soundCount += 1 }
        precondition(inbox.notice(at: 103, onStart: playSound)?.turnID == "a1")
        precondition(inbox.notice(at: 106, onStart: playSound)?.turnID == "a1")
        precondition(inbox.notice(at: 107, onStart: playSound)?.turnID == "a2")
        precondition(inbox.notice(at: 111, onStart: playSound)?.turnID == "b1")
        precondition(inbox.notice(at: 115, onStart: playSound) == nil)
        precondition(soundCount == 3)
        precondition(!inbox.hasFinished(session: "a", turn: "a3", since: 101))
        // 重启只恢复菜单；十条历史的容量不会截断待播队列。
        var restarted = CompletionInbox(launchedAt: 120)
        restarted.record(finished)
        precondition(restarted.notice(at: 120, onStart: playSound) == nil && restarted.recent.count == 4)
        precondition(soundCount == 3)
        for n in 0..<12 {
            restarted.record([FinishedTurn(sessionID: "a", turnID: "new-\(n)", completedAt: Double(121+n), project: "")])
        }
        precondition(restarted.recent.count == 10)
        for n in 0..<12 { precondition(restarted.notice(at: Double(150+n*4))?.turnID == "new-\(n)") }
        print("Completion queue, same-session turnover, duplicate delivery, history and desktop queries OK")
    }
}
