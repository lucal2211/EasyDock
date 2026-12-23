import AppKit
import ScreenCaptureKit

/// A picture of one window. Needs Screen Recording access; without it no previews are shown.
struct WindowPreview: Identifiable {
    let id: CGWindowID
    let title: String
    let image: NSImage
    let app: NSRunningApplication

    static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }

    static func load(for app: NSRunningApplication) async -> [WindowPreview] {
        guard isAllowed, let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) else { return [] }
        let windows = content.windows.filter {
            $0.owningApplication?.processID == app.processIdentifier && $0.windowLayer == 0
                && $0.frame.width > 120 && $0.frame.height > 90 && !($0.title ?? "").isEmpty
        }
        var previews: [WindowPreview] = []
        for window in windows.prefix(5) {
            let configuration = SCStreamConfiguration()
            let scale = min(1, 420 / max(window.frame.width, window.frame.height))
            configuration.width = Int(window.frame.width * scale)
            configuration.height = Int(window.frame.height * scale)
            configuration.showsCursor = false
            let filter = SCContentFilter(desktopIndependentWindow: window)
            guard let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration) else { continue }
            previews.append(WindowPreview(id: window.windowID, title: window.title ?? "",
                                          image: NSImage(cgImage: image, size: NSSize(width: image.width / 2, height: image.height / 2)), app: app))
        }
        return previews
    }

    func focus() {
        if let match = AppWindow.windows(of: app).first(where: { $0.title == title }) { match.focus() } else { app.activate() }
    }
}
