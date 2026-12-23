import AppKit

/// One tile in the Dock.
struct DockItem: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case app, folder, file, link, widget, separator, spacer, trash, launcher, group }

    var id = UUID()
    var kind: Kind
    var title = ""
    var path: String?
    var bundleID: String?
    var url: String?
    var widget: WidgetKind?
    /// Widget options, e.g. ["zone": "Asia/Tokyo"].
    var config: [String: String] = [:]
    /// Picture chosen by the user instead of the app's own icon.
    var iconPath: String?
    /// The apps in an app folder (`group`).
    var children: [DockItem]?

    static func app(_ url: URL) -> DockItem {
        DockItem(kind: .app, title: FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""),
                 path: url.path, bundleID: Bundle(url: url)?.bundleIdentifier)
    }

    static func app(bundleID: String) -> DockItem? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID).map(app)
    }

    static func widget(_ kind: WidgetKind, _ config: [String: String] = [:]) -> DockItem {
        DockItem(kind: .widget, title: kind.title, widget: kind, config: config)
    }

    static func group(_ title: String, _ apps: [DockItem] = []) -> DockItem {
        DockItem(kind: .group, title: title, children: apps)
    }

    static func link(_ url: URL, title: String? = nil) -> DockItem {
        DockItem(kind: .link, title: title ?? url.host ?? url.absoluteString, url: url.absoluteString)
    }

    /// An app, a folder, a file or a web link, whatever the URL points to.
    static func from(_ url: URL) -> DockItem {
        guard url.isFileURL else { return link(url) }
        if url.pathExtension == "app" { return app(url) }
        var isFolder: ObjCBool = false
        FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder)
        return DockItem(kind: isFolder.boolValue ? .folder : .file,
                        title: FileManager.default.displayName(atPath: url.path), path: url.path)
    }

    /// Where the app or file is now; apps are found by bundle ID when they were moved.
    var fileURL: URL? {
        if let path, FileManager.default.fileExists(atPath: path) { return URL(fileURLWithPath: path) }
        if let bundleID { return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) }
        return nil
    }

    /// Apps, folders and links grow under the pointer; widgets keep their size.
    var magnifies: Bool {
        switch kind {
        case .app, .folder, .file, .link, .trash, .launcher, .group: return true
        case .widget, .separator, .spacer: return false
        }
    }

    /// Length along the Dock in tiles.
    func units(vertical: Bool) -> CGFloat {
        switch kind {
        case .separator: return 0.22
        case .spacer: return 0.5
        case .widget: return vertical ? 1 : widget?.units ?? 1
        default: return 1
        }
    }
}

/// A named set of tiles. The user switches between them with ⌃⌥1 … ⌃⌥9.
struct Workspace: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var symbol = "square.grid.2x2"
    var items: [DockItem] = []
    /// Overrides the general theme while this workspace is active.
    var theme: DockTheme?
}
