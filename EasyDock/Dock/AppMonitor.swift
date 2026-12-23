import AppKit
import ApplicationServices
import Combine

/// Which apps are running, which is in front, and their badges.
final class AppMonitor: ObservableObject {
    static let shared = AppMonitor()

    struct RunningApp: Identifiable, Equatable {
        var id: pid_t { pid }
        let pid: pid_t
        let bundleID: String?
        let name: String
        let url: URL?
        var isHidden: Bool
    }

    @Published private(set) var apps: [RunningApp] = []
    @Published private(set) var frontmost: String?
    /// Bundle IDs of apps that are starting, for the bounce.
    @Published private(set) var launching: Set<String> = []
    /// App path → badge text, e.g. "3".
    @Published private(set) var badges: [String: String] = [:]

    private var observers: [NSObjectProtocol] = []
    private var runningObserver: NSKeyValueObservation?
    private var badgeTimer: Timer?
    private let queue = DispatchQueue(label: "easydock.badges", qos: .utility)

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                     NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification,
                     NSWorkspace.didActivateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                if name == NSWorkspace.didLaunchApplicationNotification,
                   let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                   let id = app.bundleIdentifier { self?.launching.remove(id) }
                self?.refresh()
            })
        }
        runningObserver = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refresh() }
        }
        refresh()
        badgeTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.refreshBadges() }
        refreshBadges()
    }

    private func refresh() {
        let own = getpid()
        let new = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != own && !$0.isTerminated }
            .map { RunningApp(pid: $0.processIdentifier, bundleID: $0.bundleIdentifier,
                              name: $0.localizedName ?? "", url: $0.bundleURL, isHidden: $0.isHidden) }
        if new != apps { apps = new }
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if front != frontmost { frontmost = front }
    }

    func running(_ item: DockItem) -> NSRunningApplication? {
        guard item.kind == .app else { return nil }
        let match = apps.first { app in
            if let id = item.bundleID { return app.bundleID == id }
            return app.url?.path == item.path
        }
        return match.flatMap { NSRunningApplication(processIdentifier: $0.pid) }
    }

    func isRunning(_ item: DockItem) -> Bool {
        item.kind == .app && apps.contains { item.bundleID != nil ? $0.bundleID == item.bundleID : $0.url?.path == item.path }
    }

    func markLaunching(_ bundleID: String) {
        launching.insert(bundleID)
        // Give up after a while, some apps never report that they finished
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in self?.launching.remove(bundleID) }
    }

    // MARK: Badges

    /// Badges are only drawn by the macOS Dock; Accessibility can read them there, even while it's hidden.
    private func refreshBadges() {
        guard AppSettings.shared.showBadges, AXIsProcessTrusted(),
              let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            if !badges.isEmpty { badges = [:] }
            return
        }
        let pid = dock.processIdentifier
        queue.async { [weak self] in
            let element = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(element, 1)
            var found: [String: String] = [:]
            for list in AX.children(element) {
                for tile in AX.children(list) {
                    guard let label: String = AX.value(tile, "AXStatusLabel"), !label.isEmpty,
                          let url: NSURL = AX.value(tile, kAXURLAttribute), let path = url.path else { continue }
                    found[path] = label
                }
            }
            DispatchQueue.main.async { if self?.badges != found { self?.badges = found } }
        }
    }

    func badge(for item: DockItem) -> String? {
        guard item.kind == .app, let path = item.path else { return nil }
        return badges[path]
    }
}

/// Small helpers around the Accessibility C API.
enum AX {
    static func value<T>(_ element: AXUIElement, _ attribute: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? T
    }

    static func children(_ element: AXUIElement) -> [AXUIElement] {
        value(element, kAXChildrenAttribute) ?? []
    }
}

/// The windows of an app, for the context menu and the previews.
struct AppWindow: Identifiable {
    let id = UUID()
    let title: String
    let isMinimized: Bool
    fileprivate let element: AXUIElement
    fileprivate let pid: pid_t

    static func windows(of app: NSRunningApplication) -> [AppWindow] {
        guard AXIsProcessTrusted() else { return [] }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.4)
        let windows: [AXUIElement] = AX.value(element, kAXWindowsAttribute) ?? []
        return windows.compactMap { window in
            let role: String? = AX.value(window, kAXSubroleAttribute)
            guard role == nil || role == kAXStandardWindowSubrole || role == kAXDialogSubrole else { return nil }
            let title: String = AX.value(window, kAXTitleAttribute) ?? ""
            return AppWindow(title: title.isEmpty ? app.localizedName ?? L("Window") : title,
                             isMinimized: AX.value(window, kAXMinimizedAttribute) ?? false,
                             element: window, pid: app.processIdentifier)
        }
    }

    func focus() {
        AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
        NSRunningApplication(processIdentifier: pid)?.activate()
    }

    func close() {
        guard let button: AXUIElement = AX.value(element, kAXCloseButtonAttribute) else { return }
        AXUIElementPerformAction(button, kAXPressAction as CFString)
    }
}
