import SwiftUI
import UniformTypeIdentifiers

/// The whole Dock: surface, tiles, label of the hovered tile and messages.
struct DockView: View {
    @EnvironmentObject var state: DockState
    @EnvironmentObject var store: DockStore
    @EnvironmentObject var monitor: AppMonitor
    @EnvironmentObject var settings: AppSettings

    static let margin: CGFloat = 6

    var body: some View {
        let items = state.entries()
        let metrics = state.metrics(for: items)
        let theme = store.active.theme ?? settings.theme
        let edge = settings.edge

        ZStack(alignment: edge.alignment) {
            Color.clear
            toast(theme)
                .padding(edge.padding, metrics.thickness + Self.margin + 14)
            dock(items, metrics, theme)
                .offset(state.isHidden ? edge.outward(metrics.thickness + Self.margin + 24) : .zero)
                .animation(.spring(response: 0.34, dampingFraction: 0.86), value: state.isHidden)
        }
        .preferredColorScheme(nil)
    }

    private func dock(_ items: [DockItem], _ metrics: DockState.Metrics, _ theme: DockTheme) -> some View {
        let edge = settings.edge, layout = metrics.layout
        let stack = edge.isVertical ? AnyLayout(VStackLayout(alignment: edge == .left ? .leading : .trailing, spacing: metrics.spacing))
                                    : AnyLayout(HStackLayout(alignment: .bottom, spacing: metrics.spacing))
        let length = layout.total + metrics.padding * 2.4
        let tint = settings.glassTint > 0 ? settings.accent.opacity(settings.glassTint) : Color.clear

        return ZStack(alignment: edge.alignment) {
            DockBackground(theme: theme, radius: metrics.thickness * settings.cornerRadius, tint: tint, accent: settings.accent,
                           isMoving: settings.animateThemes && !state.isHidden && !ProcessInfo.processInfo.isLowPowerModeEnabled)
                .frame(width: edge.isVertical ? metrics.thickness : length, height: edge.isVertical ? length : metrics.thickness)
            stack {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    DockTile(item: item, tile: metrics.tile, scale: layout.scales[index], length: layout.lengths[index],
                             theme: theme, isTransient: state.isTransient(item))
                }
            }
            .padding(edge.padding, metrics.padding)
            .frame(width: edge.isVertical ? nil : length, height: edge.isVertical ? length : nil)
        }
        .environment(\.colorScheme, theme.colorScheme ?? systemScheme)
        .offset(x: edge.isVertical ? 0 : layout.shift, y: edge.isVertical ? layout.shift : 0)
        .padding(edge.padding, Self.margin)
        .animation(.interactiveSpring(response: 0.16, dampingFraction: 0.9), value: layout)
    }

    @Environment(\.colorScheme) private var systemScheme

    @ViewBuilder private func toast(_ theme: DockTheme) -> some View {
        ZStack {
            if let text = state.toastText {
                Label(text, systemImage: state.toastSymbol).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    .padding(.horizontal, 16).padding(.vertical, 9).glassEffect(.regular, in: Capsule())
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: state.toastText)
    }
}

extension DockEdge {
    var alignment: Alignment { self == .bottom ? .bottom : self == .left ? .leading : .trailing }
    /// The side of a view that faces the screen edge.
    var padding: Edge.Set { self == .bottom ? .bottom : self == .left ? .leading : .trailing }
    func outward(_ distance: CGFloat) -> CGSize {
        switch self {
        case .bottom: return CGSize(width: 0, height: distance)
        case .left: return CGSize(width: -distance, height: 0)
        case .right: return CGSize(width: distance, height: 0)
        }
    }
}

/// One tile with its icon or widget, indicator, badge and label.
struct DockTile: View {
    let item: DockItem
    let tile: CGFloat, scale: CGFloat, length: CGFloat
    let theme: DockTheme
    let isTransient: Bool

    @EnvironmentObject var state: DockState
    @EnvironmentObject var store: DockStore
    @EnvironmentObject var monitor: AppMonitor
    @EnvironmentObject var settings: AppSettings
    @State private var isTargeted = false

