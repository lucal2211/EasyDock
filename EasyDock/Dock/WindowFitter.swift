import AppKit
import ApplicationServices

/// Keeps maximized and tiled windows clear of the Dock. Only Apple's Dock can reserve screen space,
/// so EasyDock shortens such windows right after they were resized (needs Accessibility access).
final class WindowFitter {
    private struct Memory {
        var last: CGRect
        /// Frame before the window was maximized; a second double-click on the title bar goes back to it.
        var before: CGRect?
        var fitted: CGRect?
    }

    private var observers: [pid_t: AXObserver] = [:]
    private var pending: [AXUIElement: DispatchWorkItem] = [:]
    /// Only used on `queue`.
    private var memory: [AXUIElement: Memory] = [:]
    /// Only used on `queue`. Nil while the Dock hides itself or the setting is off.
    private var space: WindowFitRules.Space?
    private var mainSpace: WindowFitRules.Space?
    private let queue = DispatchQueue(label: "easydock.windows", qos: .userInteractive)

    private static let notifications = [kAXWindowResizedNotification, kAXWindowMovedNotification, kAXWindowCreatedNotification]

    /// Called regularly with the room the Dock takes; does nothing if that hasn't changed.
    func update(space new: WindowFitRules.Space?, apps: [pid_t]) {
        let new = AXIsProcessTrusted() ? new : nil
        if new != nil { apps.filter { observers[$0] == nil }.forEach(observe) }
        for pid in observers.keys where !apps.contains(pid) || new == nil { stopObserving(pid) }

        guard new != mainSpace else { return }
        mainSpace = new
        queue.async { [weak self] in
            guard let self else { return }
            let old = self.space
            self.space = new
            // Windows that were fitted before go straight to the new size, or fill the screen again
            for (window, entry) in self.memory {
                guard let old, let fitted = entry.fitted, let frame = Self.frame(of: window), WindowFitRules.isSame(frame, fitted) else { continue }
                let full = WindowFitRules.extended(frame, in: old)
                let target = new.flatMap { WindowFitRules.fitted(full, in: $0) }
                Self.set(target ?? full, of: window)
                let actual = Self.frame(of: window) ?? target ?? full
                self.memory[window]?.last = actual
                self.memory[window]?.fitted = target == nil ? nil : actual
            }
            if new != nil { apps.forEach(self.fitAll) }
        }
    }

    /// Before quitting: windows fill the screen again. Waits, because the app ends right afterwards.
    func stop() {
        observers.keys.forEach(stopObserving)
        queue.sync {
            guard let space else { return }
            for (window, entry) in memory {
                guard let fitted = entry.fitted, let frame = Self.frame(of: window), WindowFitRules.isSame(frame, fitted) else { continue }
                Self.set(WindowFitRules.extended(frame, in: space), of: window)
            }
            memory = [:]
        }
    }

    // MARK: Observing

    private func observe(_ pid: pid_t) {
        var observer: AXObserver?
        let result = AXObserverCreate(pid, { _, element, _, info in
            guard let info else { return }
            Unmanaged<WindowFitter>.fromOpaque(info).takeUnretainedValue().changed(element)
        }, &observer)
        guard result == .success, let observer else { return }
        let app = AXUIElementCreateApplication(pid)
        for name in Self.notifications {
            AXObserverAddNotification(observer, app, name as CFString, Unmanaged.passUnretained(self).toOpaque())
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        observers[pid] = observer
        queue.async { [weak self] in self?.fitAll(pid) }
    }

    private func stopObserving(_ pid: pid_t) {
        guard let observer = observers.removeValue(forKey: pid) else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    /// Waits until the zoom animation or the drag is over.
    private func changed(_ window: AXUIElement) {
        pending[window]?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pending[window] = nil
            if NSEvent.pressedMouseButtons != 0 { self.changed(window); return }
            self.queue.async { self.fit(window) }
        }
        pending[window] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09, execute: work)
    }

    // MARK: Fitting (on `queue`)

    private func fitAll(_ pid: pid_t) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.4)
        let windows: [AXUIElement] = AX.value(app, kAXWindowsAttribute) ?? []
        windows.forEach(fit)
        if memory.count > 200 { memory = memory.filter { Self.frame(of: $0.key) != nil } }
    }

    private func fit(_ window: AXUIElement) {
        AXUIElementSetMessagingTimeout(window, 0.4)
        guard let space, let frame = Self.frame(of: window) else { return }
        let isFullscreen: Bool = AX.value(window, "AXFullScreen") ?? false
        let isMinimized: Bool = AX.value(window, kAXMinimizedAttribute) ?? false
        let subrole: String? = AX.value(window, kAXSubroleAttribute)
        guard !isFullscreen, !isMinimized, subrole == nil || subrole == kAXStandardWindowSubrole else { return }

        if memory[window] == nil, let target = WindowFitRules.adopted(frame, in: space) {
            if target != frame { Self.set(target, of: window) }
            let actual = Self.frame(of: window) ?? target
            memory[window] = Memory(last: actual, fitted: actual)
            return
        }
        var entry = memory[window] ?? Memory(last: frame)
        guard let target = WindowFitRules.fitted(frame, in: space) else {
            entry.last = frame
            if let fitted = entry.fitted, !WindowFitRules.isSame(frame, fitted) { entry.fitted = nil }
            memory[window] = entry
            return
        }
        // Maximizing a window that already fills the free space means: back to the size before
        if let fitted = entry.fitted, WindowFitRules.isSame(entry.last, fitted), WindowFitRules.isSame(target, fitted), let before = entry.before {
            Self.set(before, of: window)
            memory[window] = Memory(last: before)
            return
        }
        if WindowFitRules.fitted(entry.last, in: space) == nil, entry.fitted == nil { entry.before = entry.last }
        Self.set(target, of: window)
        // Some windows only accept certain sizes; remember what they really did
        let actual = Self.frame(of: window) ?? target
        entry.fitted = actual
        entry.last = actual
        memory[window] = entry
    }

    // MARK: Accessibility

    private static func frame(of window: AXUIElement) -> CGRect? {
        guard let position: AXValue = AX.value(window, kAXPositionAttribute), let size: AXValue = AX.value(window, kAXSizeAttribute) else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(position, .cgPoint, &rect.origin), AXValueGetValue(size, .cgSize, &rect.size) else { return nil }
        return rect
    }

    private static func set(_ frame: CGRect, of window: AXUIElement) {
        var origin = frame.origin, size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin), let dimensions = AXValueCreate(.cgSize, &size) else { return }
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, dimensions)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
    }
}
