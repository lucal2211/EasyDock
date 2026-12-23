import Foundation

enum WidgetCategory: String, CaseIterable, Identifiable {
    case media, time, productivity, system, developer, fun
    var id: String { rawValue }
    var title: String {
        switch self {
        case .media: return L("Media")
        case .time: return L("Time & Weather")
        case .productivity: return L("Productivity")
        case .system: return L("System")
        case .developer: return L("Developer")
        case .fun: return L("Extras")
        }
    }
}

/// Every widget the Dock can show.
enum WidgetKind: String, Codable, CaseIterable, Identifiable {
    // Media
    case nowPlaying, miniPlayer, lyrics, equalizer, volumeMixer, soundOutput, volume, microphone
    // Time and weather
    case clock, analogClock, worldClock, date, calendar, reminders, countdown, dayProgress, yearProgress, weekNumber
    case weather, forecast, sunTimes, moon
    // Productivity
    case timer, stopwatch, focus, todos, notes, clipboard, shelf, calculator, colorPicker, screenshot, mail, downloads, water, counter
    // System
    case systemOverview, cpu, memory, disk, network, battery, deviceBatteries, uptime, ipAddress, brightness
    case keepAwake, darkMode, nightShift, wifi, desktopIcons, hiddenFiles, displayOff, screenSaver, lockScreen, ejectDisks
    // Developer
    case agents, claudeUsage, github, command, shortcut, website
    // Extras
    case dice, coin, breathe, photo

    var id: String { rawValue }

    /// An option the user can set for one tile.
    struct Field { let key: String; let title: String; let placeholder: String }

    private struct Info {
        let title: String, symbol: String, category: WidgetCategory
        var units: CGFloat = 1
        var hasPopover = false
        var fields: [Field] = []
    }

    var title: String { info.title }
    var symbol: String { info.symbol }
    var category: WidgetCategory { info.category }
    /// Length along a horizontal Dock in tiles.
    var units: CGFloat { info.units }
    var hasPopover: Bool { info.hasPopover }
    var fields: [Field] { info.fields }

