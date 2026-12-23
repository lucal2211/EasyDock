import SwiftUI

/// The look of the Dock: eight still themes and six animated ones, all drawn in code.
enum DockTheme: String, Codable, CaseIterable, Identifiable {
    case glass, clearGlass, frosted, dark, light, cards, slab, accent
    case neonCity, meadow, nightRain, winter, aurora, deepSpace

    var id: String { rawValue }
    var isAnimated: Bool { DockTheme.animated.contains(self) }
    static let animated: [DockTheme] = [.neonCity, .meadow, .nightRain, .winter, .aurora, .deepSpace]
    static let still: [DockTheme] = allCases.filter { !animated.contains($0) }

    var title: String {
        switch self {
        case .glass: return L("Liquid Glass")
        case .clearGlass: return L("Clear Glass")
        case .frosted: return L("Frosted")
        case .dark: return L("Dark")
        case .light: return L("Light")
        case .cards: return L("Cards")
        case .slab: return L("Slab")
        case .accent: return L("Accent Color")
        case .neonCity: return L("Neon City")
        case .meadow: return L("Meadow")
        case .nightRain: return L("Night Rain")
        case .winter: return L("Winter")
        case .aurora: return L("Aurora")
        case .deepSpace: return L("Deep Space")
        }
    }

    /// Fixed light or dark appearance; nil follows the system.
    var colorScheme: ColorScheme? {
        switch self {
        case .glass, .clearGlass, .frosted, .cards: return nil
        case .light, .meadow: return .light
        default: return .dark
        }
    }
}

extension DockTheme {
    /// Behind widgets: on a scene their text needs a calmer background than on glass.
    var widgetFill: Color {
        guard isAnimated else { return Color.primary.opacity(0.09) }
        return colorScheme == .light ? .white.opacity(0.62) : .black.opacity(0.42)
    }
}

/// The surface behind the tiles.
struct DockBackground: View {
    let theme: DockTheme
    let radius: CGFloat
    var tint: Color = .clear
    var accent: Color = .blue
    /// The scene stands still when the Dock is hidden or animations are off.
    var isMoving = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        switch theme {
        case .glass: Color.clear.glassEffect(.regular.tint(tint), in: shape)
        case .clearGlass: Color.clear.glassEffect(.clear.tint(tint), in: shape)
        case .frosted: shape.fill(.ultraThickMaterial).overlay(edge(shape, 0.18))
        case .dark: shape.fill(Color(white: 0.09).opacity(0.94)).overlay(edge(shape, 0.12))
        case .light: shape.fill(Color(white: 0.97).opacity(0.94)).overlay(shape.strokeBorder(.black.opacity(0.08)))
        case .cards: Color.clear
        case .slab:
            shape.fill(LinearGradient(colors: [Color(white: 0.30), Color(white: 0.13)], startPoint: .top, endPoint: .bottom))
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.04)],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
        case .accent:
            shape.fill(LinearGradient(colors: [accent.opacity(0.95), accent.mix(with: .black, by: 0.45)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(edge(shape, 0.25))
        default:
            ThemeScene(theme: theme, isMoving: isMoving)
                .clipShape(shape)
                .overlay(edge(shape, 0.2))
        }
    }

    private func edge(_ shape: RoundedRectangle, _ opacity: Double) -> some View {
        shape.strokeBorder(Color.white.opacity(opacity), lineWidth: 1)
    }
}

/// Animated scenes, drawn with a Canvas at 20 frames per second.
struct ThemeScene: View {
    let theme: DockTheme
    let isMoving: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !isMoving)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas(opaque: true) { context, size in
                switch theme {
                case .neonCity: Scenes.neonCity(&context, size, time)
                case .meadow: Scenes.meadow(&context, size, time)
                case .nightRain: Scenes.nightRain(&context, size, time)
                case .winter: Scenes.winter(&context, size, time)
                case .aurora: Scenes.aurora(&context, size, time)
                default: Scenes.deepSpace(&context, size, time)
                }
            }
        }
    }
}

private enum Scenes {
    /// The same pseudo-random number (0 … 1) for the same seed, so nothing jumps between frames.
    static func random(_ seed: Int) -> Double {
        let value = sin(Double(seed) * 127.1 + 311.7) * 43758.5453
        return value - value.rounded(.down)
    }

    static func sky(_ context: inout GraphicsContext, _ size: CGSize, _ colors: [Color]) {
        context.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
    }

    static func stars(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double, count: Int, height: Double = 1) {
        for index in 0..<count {
            let twinkle = 0.45 + 0.4 * sin(time * (0.6 + random(index + 900)) + Double(index))
            let radius = 0.5 + random(index + 300) * 0.9
            let point = CGPoint(x: random(index) * size.width, y: random(index + 600) * size.height * height)
            context.fill(Path(ellipseIn: CGRect(x: point.x, y: point.y, width: radius * 2, height: radius * 2)),
                         with: .color(.white.opacity(twinkle)))
        }
    }

