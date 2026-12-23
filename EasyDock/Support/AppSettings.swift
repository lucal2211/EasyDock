import SwiftUI
import Combine

enum DockEdge: String, CaseIterable, Identifiable, Codable {
    case bottom, left, right
    var id: String { rawValue }
    var isVertical: Bool { self != .bottom }
    var title: String {
        switch self {
        case .bottom: return L("Bottom")
        case .left: return L("Left")
        case .right: return L("Right")
        }
    }
}

/// When the Dock gets out of the way.
enum HideMode: String, CaseIterable, Identifiable, Codable {
    case never, covered, always
    var id: String { rawValue }
    var title: String {
        switch self {
        case .never: return L("Never")
        case .covered: return L("When a window covers it")
        case .always: return L("Always")
        }
    }
}

enum DisplayChoice: String, CaseIterable, Identifiable, Codable {
    case main, builtIn, pointer
    var id: String { rawValue }
    var title: String {
        switch self {
        case .main: return L("Main display")
        case .builtIn: return L("Built-in display")
        case .pointer: return L("Display with the pointer")
        }
    }
}

/// How app icons are drawn.
enum IconStyle: String, CaseIterable, Identifiable, Codable {
    case original, mono, tinted, faded
    var id: String { rawValue }
    var title: String {
        switch self {
        case .original: return L("Original")
        case .mono: return L("Monochrome")
        case .tinted: return L("Tinted")
        case .faded: return L("Soft")
        }
    }
}

/// A setting that is saved in the user defaults and tells SwiftUI when it changes.
@propertyWrapper
struct Stored<Value: Codable> {
    private let key: String
    private var value: Value

    init(wrappedValue: Value, _ key: String) {
        self.key = key
        let defaults = UserDefaults.standard
        if let saved = defaults.object(forKey: key) as? Value {
            value = saved
        } else if let data = defaults.data(forKey: key), let decoded = try? JSONDecoder().decode(Value.self, from: data) {
            value = decoded
        } else {
            value = wrappedValue
        }
    }

    @available(*, unavailable, message: "Only for properties of ObservableObjects")
    var wrappedValue: Value {
        get { fatalError() }
        set { fatalError() }
    }

    static subscript<Owner: ObservableObject>(
        _enclosingInstance owner: Owner,
        wrapped wrapped: ReferenceWritableKeyPath<Owner, Value>,
        storage storage: ReferenceWritableKeyPath<Owner, Stored>
    ) -> Value where Owner.ObjectWillChangePublisher == ObservableObjectPublisher {
        get { owner[keyPath: storage].value }
        set {
            owner.objectWillChange.send()
            owner[keyPath: storage].value = newValue
            let defaults = UserDefaults.standard, key = owner[keyPath: storage].key
            if newValue is String || newValue is Bool || newValue is Int || newValue is Double || newValue is [String] {
                defaults.set(newValue, forKey: key)
            } else if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: key)
            }
        }
    }
}

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    // Dock
    @Stored("dockEdge") var edge = DockEdge.bottom
    @Stored("tileSize") var tileSize = 56.0
    @Stored("tileSpacing") var tileSpacing = 4.0
    @Stored("magnification") var magnification = true
    @Stored("magnifiedScale") var magnifiedScale = 1.5
    @Stored("hideMode") var hideMode = HideMode.never
    /// Shortens maximized windows so they end at the Dock.
    @Stored("fitWindows") var fitWindows = true
    @Stored("displayChoice") var displayChoice = DisplayChoice.main
    @Stored("showLabels") var showLabels = true
    @Stored("replaceSystemDock") var replaceSystemDock = false
    @Stored("showStatusItem") var showStatusItem = false

    // Apps
    @Stored("showRunningApps") var showRunningApps = true
    @Stored("showIndicators") var showIndicators = true
    @Stored("showBadges") var showBadges = true
    @Stored("bounceIcons") var bounceIcons = true
    @Stored("hideOnSecondClick") var hideOnSecondClick = false
    @Stored("windowPreviews") var windowPreviews = true

    // Look
    @Stored("theme") var theme = DockTheme.glass
    @Stored("iconStyle") var iconStyle = IconStyle.original
    @Stored("accentHex") var accentHex = "#5AA9FF"
    @Stored("glassTint") var glassTint = 0.0
    @Stored("cornerRadius") var cornerRadius = 0.36
    @Stored("animateThemes") var animateThemes = true

    // Workspaces
    @Stored("workspaceHotKeys") var workspaceHotKeys = true
    @Stored("scrollSwitchesWorkspace") var scrollSwitchesWorkspace = true

    // Widgets and shared services
    @Stored("weatherCity") var weatherCity = ""
    @Stored("githubUser") var githubUser = ""
    @Stored("waterGoal") var waterGoal = 8
    @Stored("nowPlayingEnabled") var nowPlayingEnabled = true
    @Stored("lyricsEnabled") var lyricsEnabled = true
    @Stored("clipboardLimit") var clipboardLimit = 30
    @Stored("clipboardSkipSecrets") var clipboardSkipSecrets = true
    @Published var hiddenCalendars: [String] { didSet { UserDefaults.standard.set(hiddenCalendars, forKey: "hiddenCalendars") } }
    @Published var deadlinesCalendar = ""
    @Stored("focusWorkMinutes") var focusWorkMinutes = 25
    @Stored("focusShortBreakMinutes") var focusShortBreakMinutes = 5
    @Stored("focusLongBreakMinutes") var focusLongBreakMinutes = 15
    @Stored("focusSessionsBeforeLongBreak") var focusSessionsBeforeLongBreak = 4
    @Stored("focusAutoContinue") var focusAutoContinue = true
    @Stored("focusShortcutOn") var focusShortcutOn = ""
    @Stored("focusShortcutOff") var focusShortcutOff = ""

    // Agents and updates
    @Stored("agentAlerts") var agentAlerts = true
    @Stored("agentSound") var agentSound = true
    @Stored("checkForUpdates") var checkForUpdates = true

    var accent: Color { Color(nsColor: NSColor(hex: accentHex) ?? .controlAccentColor) }

    private init() {
        hiddenCalendars = UserDefaults.standard.stringArray(forKey: "hiddenCalendars") ?? []
    }
}