    private var info: Info {
        switch self {
        case .nowPlaying: return Info(title: L("Now Playing"), symbol: "play.circle.fill", category: .media, units: 3.4, hasPopover: true)
        case .miniPlayer: return Info(title: L("Mini Player"), symbol: "opticaldisc.fill", category: .media, hasPopover: true)
        case .lyrics: return Info(title: L("Lyrics"), symbol: "quote.bubble.fill", category: .media, units: 4.4, hasPopover: true)
        case .equalizer: return Info(title: L("Equalizer"), symbol: "waveform", category: .media)
        case .volumeMixer: return Info(title: L("Volume Mixer"), symbol: "slider.vertical.3", category: .media, hasPopover: true)
        case .soundOutput: return Info(title: L("Sound Output"), symbol: "hifispeaker.fill", category: .media, hasPopover: true)
        case .volume: return Info(title: L("Volume"), symbol: "speaker.wave.2.fill", category: .media, hasPopover: true)
        case .microphone: return Info(title: L("Microphone"), symbol: "mic.fill", category: .media)

        case .clock: return Info(title: L("Clock"), symbol: "clock.fill", category: .time, units: 1.7)
        case .analogClock: return Info(title: L("Analog Clock"), symbol: "clock", category: .time)
        case .worldClock: return Info(title: L("World Clock"), symbol: "globe", category: .time, units: 1.7, hasPopover: true,
                                      fields: [Field(key: "zone", title: L("Time zone"), placeholder: "America/New_York")])
        case .date: return Info(title: L("Date"), symbol: "calendar", category: .time, hasPopover: true)
        case .calendar: return Info(title: L("Calendar & Meetings"), symbol: "calendar.day.timeline.left", category: .time, units: 3, hasPopover: true)
        case .reminders: return Info(title: L("Reminders"), symbol: "checklist", category: .time, hasPopover: true)
        case .countdown: return Info(title: L("Countdown"), symbol: "hourglass", category: .time, units: 1.7,
                                     fields: [Field(key: "title", title: L("Title"), placeholder: L("e.g. Exam")),
                                              Field(key: "date", title: L("Date"), placeholder: "2027-02-15")])
        case .dayProgress: return Info(title: L("Day Progress"), symbol: "sun.horizon.fill", category: .time)
        case .yearProgress: return Info(title: L("Year Progress"), symbol: "chart.pie.fill", category: .time)
        case .weekNumber: return Info(title: L("Week Number"), symbol: "number", category: .time)
        case .weather: return Info(title: L("Weather"), symbol: "cloud.sun.fill", category: .time, units: 1.7, hasPopover: true)
        case .forecast: return Info(title: L("Forecast"), symbol: "thermometer.sun.fill", category: .time, units: 3.4, hasPopover: true)
        case .sunTimes: return Info(title: L("Sunrise & Sunset"), symbol: "sunrise.fill", category: .time, units: 1.7)
        case .moon: return Info(title: L("Moon Phase"), symbol: "moon.stars.fill", category: .time)

        case .timer: return Info(title: L("Timer"), symbol: "timer", category: .productivity, hasPopover: true)
        case .stopwatch: return Info(title: L("Stopwatch"), symbol: "stopwatch.fill", category: .productivity, units: 1.5)
        case .focus: return Info(title: L("Focus Timer"), symbol: "brain.head.profile", category: .productivity, hasPopover: true)
        case .todos: return Info(title: L("To-Dos"), symbol: "checkmark.circle.fill", category: .productivity, hasPopover: true)
        case .notes: return Info(title: L("Quick Note"), symbol: "note.text", category: .productivity, hasPopover: true)
        case .clipboard: return Info(title: L("Clipboard"), symbol: "doc.on.clipboard.fill", category: .productivity, hasPopover: true)
        case .shelf: return Info(title: L("File Shelf"), symbol: "tray.fill", category: .productivity, hasPopover: true)
        case .calculator: return Info(title: L("Calculator"), symbol: "plus.forwardslash.minus", category: .productivity, hasPopover: true)
        case .colorPicker: return Info(title: L("Color Picker"), symbol: "eyedropper.halffull", category: .productivity)
        case .screenshot: return Info(title: L("Screenshot"), symbol: "camera.viewfinder", category: .productivity, hasPopover: true)
        case .mail: return Info(title: L("Mail"), symbol: "envelope.fill", category: .productivity)
        case .downloads: return Info(title: L("Downloads"), symbol: "arrow.down.circle.fill", category: .productivity, hasPopover: true)
        case .water: return Info(title: L("Water"), symbol: "drop.fill", category: .productivity)
        case .counter: return Info(title: L("Counter"), symbol: "plusminus.circle.fill", category: .productivity,
                                   fields: [Field(key: "title", title: L("Title"), placeholder: L("e.g. Exercises"))])

        case .systemOverview: return Info(title: L("System Overview"), symbol: "gauge.with.dots.needle.50percent", category: .system, units: 2.4, hasPopover: true)
        case .cpu: return Info(title: L("CPU"), symbol: "cpu", category: .system, hasPopover: true)
        case .memory: return Info(title: L("Memory"), symbol: "memorychip", category: .system, hasPopover: true)
        case .disk: return Info(title: L("Disk"), symbol: "internaldrive.fill", category: .system, hasPopover: true)
        case .network: return Info(title: L("Network"), symbol: "arrow.up.arrow.down", category: .system, units: 1.7, hasPopover: true)
        case .battery: return Info(title: L("Battery"), symbol: "battery.100percent", category: .system)
        case .deviceBatteries: return Info(title: L("Device Batteries"), symbol: "airpodspro", category: .system, hasPopover: true)
        case .uptime: return Info(title: L("Uptime"), symbol: "power", category: .system)
        case .ipAddress: return Info(title: L("IP Address"), symbol: "network", category: .system, units: 2)
        case .brightness: return Info(title: L("Brightness"), symbol: "sun.max.fill", category: .system, hasPopover: true)
        case .keepAwake: return Info(title: L("Keep Awake"), symbol: "cup.and.saucer.fill", category: .system)
        case .darkMode: return Info(title: L("Dark Mode"), symbol: "circle.lefthalf.filled", category: .system)
        case .nightShift: return Info(title: L("Night Shift"), symbol: "sun.horizon", category: .system)
        case .wifi: return Info(title: L("Wi-Fi"), symbol: "wifi", category: .system)
        case .desktopIcons: return Info(title: L("Desktop Icons"), symbol: "menubar.dock.rectangle", category: .system)
        case .hiddenFiles: return Info(title: L("Hidden Files"), symbol: "eye.fill", category: .system)
        case .displayOff: return Info(title: L("Display Off"), symbol: "display", category: .system)
        case .screenSaver: return Info(title: L("Screen Saver"), symbol: "sparkles.tv", category: .system)
        case .lockScreen: return Info(title: L("Lock Screen"), symbol: "lock.fill", category: .system)
        case .ejectDisks: return Info(title: L("Eject Disks"), symbol: "eject.fill", category: .system)

        case .agents: return Info(title: L("AI Agents"), symbol: "sparkle", category: .developer, units: 2.6, hasPopover: true)
        case .claudeUsage: return Info(title: L("Claude Code Usage"), symbol: "chart.bar.fill", category: .developer, units: 1.7)
        case .github: return Info(title: L("GitHub Contributions"), symbol: "square.grid.3x3.fill", category: .developer, units: 3)
        case .command: return Info(title: L("Command Output"), symbol: "terminal.fill", category: .developer, units: 2.4,
                                   fields: [Field(key: "command", title: L("Command"), placeholder: "uptime | awk '{print $3}'"),
                                            Field(key: "title", title: L("Title"), placeholder: L("optional")),
                                            Field(key: "interval", title: L("Every … seconds"), placeholder: "60")])
        case .shortcut: return Info(title: L("Run Shortcut"), symbol: "square.stack.3d.up.fill", category: .developer,
                                    fields: [Field(key: "name", title: L("Shortcut name"), placeholder: L("as in the Shortcuts app"))])
        case .website: return Info(title: L("Website Status"), symbol: "antenna.radiowaves.left.and.right", category: .developer,
                                   fields: [Field(key: "url", title: L("Address"), placeholder: "https://example.com")])

        case .dice: return Info(title: L("Dice"), symbol: "dice.fill", category: .fun)
        case .coin: return Info(title: L("Coin Flip"), symbol: "circle.circle.fill", category: .fun)
        case .breathe: return Info(title: L("Breathe"), symbol: "wind", category: .fun)
        case .photo: return Info(title: L("Photo"), symbol: "photo.fill", category: .fun, units: 1.4,
                                 fields: [Field(key: "path", title: L("Picture"), placeholder: "~/Pictures/photo.jpg")])
        }
    }
}
