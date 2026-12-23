import AppKit
import Combine

/// All workspaces and their tiles, saved as JSON in Application Support.
final class DockStore: ObservableObject {
    static let shared = DockStore()

    @Published var workspaces: [Workspace] = [] { didSet { scheduleSave() } }
    @Published var activeID = UUID() { didSet { scheduleSave() } }

    private struct Saved: Codable { var workspaces: [Workspace]; var activeID: UUID }
    private var saveWork: DispatchWorkItem?

    /// `EASYDOCK_DATA` points tests and screenshots at another folder.
    static var folder: URL {
        if let path = ProcessInfo.processInfo.environment["EASYDOCK_DATA"] { return URL(fileURLWithPath: path) }
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("EasyDock", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private static var fileURL: URL { folder.appendingPathComponent("workspaces.json") }

    private init() {
        if let data = try? Data(contentsOf: Self.fileURL),
           let saved = try? JSONDecoder().decode(Saved.self, from: data), !saved.workspaces.isEmpty {
            workspaces = saved.workspaces
            activeID = saved.activeID
        } else {
            if FileManager.default.fileExists(atPath: Self.fileURL.path) {
                // Never overwrite a file that can't be read; keep it for the user
                try? FileManager.default.moveItem(at: Self.fileURL, to: Self.fileURL.appendingPathExtension("unreadable"))
            }
            workspaces = [WorkspaceTemplate.imported()] + WorkspaceTemplate.allCases.map { $0.make() }
            activeID = workspaces[0].id
            saveNow()
        }
        if !workspaces.contains(where: { $0.id == activeID }) { activeID = workspaces[0].id }
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func saveNow() {
        saveWork?.cancel()
        guard let data = try? JSONEncoder().encode(Saved(workspaces: workspaces, activeID: activeID)) else { return }
        try? data.write(to: Self.fileURL, options: .atomic)
    }

    // MARK: Workspaces

    var activeIndex: Int { workspaces.firstIndex { $0.id == activeID } ?? 0 }

    var active: Workspace {
        get { workspaces[activeIndex] }
        set { workspaces[activeIndex] = newValue }
    }

    func activate(index: Int) {
        guard workspaces.indices.contains(index) else { return }
        activeID = workspaces[index].id
    }

    func step(_ offset: Int) {
        let count = workspaces.count
        guard count > 1 else { return }
        activate(index: ((activeIndex + offset) % count + count) % count)
    }

    func addWorkspace(_ workspace: Workspace) {
        workspaces.append(workspace)
    }

    func deleteWorkspace(_ id: UUID) {
        guard workspaces.count > 1 else { return }
        let wasActive = id == activeID
        workspaces.removeAll { $0.id == id }
        if wasActive { activeID = workspaces[0].id }
    }

    // MARK: Tiles of the active workspace

    func item(_ id: UUID) -> DockItem? { active.items.first { $0.id == id } }

    func add(_ item: DockItem, at index: Int? = nil) {
        if item.kind == .app, let bundleID = item.bundleID,
           active.items.contains(where: { $0.bundleID == bundleID || $0.children?.contains { $0.bundleID == bundleID } == true }) { return }
        // New tiles go before the trash, like in the macOS Dock
        let end = active.items.last?.kind == .trash ? active.items.count - 1 : active.items.count
        active.items.insert(item, at: min(max(0, index ?? end), active.items.count))
    }

    func remove(_ id: UUID) { active.items.removeAll { $0.id == id } }

    func update(_ item: DockItem) {
        guard let index = active.items.firstIndex(where: { $0.id == item.id }) else { return }
        active.items[index] = item
    }

    func move(_ id: UUID, to target: UUID) {
        guard id != target, let from = active.items.firstIndex(where: { $0.id == id }),
              let to = active.items.firstIndex(where: { $0.id == target }) else { return }
        let item = active.items.remove(at: from)
        active.items.insert(item, at: to)
    }

    // MARK: App folders

    var groups: [DockItem] { active.items.filter { $0.kind == .group } }

    /// Puts an app into a folder; it leaves its old place in the Dock.
    func put(_ app: DockItem, into group: UUID) {
        guard app.kind == .app else { return }
        active.items.removeAll { $0.id == app.id }
        guard let index = active.items.firstIndex(where: { $0.id == group }) else { return }
        var apps = active.items[index].children ?? []
        if !apps.contains(where: { $0.bundleID != nil ? $0.bundleID == app.bundleID : $0.path == app.path }) {
            var app = app
            app.id = UUID() // running apps come with a temporary ID
            apps.append(app)
        }
        active.items[index].children = apps
    }

    /// Creates a folder where the app is now.
    func makeGroup(with app: DockItem) {
        let index = active.items.firstIndex { $0.id == app.id } ?? active.items.lastIndex { $0.kind == .app }.map { $0 + 1 } ?? 0
        let group = DockItem.group(L("App Folder"))
        active.items.insert(group, at: index)
        put(app, into: group.id)
    }

    /// Takes an app out; with `keep` it goes back into the Dock behind the folder.
    func takeOut(_ app: UUID, of group: UUID, keep: Bool) {
        guard let index = active.items.firstIndex(where: { $0.id == group }),
              let item = active.items[index].children?.first(where: { $0.id == app }) else { return }
        active.items[index].children?.removeAll { $0.id == app }
        if keep { active.items.insert(item, at: index + 1) }
    }

    func dissolve(_ group: UUID) {
        guard let index = active.items.firstIndex(where: { $0.id == group }) else { return }
        let apps = active.items[index].children ?? []
        active.items.replaceSubrange(index...index, with: apps)
    }

    var usedWidgets: Set<WidgetKind> { Set(active.items.compactMap(\.widget)) }
}

/// Ready-made workspaces. Apps that aren't installed are left out.
enum WorkspaceTemplate: String, CaseIterable, Identifiable {
    case work, music, design, code

    var id: String { rawValue }

    var title: String {
        switch self {
        case .work: return L("Work")
        case .music: return L("Music")
        case .design: return L("Design")
        case .code: return L("Code")
        }
    }

    var symbol: String {
        switch self {
        case .work: return "briefcase.fill"
        case .music: return "music.note"
        case .design: return "paintpalette.fill"
        case .code: return "chevron.left.forwardslash.chevron.right"
        }
    }

    private var apps: [String] {
        switch self {
        case .work: return ["com.apple.finder", "com.apple.Safari", "com.apple.mail", "com.apple.iCal", "com.apple.Notes",
                            "com.microsoft.Word", "com.microsoft.Excel", "com.microsoft.Powerpoint"]
        case .music: return ["com.apple.finder", "com.apple.Music", "com.spotify.client", "com.apple.podcasts", "com.apple.garageband10",
                             "com.apple.logic10"]
        case .design: return ["com.apple.finder", "com.apple.Photos", "com.apple.Preview", "com.figma.Desktop",
                              "com.adobe.Photoshop", "com.apple.freeform"]
        case .code: return ["com.apple.finder", "com.apple.dt.Xcode", "com.microsoft.VSCode", "com.apple.Terminal",
                            "com.googlecode.iterm2", "com.anthropic.claudefordesktop", "com.apple.Safari"]
        }
    }

    private var widgets: [WidgetKind] {
        switch self {
        case .work: return [.calendar, .reminders, .focus, .mail]
        case .music: return [.nowPlaying, .lyrics, .volumeMixer, .soundOutput]
        case .design: return [.colorPicker, .screenshot, .shelf, .clipboard]
        case .code: return [.agents, .github, .cpu, .memory]
        }
    }

    func make() -> Workspace {
        Workspace(name: title, symbol: symbol,
                  items: apps.compactMap(DockItem.app(bundleID:)) + [DockItem(kind: .separator)]
                      + widgets.map { DockItem.widget($0) } + [DockItem(kind: .trash, title: L("Trash"))])
    }

    /// The first workspace: the same apps and folders as in the macOS Dock.
    static func imported() -> Workspace {
        let domain = "com.apple.dock" as CFString
        func tiles(_ key: String) -> [DockItem] {
            let entries = CFPreferencesCopyAppValue(key as CFString, domain) as? [[String: Any]] ?? []
            return entries.compactMap { entry in
                guard let data = entry["tile-data"] as? [String: Any] else { return nil }
                if let link = (data["url"] as? [String: Any])?["_CFURLString"] as? String, let url = URL(string: link) {
                    return .link(url, title: data["label"] as? String)
                }
                guard let file = (data["file-data"] as? [String: Any])?["_CFURLString"] as? String,
                      let url = URL(string: file), FileManager.default.fileExists(atPath: url.path) else {
                    return (data["bundle-identifier"] as? String).flatMap(DockItem.app(bundleID:))
                }
                return .from(url)
            }
        }
        var items = [DockItem.app(bundleID: "com.apple.finder")].compactMap { $0 } + tiles("persistent-apps")
        items.append(DockItem(kind: .separator))
        items += [.widget(.clock), .widget(.weather), .widget(.nowPlaying)]
        items.append(DockItem(kind: .separator))
        items += tiles("persistent-others")
        items.append(DockItem(kind: .trash, title: L("Trash")))
        return Workspace(name: L("Main"), symbol: "dock.rectangle", items: items)
    }
}