    var body: some View {
        let edge = settings.edge
        content
            .frame(width: edge.isVertical ? tile * scale : length, height: edge.isVertical ? length : tile * scale)
            .background {
                if theme == .cards, item.kind != .separator, item.kind != .spacer {
                    RoundedRectangle(cornerRadius: tile * 0.27, style: .continuous).fill(.clear)
                        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: tile * 0.27, style: .continuous)).padding(-1.5)
                }
            }
            .overlay(alignment: edge.alignment) { indicator }
            .overlay(alignment: edge == .bottom ? .top : edge == .left ? .trailing : .leading) { label }
            .contentShape(Rectangle())
            .scaleEffect(isTargeted ? 1.12 : 1).animation(.spring(duration: 0.2), value: isTargeted)
            .opacity(state.dragged == item.id ? 0.35 : 1)
            .onHover { inside in
                if inside { state.hovered = item.id } else if state.hovered == item.id { state.hovered = nil }
            }
            .onTapGesture { DockActions.click(item) }
            .overlay { SecondaryClick { DockMenus.menu(for: item) } }
            .onDrag {
                guard !isTransient else { return item.fileURL.flatMap { NSItemProvider(contentsOf: $0) } ?? NSItemProvider() }
                state.dragged = item.id
                state.closePopover()
                return NSItemProvider(object: item.id.uuidString as NSString)
            }
            .onDrop(of: [.fileURL, .url, .text], delegate: TileDrop(item: item, isTargeted: $isTargeted))
            .accessibilityElement(children: .ignore).accessibilityLabel(item.title).accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private var content: some View {
        switch item.kind {
        case .separator:
            Capsule().fill(Color.primary.opacity(0.22))
                .frame(width: settings.edge.isVertical ? tile * 0.6 : 1.5, height: settings.edge.isVertical ? 1.5 : tile * 0.6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .spacer: Color.clear
        case .widget:
            if let kind = item.widget {
                WidgetTile(item: item, kind: kind, tile: tile * 0.94, compact: settings.edge.isVertical, fill: theme.widgetFill).padding(tile * 0.03)
            }
        case .group: AppGroupIcon(item: item, size: tile * scale)
        case .trash: TrashIcon().padding(tile * scale * 0.06)
        default: AppIcon(item: item, size: tile * scale)
        }
    }

    @ViewBuilder private var indicator: some View {
        let apps = item.children ?? [item]
        if settings.showIndicators, apps.contains(where: monitor.isRunning) {
            let isFront = monitor.frontmost != nil && apps.contains { $0.bundleID == monitor.frontmost }
            let long: CGFloat = isFront ? 12 : 4
            Capsule().fill(Color.primary.opacity(isFront ? 0.9 : 0.55))
                .frame(width: settings.edge.isVertical ? 4 : long, height: settings.edge.isVertical ? long : 4)
                .shadow(color: .black.opacity(theme.isAnimated ? 0.6 : 0), radius: 1)
                .offset(settings.edge.outward(max(5, tile * 0.13) * 0.5 + 2.5))
                .animation(.spring(duration: 0.25), value: isFront)
        }
    }

    @ViewBuilder private var label: some View {
        if settings.showLabels, state.hovered == item.id, state.openItem == nil, state.dragged == nil,
           item.kind != .separator, item.kind != .spacer, !state.isHidden {
            Text(item.title).font(.system(size: 13, weight: .medium)).lineLimit(1).fixedSize()
                .padding(.horizontal, 11).padding(.vertical, 5).glassEffect(.regular, in: Capsule())
                .offset(settings.edge.outward(settings.edge == .bottom ? -40 : -(tile * 0.3 + 40)))
                .allowsHitTesting(false)
        }
    }
}

/// An app, folder, file or link icon in the chosen style, with badge and launch bounce.
struct AppIcon: View {
    let item: DockItem, size: CGFloat
    /// Inside a folder tile: no badge and no bounce.
    var isMiniature = false
    @EnvironmentObject var monitor: AppMonitor
    @EnvironmentObject var settings: AppSettings
    @State private var isUp = false

    var body: some View {
        let isLaunching = item.bundleID.map(monitor.launching.contains) ?? false
        picture
            .padding(item.kind == .link ? size * 0.1 : 0)
            .overlay(alignment: .topTrailing) {
                if !isMiniature, let badge = monitor.badge(for: item) { BadgeView(text: badge, size: size) }
            }
            .offset(settings.edge.outward(isUp ? -size * 0.35 : 0))
            .onChange(of: isLaunching, initial: true) { _, launching in
                guard settings.bounceIcons, !isMiniature else { return }
                if launching { withAnimation(.easeOut(duration: 0.32).repeatForever(autoreverses: true)) { isUp = true } }
                else { withAnimation(.easeIn(duration: 0.2)) { isUp = false } }
            }
    }

    @ViewBuilder private var picture: some View {
        if item.bundleID == "com.apple.iCal", item.iconPath == nil { styled(CalendarIcon(size: size)) }
        else { styled(Image(nsImage: IconCache.shared.icon(for: item)).resizable().interpolation(.high).aspectRatio(contentMode: .fit)) }
    }

