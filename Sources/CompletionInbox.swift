import Foundation

struct FinishedTurn: Equatable {
    let sessionID: String
    let turnID: String
    let completedAt: TimeInterval
    var project: String

    var shortID: String { String(sessionID.suffix(6)) }
    // 同一会话的多个完成回合都跳回同一个聊天。
    var conversationURL: URL? {
        guard let id = UUID(uuidString: sessionID) else { return nil }
        return URL(string: "codex://threads/\(id.uuidString.lowercased())")
    }

    var alertName: String {
        guard !project.isEmpty else { return shortID }
        let shortProject = project.count > 7 ? String(project.prefix(6)) + "…" : project
        return "\(shortProject)·\(shortID)"
    }
    var displayName: String { project.isEmpty ? "会话 " + shortID : project + " · " + shortID }

    // 旧 hook 只有秒级结束时间；仅在与有编号的回合对账时容许时钟差。
    func matches(_ other: FinishedTurn) -> Bool {
        guard sessionID == other.sessionID else { return false }
        if !turnID.isEmpty && !other.turnID.isEmpty { return turnID == other.turnID }
        if turnID.isEmpty && other.turnID.isEmpty { return completedAt == other.completedAt }
        return abs(completedAt - other.completedAt) <= 2
    }
}

struct CompletionInbox {
    static let historyLimit = 10
    let launchedAt: TimeInterval
    private(set) var recent: [FinishedTurn] = []
    private var observed: [String: [FinishedTurn]] = [:]
    private var pending: [FinishedTurn] = []
    private var showing: FinishedTurn?
    private var endsAt: TimeInterval = 0

    init(launchedAt: TimeInterval) {
        self.launchedAt = launchedAt
    }

    mutating func record(_ events: [FinishedTurn]) {
        for event in events.sorted(by: { ($0.completedAt, $0.sessionID, $0.turnID) < ($1.completedAt, $1.sessionID, $1.turnID) }) {
            let matches = { (entry: FinishedTurn) in entry.matches(event) }
            if let index = observed[event.sessionID]?.firstIndex(where: matches),
               let previous = observed[event.sessionID]?[index] {
                var merged = previous.turnID.isEmpty ? event : previous
                if merged.project.isEmpty { merged.project = previous.project.isEmpty ? event.project : previous.project }
                observed[event.sessionID]?[index] = merged
                if let i = recent.firstIndex(where: matches) { recent[i] = merged }
                continue
            }
            observed[event.sessionID, default: []].append(event)
            recent.append(event)
            recent.sort { ($0.completedAt, $0.sessionID, $0.turnID) > ($1.completedAt, $1.sessionID, $1.turnID) }
            recent = Array(recent.prefix(Self.historyLimit))
            if event.completedAt >= launchedAt { pending.append(event) }
        }
    }

    func hasFinished(session: String, turn: String, since: TimeInterval) -> Bool {
        return observed[session]?.contains { finished in
            if !turn.isEmpty && !finished.turnID.isEmpty { return finished.turnID == turn }
            return finished.completedAt >= since
        } ?? false
    }

    // 按实际展示时间计时，让同时结束的每个回合都能单独显示四秒。
    mutating func notice(at now: TimeInterval, onStart: () -> Void = {}) -> FinishedTurn? {
        if now < endsAt { return showing }
        guard !pending.isEmpty else {
            showing = nil
            return nil
        }
        showing = pending.removeFirst()
        endsAt = now + 4
        onStart()
        return showing
    }
}