    static func skyline(_ context: inout GraphicsContext, _ size: CGSize, seed: Int, height: Double, color: Color,
                        windows: [Color], time: Double) {
        var x = -10.0, index = seed
        while x < size.width {
            let width = 16 + random(index) * 26
            let tall = size.height * height * (0.45 + random(index + 50) * 0.55)
            context.fill(Path(CGRect(x: x, y: size.height - tall, width: width, height: tall)), with: .color(color))
            if !windows.isEmpty {
                var row = 0
                var y = size.height - tall + 5
                while y < size.height - 4 {
                    var column = 0
                    var wx = x + 4
                    while wx < x + width - 5 {
                        let key = index * 97 + row * 13 + column
                        // Now and then a window goes on or off
                        if random(key + Int(time / 7 + random(key) * 7)) > 0.55 {
                            context.fill(Path(CGRect(x: wx, y: y, width: 2.5, height: 3)),
                                         with: .color(windows[key % windows.count].opacity(0.85)))
                        }
                        wx += 6; column += 1
                    }
                    y += 8; row += 1
                }
            }
            x += width + 2
            index += 1
        }
    }

    static func neonCity(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double) {
        sky(&context, size, [Color(red: 0.10, green: 0.03, blue: 0.24), Color(red: 0.55, green: 0.10, blue: 0.48), Color(red: 1, green: 0.42, blue: 0.42)])
        let sun = size.height * 0.8
        context.fill(Path(ellipseIn: CGRect(x: size.width * 0.7, y: size.height * 0.25, width: sun, height: sun)),
                     with: .linearGradient(Gradient(colors: [.yellow, .pink]), startPoint: CGPoint(x: 0, y: size.height * 0.25),
                                           endPoint: CGPoint(x: 0, y: size.height)))
        skyline(&context, size, seed: 400, height: 0.75, color: Color(red: 0.25, green: 0.06, blue: 0.35), windows: [], time: time)
        skyline(&context, size, seed: 20, height: 0.6, color: Color(red: 0.07, green: 0.03, blue: 0.16),
                windows: [.cyan, .pink, .yellow], time: time)
    }

    static func nightRain(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double) {
        sky(&context, size, [Color(red: 0.03, green: 0.06, blue: 0.13), Color(red: 0.08, green: 0.16, blue: 0.27)])
        skyline(&context, size, seed: 150, height: 0.65, color: Color(red: 0.02, green: 0.04, blue: 0.09),
                windows: [.orange, Color(red: 1, green: 0.85, blue: 0.55)], time: time)
        var rain = Path()
        for index in 0..<Int(size.width / 7) {
            let speed = 90 + random(index) * 80
            let y = (time * speed + random(index + 70) * 400).truncatingRemainder(dividingBy: size.height + 20) - 10
            let x = random(index + 200) * size.width - y * 0.15
            rain.move(to: CGPoint(x: x, y: y))
            rain.addLine(to: CGPoint(x: x - 1.6, y: y + 9))
        }
        context.stroke(rain, with: .color(Color(red: 0.7, green: 0.85, blue: 1).opacity(0.4)), lineWidth: 0.9)
    }

    static func meadow(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double) {
        sky(&context, size, [Color(red: 0.36, green: 0.68, blue: 0.93), Color(red: 0.78, green: 0.92, blue: 0.96)])
        for index in 0..<max(2, Int(size.width / 220)) {
            let x = (random(index) * size.width + time * (3 + random(index + 9) * 4)).truncatingRemainder(dividingBy: size.width + 90) - 70
            let y = size.height * (0.06 + random(index + 40) * 0.25)
            for (dx, dy, radius) in [(0.0, 4.0, 9.0), (12, 0, 12), (28, 4, 9)] {
                context.fill(Path(ellipseIn: CGRect(x: x + dx, y: y + dy, width: radius * 2, height: radius * 1.3)), with: .color(.white.opacity(0.85)))
            }
        }
        for (layer, color) in [Color(red: 0.45, green: 0.73, blue: 0.36), Color(red: 0.27, green: 0.57, blue: 0.27)].enumerated() {
            var hill = Path()
            hill.move(to: CGPoint(x: 0, y: size.height))
            for x in stride(from: 0.0, through: size.width + 8, by: 8) {
                let wave = sin(x / (70 - Double(layer) * 20) + Double(layer) * 2) * size.height * 0.07
                hill.addLine(to: CGPoint(x: x, y: size.height * (0.6 + Double(layer) * 0.17) + wave))
            }
            hill.addLine(to: CGPoint(x: size.width, y: size.height))
            context.fill(hill, with: .color(color))
        }
        let petals: [Color] = [.white, .yellow, .pink, .purple]
        for index in 0..<Int(size.width / 14) {
            let sway = sin(time * 1.3 + Double(index)) * 1.5
            let x = random(index + 500) * size.width, y = size.height * (0.8 + random(index + 700) * 0.17)
            var stem = Path()
            stem.move(to: CGPoint(x: x, y: y + 7)); stem.addLine(to: CGPoint(x: x + sway, y: y))
            context.stroke(stem, with: .color(Color(red: 0.15, green: 0.4, blue: 0.15)), lineWidth: 1)
            context.fill(Path(ellipseIn: CGRect(x: x + sway - 2, y: y - 2, width: 4, height: 4)), with: .color(petals[index % petals.count]))
        }
    }

