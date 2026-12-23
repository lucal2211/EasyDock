import Foundation

/// Decides how a window has to change so it doesn't disappear behind the Dock. All rectangles
/// count from the top left of the main display, like in the Accessibility API.
enum WindowFitRules {
    enum Side { case bottom, left, right }

    /// The free part of the screen next to the Dock.
    struct Space: Equatable {
        var side: Side
        /// The screen edge the Dock sits on (a y position for the bottom, x for the sides).
        var edge: CGFloat
        /// How much room the Dock takes, measured from that edge.
        var depth: CGFloat
        var screen: CGRect
    }

    /// Maximized and tiled windows end at the screen edge, or a few points before it with tiling margins.
    private static let tolerance: ClosedRange<CGFloat> = -2...12

    /// The frame that ends at the Dock, or nil if the window doesn't reach the screen edge.
    /// Windows the user pushed partly off the screen are left alone.
    static func fitted(_ frame: CGRect, in space: Space) -> CGRect? {
        guard space.screen.contains(CGPoint(x: frame.midX, y: frame.midY)) else { return nil }
        var result = frame
        switch space.side {
        case .bottom:
            let gap = space.edge - frame.maxY
            guard tolerance.contains(gap) else { return nil }
            result.size.height -= space.depth - max(0, gap)
        case .left:
            let gap = frame.minX - space.edge
            guard tolerance.contains(gap) else { return nil }
            let shift = space.depth - max(0, gap)
            result.origin.x += shift
            result.size.width -= shift
        case .right:
            let gap = space.edge - frame.maxX
            guard tolerance.contains(gap) else { return nil }
            result.size.width -= space.depth - max(0, gap)
        }
        guard result.width >= 200, result.height >= 150 else { return nil }
        return result
    }

    /// The opposite: the fitted window reaches the screen edge again (the Dock was hidden, resized or quit).
    static func extended(_ frame: CGRect, in space: Space) -> CGRect {
        var result = frame
        switch space.side {
        case .bottom: result.size.height = space.edge - frame.minY
        case .left: result.size.width = frame.maxX - space.edge; result.origin.x = space.edge
        case .right: result.size.width = space.edge - frame.minX
        }
        return result
    }

    /// For windows seen for the first time, e.g. after EasyDock was restarted: one that starts at the
    /// menu bar and ends about where the Dock begins was fitted before. Returns its frame for the current Dock.
    static func adopted(_ frame: CGRect, in space: Space) -> CGRect? {
        guard frame.minY - space.screen.minY < 50, let target = fitted(extended(frame, in: space), in: space) else { return nil }
        let offset: CGFloat
        switch space.side {
        case .bottom: offset = target.maxY - frame.maxY
        case .left: offset = target.minX - frame.minX
        case .right: offset = target.maxX - frame.maxX
        }
        return abs(offset) <= 24 ? target : nil
    }

    static func isSame(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 3 && abs(a.minY - b.minY) < 3 && abs(a.width - b.width) < 3 && abs(a.height - b.height) < 3
    }
}
