import AppKit
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static let commandNotification = Notification.Name("de.luca.easydock.command")

    let updater = Updater(repository: "lucal2211/EasyDock")
    private let controller = DockController()
    private let hotKeys = HotKeys()
    private let settings = AppSettings.shared
    private let store = DockStore.shared
    private var statusItem: NSStatusItem?
    private var cancellables: Set<AnyCancellable> = []
    private var terminationSource: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        installEditMenu()
        // `kill` and `pkill` should bring the macOS Dock back, too
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        terminationSource = source

        AppMonitor.shared.start()
        if settings.replaceSystemDock { SystemDock.replace() }
        controller.start()

        let services = WidgetServices.shared
        services.timer.onFinished = { DockState.shared.toast(L("Time's up"), symbol: "timer", seconds: 6) }
        services.focus.onPhaseFinished = { finished, _ in
            DockState.shared.toast(finished == .work ? L("Time for a break") : L("Back to work"), symbol: "brain.head.profile", seconds: 6)
        }
        services.agents.onAttention = { [weak self] session in self?.agentNeedsAttention(session) }

        store.$workspaces.combineLatest(store.$activeID).receive(on: DispatchQueue.main).sink { [weak self] _ in self?.updateServices() }.store(in: &cancellables)
        settings.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in DispatchQueue.main.async { self?.applySettings() } }.store(in: &cancellables)

        hotKeys.onPress = { [weak self] index in
            guard let self else { return }
            withAnimation(.spring(duration: 0.35)) { if let index { self.store.activate(index: index) } else { self.store.step(1) } }
            DockState.shared.toast(self.store.active.name, symbol: self.store.active.symbol, seconds: 1.2)
        }
        updater.onAvailable = { DockState.shared.toast(LF("EasyDock %@ is available", $0.version), symbol: "arrow.down.app.fill", seconds: 6) }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(received(_:)), name: Self.commandNotification,
                                                            object: nil, suspensionBehavior: .deliverImmediately)
        applySettings()
        if !UserDefaults.standard.bool(forKey: "hasLaunched") {
            UserDefaults.standard.set(true, forKey: "hasLaunched")
            SettingsWindow.shared.show(.general)
        }
    }

    private func updateServices() { WidgetServices.shared.update(used: store.usedWidgets) }

    private func applySettings() {
        hotKeys.setEnabled(settings.workspaceHotKeys)
        if settings.replaceSystemDock != SystemDock.isReplaced {
            if settings.replaceSystemDock { SystemDock.replace() } else { SystemDock.restore() }
            controller.place()
            // The macOS Dock needs a moment to restart before the free space is right
            for delay in [1.0, 3.0] { DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.controller.place() } }
        }
        if settings.checkForUpdates { updater.startAutomaticChecks() } else { updater.stopAutomaticChecks() }
        if settings.showStatusItem, statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = NSImage(systemSymbolName: "dock.rectangle", accessibilityDescription: "EasyDock")
            item.menu = NSMenu()
            item.menu?.delegate = self
            statusItem = item
        } else if !settings.showStatusItem, let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        DockMenus.addGeneral(to: menu)
        menu.addItem(.separator())
        menu.addItem(ActionItem(L("Quit EasyDock")) { NSApp.terminate(nil) })
    }

    private func agentNeedsAttention(_ session: AgentSession) {
        guard settings.agentAlerts else { return }
        let text: String, symbol: String
        switch session.status {
        case .done: text = LF("%@ is done: %@", session.kind.title, session.project); symbol = "checkmark.circle.fill"
        case .failed: text = LF("%@ failed: %@", session.kind.title, session.project); symbol = "xmark.octagon.fill"
        default: text = LF("%@ needs you: %@", session.kind.title, session.project); symbol = "hand.raised.fill"
        }
        DockState.shared.toast(text, symbol: symbol, seconds: 6)
        if settings.agentSound { NSSound(named: session.status == .done ? "Glass" : "Ping")?.play() }
    }

    @objc private func received(_ notification: Notification) {
        let parts = (notification.object as? String ?? "").split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2 else { return }
        DispatchQueue.main.async { [self] in
            switch parts[0] {
            case "next": store.step(1)
            case "workspace":
                if let number = Int(parts[1]) { store.activate(index: number - 1) }
                else if let index = store.workspaces.firstIndex(where: { $0.name.caseInsensitiveCompare(parts[1]) == .orderedSame }) { store.activate(index: index) }
            case "open":
                if let item = store.active.items.first(where: { $0.widget?.rawValue == parts[1] || $0.title == parts[1] }) { DockActions.click(item) }
            case "close": DockState.shared.closePopover()
            case "theme": if let theme = DockTheme(rawValue: parts[1]) { settings.theme = theme }
            case "settings": SettingsWindow.shared.show(SettingsPane(rawValue: parts[1]))
            default: break
            }
        }
    }

    /// Opening EasyDock again shows the settings (there is no Dock icon or menu to click on).
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindow.shared.show()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.saveNow()
        controller.stop()
        SystemDock.restore()
    }

    /// Without a menu bar, ⌘C, ⌘V and ⌘A would do nothing in text fields.
    private func installEditMenu() {
        let main = NSMenu(), item = NSMenuItem(), edit = NSMenu(title: "Edit")
        for (title, action, key) in [("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: Selector((action)), keyEquivalent: key)
        }
        edit.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        item.submenu = edit
        main.addItem(item)
        NSApp.mainMenu = main
    }

    static func relaunch() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "while kill -0 \(getpid()) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
        try? process.run()
        NSApp.terminate(nil)
    }
}