    @ViewBuilder private func styled(_ image: some View) -> some View {
        switch settings.iconStyle {
        case .original: image
        case .mono: image.grayscale(1).contrast(1.05)
        case .tinted: image.grayscale(1).colorMultiply(settings.accent.mix(with: .white, by: 0.25))
        case .faded: image.saturation(0.55).opacity(0.88)
        }
    }
}

/// The Calendar app's file icon has no date (the macOS Dock draws it live), so EasyDock draws its own.
private struct CalendarIcon: View {
    let size: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TimelineView(.everyMinute) { context in
            // App icons fill about 82 % of their canvas
            let side = size * 0.82
            VStack(spacing: -side * 0.05) {
                Text(context.date.formatted(.dateTime.weekday(.abbreviated))).font(.system(size: side * 0.24, weight: .semibold)).foregroundStyle(.red)
                Text(context.date.formatted(.dateTime.day())).font(.system(size: side * 0.6, weight: .regular)).foregroundStyle(scheme == .dark ? .white : .black)
            }
            .lineLimit(1).fixedSize().frame(width: side, height: side)
            .background(LinearGradient(colors: scheme == .dark ? [Color(white: 0.2), Color(white: 0.08)] : [.white, Color(white: 0.93)], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: side * 0.23, style: .continuous))
            .frame(width: size, height: size)
        }
    }
}

private struct TrashIcon: View {
    /// Looking into the trash needs Full Disk Access, so the icon stays neutral.
    var body: some View {
        Image(nsImage: NSImage(named: NSImage.trashEmptyName) ?? NSImage()).resizable().aspectRatio(contentMode: .fit)
    }
}

/// Right-clicks and control-clicks open a real AppKit menu, built only when it's needed.
struct SecondaryClick: NSViewRepresentable {
    var closesPanel = true
    let menu: () -> NSMenu

    func makeNSView(context: Context) -> ClickView { ClickView() }
    func updateNSView(_ view: ClickView, context: Context) { view.makeMenu = menu; view.closesPanel = closesPanel }

    final class ClickView: NSView {
        var makeMenu: (() -> NSMenu)?
        var closesPanel = true

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent else { return nil }
            let isSecondary = event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
            return isSecondary ? super.hitTest(point) : nil
        }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func rightMouseDown(with event: NSEvent) { show(event) }
        override func mouseDown(with event: NSEvent) { show(event) }
        private func show(_ event: NSEvent) {
            guard let menu = makeMenu?() else { return }
            if closesPanel { DockState.shared.closePopover() }
            NSMenu.popUpContextMenu(menu, with: event, for: self)
        }
    }
}

/// Dropping on a tile: tiles change places, files open with the app, go to the shelf or to the trash,
/// and apps, folders and links are added to the Dock.
private struct TileDrop: DropDelegate {
    let item: DockItem
    @Binding var isTargeted: Bool

    private var state: DockState { .shared }

    func validateDrop(info: DropInfo) -> Bool { true }

    func dropEntered(info: DropInfo) {
        if let dragged = state.dragged {
            if canTake(dragged) { isTargeted = true; return }
            withAnimation(.spring(duration: 0.25)) { DockStore.shared.move(dragged, to: item.id) }
        } else { isTargeted = true }
    }
    /// An app over a folder goes into it when dropped, instead of changing places.
    private func canTake(_ dragged: UUID) -> Bool {
        item.kind == .group && DockStore.shared.item(dragged)?.kind == .app
    }
    func dropExited(info: DropInfo) { isTargeted = false }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: state.dragged != nil ? .move : .copy) }

    func performDrop(info: DropInfo) -> Bool {
        isTargeted = false
        if let dragged = state.dragged {
            if canTake(dragged), let app = DockStore.shared.item(dragged) {
                withAnimation(.spring(duration: 0.3)) { DockStore.shared.put(app, into: item.id) }
            }
            state.dragged = nil
            return true
        }
        let providers = info.itemProviders(for: [.fileURL, .url])
        guard !providers.isEmpty else { return false }
        Task { @MainActor in
            var urls: [URL] = []
            for provider in providers {
                if let url = await provider.loadURL() { urls.append(url) }
            }
            DockActions.drop(urls, on: item)
        }
        return true
    }
}

extension NSItemProvider {
    func loadURL() async -> URL? {
        await withCheckedContinuation { continuation in
            guard canLoadObject(ofClass: URL.self) else { continuation.resume(returning: nil); return }
            _ = loadObject(ofClass: URL.self) { url, _ in continuation.resume(returning: url) }
        }
    }
}
