import AppKit

/// Moves the macOS Dock out of the way and brings it back. It can't be quit (it also runs Mission
/// Control), so it is set to hide with a delay so long that it never appears. The user's own
/// values are saved first and restored when EasyDock quits or the setting is turned off.
enum SystemDock {
    private static let domain = "com.apple.dock" as CFString
    private static let defaults = UserDefaults.standard
    private static let hiddenDelay = 1000.0

    static var isReplaced: Bool { defaults.bool(forKey: "systemDockReplaced") }

    static func replace() {
        guard !isReplaced else { return }
        // Remember what the user had; a missing value stays missing after restoring
        defaults.set(read("autohide") as? Bool ?? false, forKey: "systemDockAutohide")
        if let delay = read("autohide-delay") as? Double { defaults.set(delay, forKey: "systemDockDelay") }
        else { defaults.removeObject(forKey: "systemDockDelay") }
        defaults.set(true, forKey: "systemDockReplaced")
        write("autohide", true as CFBoolean)
        write("autohide-delay", hiddenDelay as CFNumber)
        restart()
    }

    static func restore() {
        guard isReplaced else { return }
        write("autohide", defaults.bool(forKey: "systemDockAutohide") as CFBoolean)
        write("autohide-delay", (defaults.object(forKey: "systemDockDelay") as? Double).map { $0 as CFNumber })
        defaults.set(false, forKey: "systemDockReplaced")
        restart()
    }

    private static var attempts = 0
    private static var lastAttempt = Date.distantPast
    private static let setAutohide: (@convention(c) (UInt8) -> Void)? = {
        let library = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_NOW)
        return dlsym(library, "CoreDockSetAutoHideEnabled").map { unsafeBitCast($0, to: (@convention(c) (UInt8) -> Void).self) }
    }()

    /// After a restart the hidden macOS Dock sometimes keeps its strip of the screen, and macOS then stops
    /// windows there. Telling the running Dock once more to hide frees it. True while that is still going on.
    static func isFreeingSpace() -> Bool {
        guard isReplaced, let setAutohide else { return false }
        let isReserved = NSScreen.screens.contains { screen in
            let frame = screen.frame, visible = screen.visibleFrame
            return visible.minY - frame.minY > 10 || visible.minX - frame.minX > 10 || frame.maxX - visible.maxX > 10
        }
        guard isReserved else { attempts = 0; return false }
        guard attempts < 6 else { return false }
        if Date().timeIntervalSince(lastAttempt) > 1 {
            lastAttempt = Date()
            attempts += 1
            setAutohide(1)
        }
        return true
    }

    private static func read(_ key: String) -> Any? {
        CFPreferencesCopyAppValue(key as CFString, domain)
    }

    private static func write(_ key: String, _ value: CFPropertyList?) {
        CFPreferencesSetAppValue(key as CFString, value, domain)
    }

    private static func restart() {
        CFPreferencesAppSynchronize(domain)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        process.arguments = ["Dock"]
        try? process.run()
        process.waitUntilExit()
    }
}
