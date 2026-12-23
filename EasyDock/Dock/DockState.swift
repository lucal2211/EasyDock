import AppKit
import Combine
import SwiftUI

/// What the Dock is doing right now; shared by the views and the window controller.
final class DockState: ObservableObject {
    static let shared = DockState()

    /// Pointer position along the Dock, measured from the middle of the screen edge; nil when it's elsewhere.
    @Published var pointer: CGFloat?
    @Published var isHidden = false
    @Published var hovered: UUID?
    @Published var openItem: UUID?
    @Published var toastText: String?
    @Published var toastSymbol = "info.circle.fill"
    @Published var roll = 0
    /// Length of the screen edge the Dock sits on.
    @Published var available: CGFloat = 1400
    /// Tile that is being dragged inside the Dock.
    @Published var dragged: UUID?

    var openPopover: ((UUID, AnyView) -> Void)?
    var closePopover: () -> Void = {}

    private var toastWork: DispatchWorkItem?

    /// A short message above the Dock.
    func toast(_ text: String, symbol: String, seconds: Double = 2.5) {
        toastText = text
        toastSymbol = symbol
        toastWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.toastText = nil }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func configure(_ item: DockItem) { openPopover?(item.id, AnyView(ConfigurePanel(item: item))) }

    // MARK: Tiles and layout

    /// Pinned tiles plus running apps that aren't pinned, in front of the last separator.
    func entries() -> [DockItem] {
        let store = DockStore.shared, monitor = AppMonitor.shared
        var items = store.active.items
        guard AppSettings.shared.showRunningApps else { return items }
        let pinned = Set((items + items.flatMap { $0.children ?? [] }).filter { $0.kind == .app }.compactMap(\.bundleID))
        let extra = monitor.apps.filter { app in app.bundleID.map { !pinned.contains($0) } ?? false }
        guard !extra.isEmpty else { return items }
        let tiles = extra.map { app in
            DockItem(id: Self.transientID(app.bundleID ?? ""), kind: .app, title: app.name, path: app.url?.path, bundleID: app.bundleID)
        }
        let lastApp = items.lastIndex { $0.kind == .app }.map { $0 + 1 } ?? 0
        let separator = lastApp > 0 ? [DockItem(id: Self.transientID("separator"), kind: .separator)] : []
        items.insert(contentsOf: separator + tiles, at: lastApp)
        return items
    }

    private static var transientIDs: [String: UUID] = [:]
    /// Running apps keep the same ID while EasyDock runs, so their tiles don't flicker.
    private static func transientID(_ key: String) -> UUID {
        if let id = transientIDs[key] { return id }
        let id = UUID()
        transientIDs[key] = id
        return id
    }

    func isTransient(_ item: DockItem) -> Bool { DockStore.shared.item(item.id) == nil }

    struct Metrics {
        var tile: CGFloat, spacing: CGFloat, padding: CGFloat, maxScale: CGFloat
        var layout: DockLayout
        /// Height of the Dock's surface.
        var thickness: CGFloat { tile + padding * 2 }
    }

    func metrics(for items: [DockItem]) -> Metrics {
        let settings = AppSettings.shared
        let vertical = settings.edge.isVertical
        let units = items.map { $0.units(vertical: vertical) }
        let spacing = CGFloat(settings.tileSpacing)
        let tile = DockLayout.fittingTile(units: units, wanted: CGFloat(settings.tileSize), spacing: spacing, available: available - 60)
        let maxScale = settings.magnification ? CGFloat(settings.magnifiedScale) : 1
        let layout = DockLayout(base: units.map { $0 * tile }, magnifies: items.map(\.magnifies), spacing: spacing,
                                pointer: dragged == nil ? pointer : nil, maxScale: maxScale)
        return Metrics(tile: tile, spacing: spacing, padding: max(5, tile * 0.13), maxScale: maxScale, layout: layout)
    }
}

/// App icons and pictures, kept in memory.
final class IconCache {
    static let shared = IconCache()
    private var icons: [String: NSImage] = [:]
    private var pictures: [String: NSImage] = [:]
    private var loading: Set<String> = []

    func icon(for item: DockItem) -> NSImage {
        if let path = item.iconPath, let picture = picture(at: path) { return picture }
        switch item.kind {
        case .launcher: return icon(atPath: "/System/Applications/Apps.app")
        case .link: return pictures["link:" + (item.url ?? "")] ?? loadLinkIcon(item)
        default: return icon(atPath: item.fileURL?.path ?? item.path ?? "")
        }
    }

    private func icon(atPath path: String) -> NSImage {
        if let icon = icons[path] { return icon }
        let icon = NSWorkspace.shared.icon(forFile: path)
        icon.size = NSSize(width: 256, height: 256)
        icons[path] = icon
        return icon
    }

    func picture(at path: String) -> NSImage? {
        guard !path.isEmpty else { return nil }
        if let picture = pictures[path] { return picture }
        guard let picture = NSImage(contentsOfFile: (path as NSString).expandingTildeInPath) else { return nil }
        pictures[path] = picture
        return picture
    }

    /// The website's own touch icon; a globe until it's there.
    private func loadLinkIcon(_ item: DockItem) -> NSImage {
        let key = "link:" + (item.url ?? "")
        let placeholder = NSImage(systemSymbolName: "globe", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 100, weight: .regular)) ?? NSImage()
        guard !loading.contains(key), let url = item.url.flatMap(URL.init), let host = url.host, let scheme = url.scheme, scheme.hasPrefix("http") else { return placeholder }
        loading.insert(key)
        Task {
            for name in ["apple-touch-icon.png", "favicon.ico"] {
                guard let address = URL(string: "\(scheme)://\(host)/\(name)"), let (data, response) = try? await URLSession.shared.data(from: address),
                      (response as? HTTPURLResponse)?.statusCode == 200, let image = NSImage(data: data), image.size.width >= 16 else { continue }
                await MainActor.run {
                    self.pictures[key] = image
                    DockState.shared.objectWillChange.send()
                }
                return
            }
        }
        return placeholder
    }
}
