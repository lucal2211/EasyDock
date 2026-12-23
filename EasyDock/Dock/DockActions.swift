import AppKit
import SwiftUI

/// Clicks and drops on tiles.
enum DockActions {
    static func click(_ item: DockItem) {
        let state = DockState.shared
        if state.openItem == item.id { state.closePopover(); return }
        state.closePopover()
        let flags = NSEvent.modifierFlags

        switch item.kind {
        case .app:
            if flags.contains(.command), let url = item.fileURL { NSWorkspace.shared.activateFileViewerSelecting([url]); return }
            if flags.contains(.option) { NSWorkspace.shared.hideOtherApplications() }
            openApp(item)
        case .folder:
            guard let url = item.fileURL else { missing(item); return }
            if flags.contains(.command) { NSWorkspace.shared.open(url); return }
            state.openPopover?(item.id, AnyView(FolderPanel(root: url, title: item.title).frame(width: 340)))
        case .group: state.openPopover?(item.id, AnyView(AppGroupPanel(id: item.id)))
        case .file:
            guard let url = item.fileURL else { missing(item); return }
            NSWorkspace.shared.open(url)
        case .link:
            if let url = item.url.flatMap(URL.init) { NSWorkspace.shared.open(url) }
        case .trash:
            run("tell application \"Finder\"\nactivate\nopen trash\nend tell")
        case .launcher:
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Apps.app"))
        case .widget:
            if item.widget?.hasPopover == true { state.openPopover?(item.id, AnyView(WidgetPopover(item: item))) }
            else { WidgetAction.run(item) }
        case .separator, .spacer: break
        }
    }

    static func openApp(_ item: DockItem) {
        let monitor = AppMonitor.shared
        guard let url = item.fileURL else { missing(item); return }
        if let running = monitor.running(item) {
            if running.isActive, AppSettings.shared.hideOnSecondClick { running.hide(); return }
        } else if let id = item.bundleID { monitor.markLaunching(id) }
        // Also for running apps: this sends the same "reopen" event as a click in the macOS Dock
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            guard let error else { return }
            DispatchQueue.main.async { DockState.shared.toast(error.localizedDescription, symbol: "exclamationmark.triangle.fill", seconds: 4) }
        }
    }

    private static func missing(_ item: DockItem) {
        DockState.shared.toast(LF("“%@” can't be found.", item.title), symbol: "questionmark.folder.fill")
    }

    static func drop(_ urls: [URL], on item: DockItem) {
        guard !urls.isEmpty else { return }
        let files = urls.filter(\.isFileURL)
        let store = DockStore.shared
        let isOnlyApps = !files.isEmpty && files.allSatisfy { $0.pathExtension == "app" }

        if item.kind == .group, isOnlyApps {
            for url in files { store.put(.app(url), into: item.id) }
        } else if item.kind == .trash, !files.isEmpty {
            NSWorkspace.shared.recycle(files) { _, error in
                DispatchQueue.main.async {
                    DockState.shared.toast(error?.localizedDescription ?? LF("%d moved to the trash", files.count), symbol: "trash.fill")
                }
            }
        } else if item.widget == .shelf, !files.isEmpty {
            WidgetServices.shared.shelf.add(files)
        } else if item.kind == .app, !files.isEmpty, !isOnlyApps, let app = item.fileURL {
            NSWorkspace.shared.open(files, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        } else {
            let index = store.active.items.firstIndex { $0.id == item.id }
            withAnimation(.spring(duration: 0.3)) { for url in urls { store.add(.from(url), at: index) } }
        }
    }

    static func run(_ source: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            NSAppleScript(source: source)?.executeAndReturnError(&error)
            if let message = error?[NSAppleScript.errorMessage] as? String {
                DispatchQueue.main.async { DockState.shared.toast(message, symbol: "exclamationmark.triangle.fill", seconds: 4) }
            }
        }
    }
}

/// A menu item that runs a closure.
final class ActionItem: NSMenuItem {
    private let handler: () -> Void
    init(_ title: String, symbol: String? = nil, isOn: Bool = false, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
        state = isOn ? .on : .off
        if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }
    @objc private func run() { handler() }
}

