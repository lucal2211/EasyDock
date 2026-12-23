import AppKit
import Combine
import SwiftUI

/// A borderless panel that never takes the focus away from the app in front.
final class DockPanel: NSPanel {
    var allowsKey = false
    override var canBecomeKey: Bool { allowsKey }

    init(level: NSWindow.Level) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.level = level
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
    }
}

/// Clicks work right away, without activating the panel first.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Places the Dock on the screen, follows the pointer, hides and shows it, and opens the panels.
final class DockController {
    private let panel = DockPanel(level: NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow))))
    private let popover = DockPanel(level: .popUpMenu)
    private let state = DockState.shared
    private let settings = AppSettings.shared
    private var monitors: [Any] = []
    private var cancellables: Set<AnyCancellable> = []
    private var timer: Timer?
    private var hideWork: DispatchWorkItem?
    private var previewWork: DispatchWorkItem?
    private var screen: NSScreen?
    private var isCovered = false
    /// The open panel shows window previews: it closes as soon as the pointer leaves.
    private var isPreview = false
    private var lastSwipe = Date.distantPast
    private var tick = 0

    func start() {
        panel.contentView = FirstMouseHostingView(rootView: DockView().dockEnvironment())
        popover.allowsKey = true
        popover.hasShadow = false
        state.openPopover = { [weak self] id, view in self?.open(view, for: id, isPreview: false) }
        state.closePopover = { [weak self] in self?.closePopover() }

        place()
        panel.orderFrontRegardless()

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.place() }
        settings.objectWillChange.sink { [weak self] _ in DispatchQueue.main.async { self?.place() } }.store(in: &cancellables)
        // More or fewer tiles change the size of the Dock, and with it the room for windows
        DockStore.shared.$workspaces.map { _ in () }.merge(with: DockStore.shared.$activeID.map { _ in () }, AppMonitor.shared.$apps.map { _ in () })
            .debounce(for: .seconds(0.05), scheduler: DispatchQueue.main).sink { [weak self] in self?.place() }.store(in: &cancellables)
        state.$hovered.removeDuplicates().sink { [weak self] id in
            guard let self else { return }
            if self.isPreview, let id, id != self.state.openItem { self.closePopover() }
            self.schedulePreview(for: id)
        }.store(in: &cancellables)

        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        add(NSEvent.addGlobalMonitorForEvents(matching: moves) { [weak self] _ in self?.pointerMoved() })
        add(NSEvent.addLocalMonitorForEvents(matching: moves) { [weak self] event in self?.pointerMoved(); return event })
        add(NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.closePopover() })
        add(NSEvent.addLocalMonitorForEvents(matching: [.leftMouseUp]) { [weak self] event in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self?.state.dragged = nil }
            return event
        })
        add(NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel]) { [weak self] event in self?.scrolled(event); return event })
        add(NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard event.keyCode == 53, self?.popover.isVisible == true else { return event } // Escape
            self?.closePopover()
            return nil
        })
        // Catches drags, which send no move events, and checks regularly whether a window covers the Dock
        timer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.tick += 1
            if NSEvent.pressedMouseButtons != 0 { self.pointerMoved() } else if self.state.dragged != nil { self.state.dragged = nil }
            if self.tick % (self.settings.hideMode == .covered ? 4 : 10) == 0 { self.checkCover() }
        }
    }

    private func add(_ monitor: Any?) { if let monitor { monitors.append(monitor) } }

    // MARK: Placement

    private func chosenScreen() -> NSScreen? {
        switch settings.displayChoice {
        case .main: return NSScreen.screens.first
        case .builtIn: return NSScreen.screens.first { $0.localizedName.lowercased().contains("built-in") || $0.safeAreaInsets.top > 0 } ?? NSScreen.screens.first
        case .pointer: return screen.flatMap { NSScreen.screens.contains($0) ? $0 : nil } ?? NSScreen.main
        }
    }

    /// Also called after the macOS Dock was hidden or brought back, which changes the free space.
    func place() {
        guard let screen = chosenScreen() else { return }
        self.screen = screen
        let edge = settings.edge
        let length = edge.isVertical ? screen.frame.height : screen.frame.width
        if state.available != length { state.available = length }
        let metrics = state.metrics(for: state.entries())
        // Room for magnified icons and the label above them
        let depth = metrics.thickness + metrics.tile * (metrics.maxScale - 1) + 90 + (edge.isVertical ? 200 : 0)
        let inset = systemInset(on: screen)
        var frame = screen.frame
        switch edge {
        case .bottom: frame.origin.y += inset; frame.size.height = depth
        case .left: frame.origin.x += inset; frame.size.width = depth
        case .right: frame.origin.x += frame.width - depth - inset; frame.size.width = depth
        }
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        pointerMoved()
        checkCover()
    }

    /// While the macOS Dock is visible on the same edge, EasyDock sits next to it instead of on top.
    private func systemInset(on screen: NSScreen) -> CGFloat {
        guard !SystemDock.isReplaced else { return 0 }
        let visible = screen.visibleFrame, frame = screen.frame
        let inset: CGFloat
        switch settings.edge {
        case .bottom: inset = visible.minY - frame.minY
        case .left: inset = visible.minX - frame.minX
        case .right: inset = frame.maxX - visible.maxX
        }
        return inset > 10 ? inset : 0
    }

    // MARK: Pointer

    /// Pointer position along the Dock and its distance from the screen edge.
    private func pointerPosition() -> (along: CGFloat, distance: CGFloat) {
        let mouse = NSEvent.mouseLocation, frame = panel.frame
        switch settings.edge {
        case .bottom: return (mouse.x - frame.midX, mouse.y - frame.minY)
        case .left: return (frame.midY - mouse.y, mouse.x - frame.minX)
        case .right: return (frame.midY - mouse.y, frame.maxX - mouse.x)
        }
    }

    private func pointerMoved() {
        followPointerToOtherDisplay()
        let (along, distance) = pointerPosition()
        let metrics = state.metrics(for: state.entries())
        let isNearEdge = distance >= -2 && distance < 3 && metrics.layout.contains(along, padding: 60)
        if state.isHidden {
            if isNearEdge { reveal() }
            if !panel.ignoresMouseEvents { panel.ignoresMouseEvents = true }
            return
        }
        let wasInside = state.pointer != nil
        let reach = metrics.thickness + DockView.margin + (wasInside ? metrics.tile * (metrics.maxScale - 1) : 0)
        let isInside = distance >= -2 && distance <= reach && metrics.layout.contains(along, padding: metrics.padding * 1.2)
        if panel.ignoresMouseEvents == isInside { panel.ignoresMouseEvents = !isInside }
        if isInside {
            hideWork?.cancel()
            if state.pointer != along { state.pointer = along }
        } else if isPreview, popover.isVisible, !isPointerInPreview() {
            state.pointer = nil
            closePopover()
        } else if wasInside {
            state.pointer = nil
            state.hovered = nil
            hideIfNeeded(after: 0.35)
        }
    }

    private func isPointerInPreview() -> Bool {
        let mouse = NSEvent.mouseLocation, frame = popover.frame
        switch settings.edge {
        case .bottom: return NSRect(x: frame.minX, y: frame.minY - 20, width: frame.width, height: 220).contains(mouse)
        case .left: return NSRect(x: frame.minX - 20, y: frame.midY - 110, width: 600, height: 220).contains(mouse)
        case .right: return NSRect(x: frame.maxX - 580, y: frame.midY - 110, width: 600, height: 220).contains(mouse)
        }
    }

    private func followPointerToOtherDisplay() {
        guard settings.displayChoice == .pointer else { return }
        let mouse = NSEvent.mouseLocation
        guard let target = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }), target != screen else { return }
        let frame = target.frame
        let distance = settings.edge == .bottom ? mouse.y - frame.minY : settings.edge == .left ? mouse.x - frame.minX : frame.maxX - mouse.x
        guard distance < 3 else { return }
        screen = target
        place()
    }

    private func scrolled(_ event: NSEvent) {
        guard settings.scrollSwitchesWorkspace, event.window === panel, event.momentumPhase == [] else { return }
        let delta = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) ? event.scrollingDeltaX : 0
        guard abs(delta) > 12, Date().timeIntervalSince(lastSwipe) > 0.6 else { return }
        lastSwipe = Date()
        withAnimation(.spring(duration: 0.35)) { DockStore.shared.step(delta < 0 ? 1 : -1) }
        state.toast(DockStore.shared.active.name, symbol: DockStore.shared.active.symbol, seconds: 1.2)
    }

    // MARK: Hiding

    private var shouldHide: Bool {
        switch settings.hideMode {
        case .never: return isFullscreen
        case .covered: return isCovered
        case .always: return true
        }
    }
    private var isFullscreen = false
    private let fitter = WindowFitter()

    private func reveal() {
        hideWork?.cancel()
        state.isHidden = false
        pointerMoved()
        hideIfNeeded(after: 1.2)
    }

    private func hideIfNeeded(after delay: Double) {
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.shouldHide, self.state.pointer == nil, self.state.openItem == nil, self.state.dragged == nil else { return }
            self.state.isHidden = true
            self.panel.ignoresMouseEvents = true
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func checkCover() {
        guard let screen, let main = NSScreen.screens.first else { return }
        let metrics = state.metrics(for: state.entries())
        let length = metrics.layout.total + metrics.padding * 2, depth = metrics.thickness + DockView.margin
        var dock: CGRect
        switch settings.edge {
        case .bottom: dock = CGRect(x: panel.frame.midX - length / 2, y: panel.frame.minY, width: length, height: depth)
        case .left: dock = CGRect(x: panel.frame.minX, y: panel.frame.midY - length / 2, width: depth, height: length)
        case .right: dock = CGRect(x: panel.frame.maxX - depth, y: panel.frame.midY - length / 2, width: depth, height: length)
        }
        // Window lists count from the top left of the main display
        dock.origin.y = main.frame.maxY - dock.maxY
        let whole = CGRect(x: screen.frame.minX, y: main.frame.maxY - screen.frame.maxY, width: screen.frame.width, height: screen.frame.height)

        var covered = false, fullscreen = false
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        for window in list where window[kCGWindowLayer as String] as? Int == 0 {
            guard window[kCGWindowOwnerPID as String] as? pid_t != getpid(), (window[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
                  let bounds = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }) else { continue }
            if bounds.intersects(dock.insetBy(dx: 4, dy: 4)) { covered = true }
            if bounds.contains(whole) { fullscreen = true }
        }
        isCovered = covered
        fitWindows(screen: whole, mainHeight: main.frame.maxY, depth: depth)
        isFullscreen = fullscreen
        if shouldHide { if !state.isHidden, state.pointer == nil, state.openItem == nil { hideIfNeeded(after: 0.25) } }
        else if state.isHidden { state.isHidden = false; pointerMoved() }
    }

    /// Maximized windows end at the Dock while it's always visible.
    private func fitWindows(screen: CGRect, mainHeight: CGFloat, depth: CGFloat) {
        var space: WindowFitRules.Space?
        let isFreeing = SystemDock.isFreeingSpace()
        if settings.fitWindows, settings.hideMode == .never, !isFreeing {
            let side: WindowFitRules.Side, edge: CGFloat
            switch settings.edge {
            case .bottom: side = .bottom; edge = mainHeight - panel.frame.minY
            case .left: side = .left; edge = panel.frame.minX
            case .right: side = .right; edge = panel.frame.maxX
            }
            space = WindowFitRules.Space(side: side, edge: edge, depth: depth.rounded(), screen: screen)
        }
        fitter.update(space: space, apps: AppMonitor.shared.apps.map(\.pid))
    }

    /// Gives the windows their full size back before EasyDock quits.
    func stop() { fitter.stop() }

    // MARK: Panels

    private func open(_ content: AnyView, for id: UUID, isPreview: Bool) {
        self.isPreview = isPreview
        previewWork?.cancel()
        let items = state.entries()
        guard let index = items.firstIndex(where: { $0.id == id }), let screen else { return }
        let metrics = state.metrics(for: items)
        let along = metrics.layout.center(of: index)
        let edge = settings.edge
        let theme = DockStore.shared.active.theme ?? settings.theme

        let view = PopoverFrame(edge: edge, scheme: theme.colorScheme) { content }.dockEnvironment()
        let hosting = FirstMouseHostingView(rootView: AnyView(view))
        hosting.sizingOptions = []
        // The window is larger than the panel inside, so content may grow; clicks on the empty part close it
        let size = NSSize(width: 1000, height: min(620, screen.frame.height - 160))
        let gap = metrics.thickness + DockView.margin + 8
        var origin: NSPoint
        switch edge {
        case .bottom: origin = NSPoint(x: panel.frame.midX + along - size.width / 2, y: panel.frame.minY + gap)
        case .left: origin = NSPoint(x: panel.frame.minX + gap, y: panel.frame.midY - along - size.height / 2)
        case .right: origin = NSPoint(x: panel.frame.maxX - gap - size.width, y: panel.frame.midY - along - size.height / 2)
        }
        // Keep a panel of the usual width on the screen
        if edge == .bottom {
            let half: CGFloat = 185
            origin.x = min(max(origin.x, screen.frame.minX + half - size.width / 2), screen.frame.maxX - half - size.width / 2)
        } else { origin.y = min(max(origin.y, screen.frame.minY + 10), screen.frame.maxY - size.height - 10) }
        popover.contentView = hosting
        popover.setFrame(NSRect(origin: origin, size: size), display: true)
        // Window previews must not take the keyboard away from the app in front
        popover.allowsKey = !isPreview
        if isPreview { popover.orderFrontRegardless() } else { popover.makeKeyAndOrderFront(nil) }
        state.openItem = id
    }

    private func closePopover() {
        previewWork?.cancel()
        guard state.openItem != nil || popover.isVisible else { return }
        state.openItem = nil
        isPreview = false
        popover.orderOut(nil)
        popover.contentView = nil
        hideIfNeeded(after: 0.5)
    }

    /// Resting on a running app shows its windows.
    private func schedulePreview(for id: UUID?) {
        previewWork?.cancel()
        guard settings.windowPreviews, WindowPreview.isAllowed, let id, state.openItem == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.state.hovered == id, self.state.dragged == nil, NSEvent.pressedMouseButtons == 0,
                  let item = self.state.entries().first(where: { $0.id == id }), let app = AppMonitor.shared.running(item) else { return }
            Task { @MainActor in
                // Nothing to show for apps without windows
                guard !(await WindowPreview.load(for: app)).isEmpty, self.state.hovered == id else { return }
                self.open(AnyView(WindowsPanel(app: app)), for: id, isPreview: true)
            }
        }
        previewWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }
}

/// The glass card around a panel.
private struct PopoverFrame<Content: View>: View {
    let edge: DockEdge, scheme: ColorScheme?
    @ViewBuilder let content: Content
    @State private var isShown = false
    @Environment(\.colorScheme) private var systemScheme

    var body: some View {
        ZStack(alignment: edge.alignment) {
            Color.black.opacity(0.001).onTapGesture { DockState.shared.closePopover() }
            content.padding(16)
                .glassEffect(.regular.tint((scheme ?? systemScheme) == .dark ? .black.opacity(0.35) : .white.opacity(0.35)), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .environment(\.colorScheme, scheme ?? systemScheme)
                .padding(12)
                .scaleEffect(isShown ? 1 : 0.9, anchor: edge == .bottom ? .bottom : edge == .left ? .leading : .trailing).opacity(isShown ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { isShown = true } }
    }
}
