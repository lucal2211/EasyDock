import AppKit

let arguments = CommandLine.arguments

// `EasyDock --hook <agent>` is called by Claude Code and Codex
if let index = arguments.firstIndex(of: "--hook") {
    HookForwarder.run(agent: arguments.indices.contains(index + 1) ? arguments[index + 1] : "claude")
}

// `EasyDock --restore-dock` brings the macOS Dock back, e.g. after a crash
if arguments.contains("--restore-dock") {
    SystemDock.restore()
    exit(0)
}

// Commands for the running app, e.g. in Shortcuts:
// `--workspace <name or number>`, `--next-workspace`, `--open <widget>`, `--close`, `--theme <name>`, `--settings [pane]`
for (flag, command) in [("--workspace", "workspace"), ("--next-workspace", "next"), ("--open", "open"), ("--close", "close"), ("--theme", "theme"), ("--settings", "settings")] {
    guard let index = arguments.firstIndex(of: flag) else { continue }
    let value = arguments.indices.contains(index + 1) ? arguments[index + 1] : ""
    DistributedNotificationCenter.default().postNotificationName(AppDelegate.commandNotification, object: "\(command):\(value)",
                                                                 userInfo: nil, deliverImmediately: true)
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