/// The context menus.
enum DockMenus {
    static func menu(for item: DockItem) -> NSMenu {
        let menu = NSMenu()
        let store = DockStore.shared
        let isTransient = DockState.shared.isTransient(item)

        switch item.kind {
        case .app: addApp(item, isTransient, to: menu)
        case .folder, .file:
            if let url = item.fileURL {
                menu.addItem(ActionItem(L("Open")) { NSWorkspace.shared.open(url) })
                menu.addItem(ActionItem(L("Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([url]) })
            }
        case .group:
            for app in (item.children ?? []).prefix(20) { menu.addItem(ActionItem(app.title) { DockActions.openApp(app) }) }
            if item.children?.isEmpty == false { menu.addItem(.separator()) }
            menu.addItem(ActionItem(L("Open and Rename"), symbol: "pencil") { DockActions.click(item) })
            menu.addItem(ActionItem(L("Add Apps…"), symbol: "plus.app") { chooseApps(for: item.id) })
            menu.addItem(ActionItem(L("Dissolve Folder"), symbol: "folder.badge.minus") { withAnimation { store.dissolve(item.id) } })
        case .trash:
            menu.addItem(ActionItem(L("Open")) { DockActions.click(item) })
            menu.addItem(ActionItem(L("Empty Trash…")) { emptyTrash() })
        case .widget:
            if item.widget?.fields.isEmpty == false {
                menu.addItem(ActionItem(L("Options…"), symbol: "slider.horizontal.3") { DockState.shared.configure(item) })
            }
            if item.widget == .water { menu.addItem(ActionItem(L("One Less")) { WidgetServices.shared.daily.addWater(-1) }) }
            if item.widget == .counter {
                menu.addItem(ActionItem(L("One Less")) { WidgetServices.shared.daily.change(item.id, by: -1) })
                menu.addItem(ActionItem(L("Reset")) { WidgetServices.shared.daily.reset(item.id) })
            }
            if item.widget == .stopwatch { menu.addItem(ActionItem(L("Reset")) { WidgetServices.shared.stopwatch.stop() }) }
        default: break
        }

        if item.kind == .app {
            let folders = NSMenuItem(title: L("Put into App Folder"), action: nil, keyEquivalent: "")
            folders.image = NSImage(systemSymbolName: "square.grid.3x3.square", accessibilityDescription: nil)
            folders.submenu = NSMenu()
            for group in store.groups { folders.submenu?.addItem(ActionItem(group.title) { withAnimation { store.put(item, into: group.id) } }) }
            if !store.groups.isEmpty { folders.submenu?.addItem(.separator()) }
            folders.submenu?.addItem(ActionItem(L("New App Folder"), symbol: "plus") { withAnimation { store.makeGroup(with: item) } })
            menu.addItem(folders)
        }
        if !isTransient {
            if [.app, .folder, .file, .link].contains(item.kind) {
                menu.addItem(ActionItem(L("Change Icon…")) { chooseIcon(item) })
                if item.iconPath != nil {
                    menu.addItem(ActionItem(L("Use Original Icon")) { var item = item; item.iconPath = nil; store.update(item) })
                }
            }
            menu.addItem(ActionItem(L("Remove from Dock"), symbol: "minus.circle") { withAnimation { store.remove(item.id) } })
        }
        if menu.items.count > 0 { menu.addItem(.separator()) }
        addGeneral(to: menu, after: item)
        return menu
    }

    private static func addApp(_ item: DockItem, _ isTransient: Bool, to menu: NSMenu) {
        let running = AppMonitor.shared.running(item)
        if let running {
            let windows = AppWindow.windows(of: running)
            for window in windows.prefix(15) {
                menu.addItem(ActionItem(String(window.title.prefix(60)), symbol: window.isMinimized ? "minus.rectangle" : "macwindow") { window.focus() })
            }
            if !windows.isEmpty { menu.addItem(.separator()) }
        }
        if isTransient { menu.addItem(ActionItem(L("Keep in Dock"), symbol: "pin") { withAnimation { DockStore.shared.add(item, at: DockStore.shared.active.items.lastIndex { $0.kind == .app }.map { $0 + 1 }) } }) }
        if let url = item.fileURL { menu.addItem(ActionItem(L("Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }) }
        guard let running else {
            menu.addItem(ActionItem(L("Open")) { DockActions.openApp(item) })
            return
        }
        menu.addItem(ActionItem(running.isHidden ? L("Show") : L("Hide")) { if running.isHidden { running.unhide(); running.activate() } else { running.hide() } })
        if running.bundleIdentifier != "com.apple.finder" {
            menu.addItem(ActionItem(L("Quit")) { running.terminate() })
            // Like in the macOS Dock: with Option held, Quit becomes Force Quit
            let force = ActionItem(L("Force Quit")) { running.forceTerminate() }
            force.isAlternate = true
            force.keyEquivalentModifierMask = .option
            menu.addItem(force)
        }
    }

    /// Workspaces, adding tiles and settings; at the end of every menu.
    static func addGeneral(to menu: NSMenu, after item: DockItem? = nil) {
        let store = DockStore.shared
        let index = item.flatMap { item in store.active.items.firstIndex { $0.id == item.id } }.map { $0 + 1 }

        let spaces = NSMenuItem(title: L("Workspace"), action: nil, keyEquivalent: "")
        spaces.submenu = NSMenu()
        for (position, workspace) in store.workspaces.enumerated() {
            let entry = ActionItem(workspace.name, symbol: workspace.symbol, isOn: workspace.id == store.activeID) { store.activate(index: position) }
            if position < 9 { entry.keyEquivalent = "\(position + 1)"; entry.keyEquivalentModifierMask = [.control, .option] }
            spaces.submenu?.addItem(entry)
        }
        menu.addItem(spaces)

        let add = NSMenuItem(title: L("Add"), action: nil, keyEquivalent: "")
        add.submenu = NSMenu()
        add.submenu?.addItem(ActionItem(L("App, Folder or File…"), symbol: "plus.app") { chooseFiles(at: index) })
        add.submenu?.addItem(ActionItem(L("App Folder"), symbol: "square.grid.3x3.square") {
            let group = DockItem.group(L("App Folder"))
            withAnimation { store.add(group, at: index) }
            // Open it right away, so it can be named and filled
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { DockActions.click(group) }
        })
        add.submenu?.addItem(ActionItem(L("Web Link…"), symbol: "link") { addLink(at: index) })
        add.submenu?.addItem(ActionItem(L("Separator"), symbol: "line.diagonal") { store.add(DockItem(kind: .separator), at: index) })
        add.submenu?.addItem(ActionItem(L("Space"), symbol: "space") { store.add(DockItem(kind: .spacer), at: index) })
        add.submenu?.addItem(ActionItem(L("Apps Overview"), symbol: "square.grid.3x3") { store.add(DockItem(kind: .launcher, title: L("Apps")), at: index) })
        if !store.active.items.contains(where: { $0.kind == .trash }) {
            add.submenu?.addItem(ActionItem(L("Trash"), symbol: "trash") { store.add(DockItem(kind: .trash, title: L("Trash"))) })
        }
        add.submenu?.addItem(.separator())
        for category in WidgetCategory.allCases {
            let group = NSMenuItem(title: category.title, action: nil, keyEquivalent: "")
            group.submenu = NSMenu()
            for kind in WidgetKind.allCases where kind.category == category {
                group.submenu?.addItem(ActionItem(kind.title, symbol: kind.symbol) { withAnimation { store.add(.widget(kind), at: index) } })
            }
            add.submenu?.addItem(group)
        }
        menu.addItem(add)
        menu.addItem(ActionItem(L("EasyDock Settings…"), symbol: "gearshape") { SettingsWindow.shared.show() })
    }

    static func chooseFiles(at index: Int?) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        for url in panel.urls { DockStore.shared.add(.from(url), at: index) }
    }

    static func chooseApps(for group: UUID) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        DockState.shared.closePopover()
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            // An app that is already in the Dock moves into the folder
            let app = DockItem.app(url)
            let pinned = DockStore.shared.active.items.first { $0.kind == .app && $0.bundleID != nil && $0.bundleID == app.bundleID }
            DockStore.shared.put(pinned ?? app, into: group)
        }
        if let item = DockStore.shared.item(group) { DockActions.click(item) }
    }

    static func groupedAppMenu(_ app: DockItem, in group: UUID) -> NSMenu {
        let menu = NSMenu()
        addApp(app, false, to: menu)
        menu.addItem(.separator())
        menu.addItem(ActionItem(L("Move to the Dock"), symbol: "dock.arrow.down.rectangle") { withAnimation { DockStore.shared.takeOut(app.id, of: group, keep: true) } })
        menu.addItem(ActionItem(L("Remove from Folder"), symbol: "minus.circle") { withAnimation { DockStore.shared.takeOut(app.id, of: group, keep: false) } })
        return menu
    }

    static func addLink(at index: Int?) {
        let alert = NSAlert()
        alert.messageText = L("Add a Web Link")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.placeholderString = "https://"
        alert.accessoryView = field
        alert.addButton(withTitle: L("Add"))
        alert.addButton(withTitle: L("Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let text = field.stringValue.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, let url = URL(string: text.contains("://") ? text : "https://" + text), url.host != nil else { return }
        DockStore.shared.add(.link(url), at: index)
    }

    private static func chooseIcon(_ item: DockItem) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .icns]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // Keep a copy, so the icon stays when the original is moved
        let folder = DockStore.folder.appendingPathComponent("Icons", isDirectory: true)
        let copy = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension(url.pathExtension)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: url, to: copy)
            var item = item
            item.iconPath = copy.path
            DockStore.shared.update(item)
        } catch { DockState.shared.toast(error.localizedDescription, symbol: "exclamationmark.triangle.fill") }
    }

    private static func emptyTrash() {
        let alert = NSAlert()
        alert.messageText = L("Empty the Trash?")
        alert.informativeText = L("Everything in it is deleted for good. This can't be undone.")
        alert.alertStyle = .warning
        alert.addButton(withTitle: L("Empty Trash")).hasDestructiveAction = true
        alert.addButton(withTitle: L("Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        DockActions.run("tell application \"Finder\" to empty trash")
    }
}
