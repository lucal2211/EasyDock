import Foundation

/// `EasyDock --hook <agent>` is what Claude Code / Codex run as a hook. It reads the event JSON
/// from stdin, keeps only the fields the Dock needs and forwards them to the running app.
/// It always exits 0 and never writes to stdout, so it can't influence the agent.
enum HookForwarder {
    static func run(agent: String) -> Never {
        let input = FileHandle.standardInput.readDataToEndOfFile()
        guard let json = try? JSONSerialization.jsonObject(with: input) as? [String: Any] else { exit(0) }
        var slim: [String: Any] = [:]
        for key in ["hook_event_name", "session_id", "cwd", "tool_name", "message", "error"] {
            if let value = json[key] as? String { slim[key] = String(value.prefix(300)) }
        }
        if let prompt = json["prompt"] as? String { slim["prompt"] = String(prompt.prefix(200)) }
        guard let data = try? JSONSerialization.data(withJSONObject: slim),
              let payload = String(data: data, encoding: .utf8) else { exit(0) }
        DistributedNotificationCenter.default().postNotificationName(
            AgentService.hookNotification, object: agent, userInfo: ["payload": payload], deliverImmediately: true)
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        exit(0)
    }
}