    static func winter(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double) {
        sky(&context, size, [Color(red: 0.07, green: 0.13, blue: 0.30), Color(red: 0.36, green: 0.49, blue: 0.70)])
        for index in 0..<Int(size.width / 34) {
            let tall = size.height * (0.35 + random(index + 30) * 0.3), x = Double(index) * 34 + random(index) * 18
            for level in 0..<3 {
                let top = size.height - tall + Double(level) * tall * 0.22
                let half = tall * (0.14 + Double(level) * 0.07)
                var tree = Path()
                tree.move(to: CGPoint(x: x, y: top)); tree.addLine(to: CGPoint(x: x + half, y: top + tall * 0.36))
                tree.addLine(to: CGPoint(x: x - half, y: top + tall * 0.36)); tree.closeSubpath()
                context.fill(tree, with: .color(Color(red: 0.08, green: 0.22, blue: 0.24)))
            }
        }
        var ground = Path()
        ground.move(to: CGPoint(x: 0, y: size.height))
        for x in stride(from: 0.0, through: size.width + 10, by: 10) {
            ground.addLine(to: CGPoint(x: x, y: size.height * 0.86 + sin(x / 60) * 3))
        }
        ground.addLine(to: CGPoint(x: size.width, y: size.height))
        context.fill(ground, with: .color(Color(red: 0.9, green: 0.94, blue: 1)))
        for index in 0..<Int(size.width / 11) {
            let y = (time * (10 + random(index) * 14) + random(index + 80) * 300).truncatingRemainder(dividingBy: size.height + 6) - 3
            let x = random(index + 210) * size.width + sin(time * 0.8 + Double(index)) * 6
            let radius = 0.8 + random(index + 340) * 1.3
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2)), with: .color(.white.opacity(0.9)))
        }
    }

    static func aurora(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double) {
        sky(&context, size, [Color(red: 0.02, green: 0.04, blue: 0.12), Color(red: 0.03, green: 0.12, blue: 0.20)])
        stars(&context, size, time, count: Int(size.width / 14))
        let colors = [Color(red: 0.2, green: 1, blue: 0.6), Color(red: 0.2, green: 0.7, blue: 1), Color(red: 0.7, green: 0.35, blue: 1)]
        context.addFilter(.blur(radius: 7))
        for (layer, color) in colors.enumerated() {
            let phase = time * (0.18 + Double(layer) * 0.05) + Double(layer) * 2
            var band = Path()
            for x in stride(from: 0.0, through: size.width + 12, by: 12) {
                let y = size.height * (0.3 + Double(layer) * 0.12) + sin(x / 90 + phase) * size.height * 0.16 + sin(x / 37 - phase) * 4
                if x == 0 { band.move(to: CGPoint(x: x, y: y)) } else { band.addLine(to: CGPoint(x: x, y: y)) }
            }
            context.stroke(band, with: .color(color.opacity(0.5)), lineWidth: size.height * 0.24)
        }
    }

    static func deepSpace(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double) {
        sky(&context, size, [Color(red: 0.03, green: 0.02, blue: 0.09), Color(red: 0.09, green: 0.04, blue: 0.19)])
        stars(&context, size, time, count: Int(size.width / 6))
        let planet = size.height * 0.62
        let x = (time * 1.5).truncatingRemainder(dividingBy: size.width + planet * 2) - planet
        context.fill(Path(ellipseIn: CGRect(x: x, y: size.height * 0.2, width: planet, height: planet)),
                     with: .linearGradient(Gradient(colors: [Color(red: 1, green: 0.7, blue: 0.4), Color(red: 0.45, green: 0.15, blue: 0.35)]),
                                           startPoint: CGPoint(x: x, y: 0), endPoint: CGPoint(x: x + planet, y: size.height)))
        // A shooting star every nine seconds
        let step = time.truncatingRemainder(dividingBy: 9)
        if step < 0.8 {
            let start = random(Int(time / 9)) * size.width * 0.7
            let head = CGPoint(x: start + step * 260, y: step * size.height * 0.9)
            var trail = Path()
            trail.move(to: head); trail.addLine(to: CGPoint(x: head.x - 34, y: head.y - 11))
            context.stroke(trail, with: .linearGradient(Gradient(colors: [.white, .clear]), startPoint: head,
                                                        endPoint: CGPoint(x: head.x - 34, y: head.y - 11)), lineWidth: 1.6)
        }
    }
}
