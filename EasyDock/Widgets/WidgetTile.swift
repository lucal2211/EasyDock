import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The tile of a widget in the Dock. `compact` is used in a vertical Dock, where every tile is square.
struct WidgetTile: View {
    let item: DockItem
    let kind: WidgetKind
    let tile: CGFloat
    let compact: Bool
    var fill = Color.primary.opacity(0.09)

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(.primary)
            .background(RoundedRectangle(cornerRadius: tile * 0.23, style: .continuous).fill(fill))
            .clipShape(RoundedRectangle(cornerRadius: tile * 0.23, style: .continuous))
            .contentShape(Rectangle())
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .nowPlaying: if compact { MiniPlayerTile(tile: tile) } else { NowPlayingTile(tile: tile) }
        case .miniPlayer: MiniPlayerTile(tile: tile)
        case .lyrics: LyricsTile(tile: tile, compact: compact)
        case .equalizer: EqualizerTile(tile: tile)
        case .volumeMixer, .calculator, .screenshot, .displayOff, .screenSaver, .lockScreen, .ejectDisks, .soundOutput, .downloads:
            SymbolTile(tile: tile, symbol: kind.symbol, title: kind.title)
        case .volume, .brightness: LevelTile(tile: tile, isVolume: kind == .volume)
        case .microphone, .darkMode, .nightShift, .wifi, .desktopIcons, .hiddenFiles: ToggleTile(tile: tile, kind: kind)
        case .keepAwake: AwakeTile(tile: tile)

        case .clock, .worldClock: ClockTile(tile: tile, zone: item.config["zone"], compact: compact)
        case .analogClock: AnalogClockTile(tile: tile)
        case .date: DateTile(tile: tile)
        case .weekNumber:
            TimelineView(.everyMinute) { context in
                NumberTile(tile: tile, value: "\(Calendar.current.component(.weekOfYear, from: context.date))", caption: L("Week"))
            }
        case .dayProgress, .yearProgress: DateProgressTile(tile: tile, isYear: kind == .yearProgress)
        case .countdown: CountdownTile(tile: tile, config: item.config, compact: compact)
        case .calendar: CalendarTile(tile: tile, compact: compact)
        case .reminders: RemindersTile(tile: tile)
        case .weather, .forecast, .sunTimes: WeatherTile(tile: tile, kind: kind, compact: compact)
        case .moon: MoonTile(tile: tile)

        case .timer: TimerTile(tile: tile)
        case .stopwatch: StopwatchTile(tile: tile, compact: compact)
        case .focus: FocusTile(tile: tile)
        case .todos: TodosTile(tile: tile)
        case .notes: NotesTile(tile: tile)
        case .clipboard: ClipboardTile(tile: tile)
        case .shelf: ShelfTile(tile: tile)
        case .colorPicker: ColorTile(tile: tile)
        case .mail: MailTile(tile: tile)
        case .water: WaterTile(tile: tile)
        case .counter: CounterTile(tile: tile, item: item)

        case .systemOverview, .cpu, .memory, .disk, .network: StatsTile(tile: tile, kind: kind, compact: compact)
        case .battery: BatteryTile(tile: tile)
        case .deviceBatteries: DevicesTile(tile: tile)
        case .uptime:
            TimelineView(.everyMinute) { _ in
                let hours = Int(ProbeService.uptime / 3600)
                NumberTile(tile: tile, value: hours >= 48 ? "\(hours / 24)d" : "\(hours)h", caption: L("Uptime"))
            }
        case .ipAddress:
            TimelineView(.periodic(from: .now, by: 30)) { _ in
                NumberTile(tile: tile, value: ProbeService.localAddress() ?? "–", caption: L("Local IP"), scale: 0.23)
            }

        case .agents: AgentsTile(tile: tile, compact: compact)
        case .claudeUsage: UsageTile(tile: tile)
        case .github: GitHubTile(tile: tile, compact: compact)
        case .command: CommandTile(tile: tile, config: item.config)
        case .shortcut: SymbolTile(tile: tile, symbol: kind.symbol, title: item.config["name"] ?? kind.title, showsTitle: true)
        case .website: WebsiteTile(tile: tile, address: item.config["url"] ?? "")

        case .dice: RandomTile(tile: tile, isDice: true)
        case .coin: RandomTile(tile: tile, isDice: false)
        case .breathe: BreatheTile(tile: tile)
        case .photo: PhotoTile(tile: tile, path: item.config["path"] ?? "")
        }
    }
}

/// What a click on a widget does when it doesn't open a popover.
enum WidgetAction {
    static func run(_ item: DockItem) {
        guard let kind = item.widget else { return }
        let s = WidgetServices.shared
        switch kind {
        case .microphone: s.toggles.toggle(.microphone)
        case .darkMode: s.toggles.toggle(.darkMode)
        case .nightShift: s.toggles.toggle(.nightShift)
        case .wifi: s.toggles.toggle(.wifi)
        case .desktopIcons: s.toggles.toggle(.desktopIcons)
        case .hiddenFiles: s.toggles.toggle(.hiddenFiles)
        case .displayOff: s.toggles.perform(.displaySleep)
        case .screenSaver: s.toggles.perform(.screenSaver)
        case .ejectDisks:
            s.toggles.perform(.ejectAll)
            if let message = s.toggles.message { DockState.shared.toast(message, symbol: "eject.fill") }
        case .lockScreen: lockScreen()
        case .keepAwake: s.awake.isActive ? s.awake.deactivate() : s.awake.activate(minutes: nil)
        case .equalizer: s.nowPlaying.send(.togglePlayPause)
        case .clock, .analogClock: open("com.apple.clock")
        case .mail: open("com.apple.mail")
        case .stopwatch:
            if s.stopwatch.isActive { s.stopwatch.togglePause() } else { s.stopwatch.startStopwatch() }
        case .water: s.daily.addWater(1)
        case .counter: s.daily.change(item.id, by: 1)
        case .colorPicker:
            s.colors.pick { color in
                if let color { DockState.shared.toast(LF("%@ copied", color.hexString), symbol: "eyedropper.halffull") }
            }
        case .battery:
            if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") { NSWorkspace.shared.open(url) }
        case .ipAddress:
            if let address = ProbeService.localAddress() {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(address, forType: .string)
                DockState.shared.toast(LF("%@ copied", address), symbol: "network")
            }
        case .shortcut:
            guard let name = item.config["name"], !name.isEmpty else { DockState.shared.configure(item); return }
            DispatchQueue.global().async {
                let result = Shell.run(executable: "/usr/bin/shortcuts", arguments: ["run", name], timeout: 120)
                DispatchQueue.main.async {
                    DockState.shared.toast(result.status == 0 ? LF("“%@” finished", name) : LF("“%@” failed", name),
                                           symbol: result.status == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                }
            }
        case .website:
            let address = item.config["url"] ?? ""
            if let url = URL(string: address.contains("://") ? address : "https://" + address), !address.isEmpty { NSWorkspace.shared.open(url) }
            else { DockState.shared.configure(item) }
        case .github:
            let user = AppSettings.shared.githubUser
            if user.isEmpty { SettingsWindow.shared.show(.widgets) }
            else if let url = URL(string: "https://github.com/\(user)") { NSWorkspace.shared.open(url) }
        case .countdown, .command, .photo:
            if item.config.values.allSatisfy(\.isEmpty) { DockState.shared.configure(item) }
            else if kind == .photo, let path = item.config["path"] {
                NSWorkspace.shared.open(URL(fileURLWithPath: (path as NSString).expandingTildeInPath))
            }
        case .sunTimes: if AppSettings.shared.weatherCity.isEmpty { SettingsWindow.shared.show(.widgets) }
        case .dice, .coin: DockState.shared.roll += 1
        default: break
        }
    }

    static func open(_ bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    /// The same call the Lock Screen menu item makes; falls back to turning the display off.
    private static func lockScreen() {
        if let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_NOW),
           let symbol = dlsym(handle, "SACLockScreenImmediate") {
            typealias Lock = @convention(c) () -> Int32
            _ = unsafeBitCast(symbol, to: Lock.self)()
        } else {
            WidgetServices.shared.toggles.perform(.displaySleep)
        }
    }
}

// MARK: - Building blocks

struct SymbolTile: View {
    let tile: CGFloat, symbol: String, title: String
    var tint: Color = .primary
    var showsTitle = false

    var body: some View {
        VStack(spacing: tile * 0.05) {
            Image(systemName: symbol).font(.system(size: tile * (showsTitle ? 0.32 : 0.4), weight: .medium)).foregroundStyle(tint)
            if showsTitle { Text(title).font(.system(size: tile * 0.15, weight: .medium)).lineLimit(1).padding(.horizontal, 3) }
        }
    }
}

struct NumberTile: View {
    let tile: CGFloat, value: String, caption: String
    var scale: CGFloat = 0.36
    var tint: Color = .primary

    var body: some View {
        VStack(spacing: 0) {
            Text(value).font(.system(size: tile * scale, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(tint)
                .contentTransition(.numericText())
            Text(caption).font(.system(size: tile * 0.15, weight: .medium)).foregroundStyle(.secondary)
        }
        .lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, tile * 0.08)
    }
}

/// A ring that fills up, with a value in the middle.
struct RingTile: View {
    let tile: CGFloat, progress: Double
    var text = "", caption = "", symbol: String?
    var tint: Color = .accentColor

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.14), lineWidth: tile * 0.075)
            Circle().trim(from: 0, to: min(1, max(0.001, progress)))
                .stroke(tint, style: StrokeStyle(lineWidth: tile * 0.075, lineCap: .round)).rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.4), value: progress)
            VStack(spacing: -1) {
                if let symbol { Image(systemName: symbol).font(.system(size: tile * (text.isEmpty ? 0.3 : 0.16), weight: .semibold)) }
                if !text.isEmpty { Text(text).font(.system(size: tile * 0.21, weight: .semibold, design: .rounded).monospacedDigit()) }
                if !caption.isEmpty { Text(caption).font(.system(size: tile * 0.12, weight: .medium)).foregroundStyle(.secondary) }
            }
            .lineLimit(1).minimumScaleFactor(0.5).padding(tile * 0.1)
        }
        .padding(tile * 0.11)
    }
}

// MARK: - Media

struct ArtworkView: View {
    let track: NowPlayingService.Track?
    let size: CGFloat
    var radius: CGFloat?

    var body: some View {
        Group {
            if let image = track?.artwork { Image(nsImage: image).resizable().aspectRatio(contentMode: .fill) }
            else {
                ZStack {
                    Color.primary.opacity(0.12)
                    Image(systemName: "music.note").font(.system(size: size * 0.4)).foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius ?? size * 0.2, style: .continuous))
    }
}

private struct PlayerButton: View {
    let symbol: String, size: CGFloat, action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold)).contentTransition(.symbolEffect(.replace))
                .frame(width: size * 1.7, height: size * 1.9).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct NowPlayingTile: View {
    let tile: CGFloat
    @EnvironmentObject var player: NowPlayingService

    var body: some View {
        HStack(spacing: tile * 0.14) {
            ArtworkView(track: player.track, size: tile * 0.74)
            VStack(alignment: .leading, spacing: 1) {
                Text(player.track?.title ?? L("Nothing playing")).font(.system(size: tile * 0.21, weight: .semibold)).lineLimit(1)
                if let artist = player.track?.artist, !artist.isEmpty {
                    Text(artist).font(.system(size: tile * 0.17)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let track = player.track {
                HStack(spacing: 0) {
                    PlayerButton(symbol: track.isPlaying ? "pause.fill" : "play.fill", size: tile * 0.27) { player.send(.togglePlayPause) }
                    PlayerButton(symbol: "forward.fill", size: tile * 0.21) { player.send(.nextTrack) }
                }
            }
        }
        .padding(.horizontal, tile * 0.13)
        .background {
            if let accent = player.track?.accent { Color(nsColor: accent).opacity(0.22) }
        }
    }
}

struct MiniPlayerTile: View {
    let tile: CGFloat
    @EnvironmentObject var player: NowPlayingService

    var body: some View {
        ArtworkView(track: player.track, size: tile, radius: 0)
            .overlay(alignment: .bottomTrailing) {
                if player.track?.isPlaying == true {
                    EqualizerBars(isPlaying: true, tint: .white, height: tile * 0.2)
                        .padding(4).background(.black.opacity(0.5), in: Capsule()).padding(3)
                }
            }
    }
}

struct EqualizerBars: View {
    let isPlaying: Bool, tint: Color, height: CGFloat
    var count = 4

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.12, paused: !isPlaying)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: height * 0.14) {
                ForEach(0..<count, id: \.self) { index in
                    Capsule().fill(tint)
                        .frame(width: height * 0.17, height: isPlaying ? height * (0.3 + 0.7 * abs(sin(time * (4 + Double(index) * 1.3) + Double(index)))) : height * 0.25)
                }
            }
            .animation(.easeInOut(duration: 0.12), value: time)
        }
        .frame(height: height)
    }
}

struct EqualizerTile: View {
    let tile: CGFloat
    @EnvironmentObject var player: NowPlayingService
    var body: some View {
        EqualizerBars(isPlaying: player.track?.isPlaying == true,
                      tint: player.track?.accent.map { Color(nsColor: $0) } ?? .accentColor, height: tile * 0.5, count: 5)
    }
}

struct LyricsTile: View {
    let tile: CGFloat, compact: Bool
    @EnvironmentObject var player: NowPlayingService
    @EnvironmentObject var lyrics: LyricsService

    var body: some View {
        if compact {
            SymbolTile(tile: tile, symbol: "quote.bubble.fill", title: "")
        } else {
            TimelineView(.periodic(from: .now, by: 0.4)) { context in
                let line = text(at: context.date)
                Text(line).font(.system(size: tile * 0.25, weight: .semibold)).multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.65).padding(.horizontal, tile * 0.15)
                    .id(line).transition(.opacity).animation(.easeOut(duration: 0.25), value: line)
            }
        }
    }

    private func text(at date: Date) -> String {
        guard let track = player.track else { return L("Nothing playing") }
        if lyrics.lines.isEmpty { return lyrics.isLoading ? "…" : L("No synced lyrics") }
        return lyrics.line(at: track.position(at: date)) ?? "♪"
    }
}

struct LevelTile: View {
    let tile: CGFloat, isVolume: Bool
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let level = Double(isVolume ? (Volume.isMuted ? 0 : Volume.level) : Brightness.level)
            RingTile(tile: tile, progress: level, symbol: isVolume ? (level < 0.01 ? "speaker.slash.fill" : "speaker.wave.2.fill") : "sun.max.fill",
                     tint: isVolume ? .accentColor : .yellow)
        }
    }
}

// MARK: - Switches

struct ToggleTile: View {
    let tile: CGFloat, kind: WidgetKind
    @EnvironmentObject var toggles: QuickToggles

    private var toggle: QuickToggles.Toggle {
        switch kind {
        case .microphone: return .microphone
        case .nightShift: return .nightShift
        case .wifi: return .wifi
        case .desktopIcons: return .desktopIcons
        case .hiddenFiles: return .hiddenFiles
        default: return .darkMode
        }
    }

    var body: some View {
        let on = toggles.isOn(toggle)
        SymbolTile(tile: tile, symbol: toggle.symbol(on: on), title: kind.title, tint: on ? .white : .secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(on ? Color.accentColor.opacity(0.85) : .clear)
    }
}

struct AwakeTile: View {
    let tile: CGFloat
    @EnvironmentObject var awake: KeepAwakeService
    var body: some View {
        SymbolTile(tile: tile, symbol: awake.isActive ? "cup.and.saucer.fill" : "cup.and.saucer", title: "", tint: awake.isActive ? .white : .secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(awake.isActive ? Color.orange.opacity(0.85) : .clear)
    }
}

// MARK: - Time

struct ClockTile: View {
    let tile: CGFloat, zone: String?, compact: Bool

    var body: some View {
        let timeZone = zone.flatMap { TimeZone(identifier: $0) }
        TimelineView(.everyMinute) { context in
            VStack(spacing: 0) {
                Text(Self.format(context.date, timeZone, .time)).font(.system(size: tile * (compact ? 0.29 : 0.42), weight: .semibold, design: .rounded).monospacedDigit())
                Text(zone == nil ? Self.format(context.date, nil, .day) : Self.city(zone ?? "")).font(.system(size: tile * 0.17, weight: .medium)).foregroundStyle(.secondary)
            }
            .lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 4)
        }
    }

    enum Part { case time, day }
    static func format(_ date: Date, _ zone: TimeZone?, _ part: Part) -> String {
        var style = part == .time ? Date.FormatStyle.dateTime.hour().minute() : Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
        if let zone { style.timeZone = zone }
        return date.formatted(style)
    }
    static func city(_ zone: String) -> String {
        (zone.split(separator: "/").last.map(String.init) ?? zone).replacingOccurrences(of: "_", with: " ")
    }
}

struct AnalogClockTile: View {
    let tile: CGFloat
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Canvas { drawing, size in
                let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: context.date)
                let center = CGPoint(x: size.width / 2, y: size.height / 2), radius = min(size.width, size.height) / 2
                drawing.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)), with: .color(.white))
                func point(_ turn: Double, _ length: Double) -> CGPoint {
                    CGPoint(x: center.x + sin(turn * 2 * .pi) * radius * length, y: center.y - cos(turn * 2 * .pi) * radius * length)
                }
                func line(_ from: CGPoint, _ to: CGPoint, _ width: Double, _ color: Color) {
                    var path = Path()
                    path.move(to: from); path.addLine(to: to)
                    drawing.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
                }
                for mark in 0..<12 { line(point(Double(mark) / 12, 0.8), point(Double(mark) / 12, 0.9), 1.2, .gray) }
                let minute = Double(parts.minute ?? 0), second = Double(parts.second ?? 0)
                line(center, point((Double((parts.hour ?? 0) % 12) + minute / 60) / 12, 0.48), radius * 0.1, .black)
                line(center, point((minute + second / 60) / 60, 0.74), radius * 0.075, .black)
                line(center, point(second / 60, 0.8), 1, .orange)
            }
            .padding(tile * 0.07)
        }
    }
}

struct DateTile: View {
    let tile: CGFloat
    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(spacing: -tile * 0.03) {
                Text(context.date.formatted(.dateTime.weekday(.abbreviated)).uppercased()).font(.system(size: tile * 0.17, weight: .bold)).foregroundStyle(.red)
                Text(context.date.formatted(.dateTime.day())).font(.system(size: tile * 0.46, weight: .regular, design: .rounded))
            }
        }
    }
}

struct DateProgressTile: View {
    let tile: CGFloat, isYear: Bool
    var body: some View {
        TimelineView(.everyMinute) { context in
            let progress = Self.progress(isYear ? .year : .day, at: context.date)
            RingTile(tile: tile, progress: progress, text: "\(Int(progress * 100))%",
                     caption: isYear ? context.date.formatted(.dateTime.year()) : L("Today"), tint: isYear ? .purple : .orange)
        }
    }
    static func progress(_ unit: Calendar.Component, at date: Date) -> Double {
        guard let span = Calendar.current.dateInterval(of: unit, for: date) else { return 0 }
        return date.timeIntervalSince(span.start) / span.duration
    }
}

struct CountdownTile: View {
    let tile: CGFloat, config: [String: String], compact: Bool

    static func days(until text: String, from now: Date = Date()) -> Int? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy-MM-dd", "dd.MM.yyyy", "MM/dd/yyyy"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text.trimmingCharacters(in: .whitespaces)) {
                return Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: date).day
            }
        }
        return nil
    }

    var body: some View {
        TimelineView(.everyMinute) { context in
            if let days = Self.days(until: config["date"] ?? "", from: context.date) {
                NumberTile(tile: tile, value: days == 0 ? L("Today") : days == 1 ? L("1 day") : LF("%d days", days),
                           caption: config["title"].flatMap { $0.isEmpty ? nil : $0 } ?? L("Countdown"), scale: compact ? 0.24 : 0.32)
            } else {
                SymbolTile(tile: tile, symbol: "hourglass", title: L("Set a date"), showsTitle: true)
            }
        }
    }
}

struct CalendarTile: View {
    let tile: CGFloat, compact: Bool
    @EnvironmentObject var calendar: CalendarService

    var body: some View {
        TimelineView(.everyMinute) { context in
            let event = calendar.events.first { !$0.isAllDay && $0.end > context.date } ?? calendar.events.first
            if compact {
                DateTile(tile: tile)
            } else if calendar.status != .fullAccess {
                NumberTile(tile: tile, value: L("Allow Calendar Access"), caption: L("Click here"), scale: 0.2)
            } else if let event {
                HStack(spacing: tile * 0.12) {
                    Capsule().fill(Color(nsColor: event.color)).frame(width: 4, height: tile * 0.62)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(event.title).font(.system(size: tile * 0.21, weight: .semibold)).lineLimit(1)
                        Text(Self.when(event, now: context.date)).font(.system(size: tile * 0.17)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if let link = event.meetingURL {
                        Button { NSWorkspace.shared.open(link) } label: {
                            Image(systemName: "video.fill").font(.system(size: tile * 0.22)).padding(tile * 0.1).background(.green, in: Circle()).foregroundStyle(.white)
                        }
                        .buttonStyle(.plain).help(L("Join"))
                    }
                }
                .padding(.horizontal, tile * 0.16)
            } else {
                NumberTile(tile: tile, value: L("No upcoming events"), caption: context.date.formatted(.dateTime.weekday(.wide).day().month(.wide)), scale: 0.21)
            }
        }
    }

    static func when(_ event: CalendarService.Event, now: Date) -> String {
        let day = Calendar.current.isDateInToday(event.start) || event.start < now ? "" : event.start.formatted(.dateTime.weekday(.abbreviated)) + " "
        if event.isAllDay { return day + L("All day") }
        if event.start <= now { return LF("until %@", event.end.formatted(date: .omitted, time: .shortened)) }
        let minutes = Int(event.start.timeIntervalSince(now) / 60) + 1
        return minutes <= 60 ? LF("in %d min", minutes) : day + event.start.formatted(date: .omitted, time: .shortened)
    }
}

struct RemindersTile: View {
    let tile: CGFloat
    @EnvironmentObject var calendar: CalendarService
    var body: some View {
        if calendar.reminderStatus == .fullAccess {
            NumberTile(tile: tile, value: "\(calendar.reminders.count)", caption: L("Reminders"), tint: .orange)
        } else {
            SymbolTile(tile: tile, symbol: "checklist", title: "", tint: .orange)
        }
    }
}

struct WeatherTile: View {
    let tile: CGFloat, kind: WidgetKind, compact: Bool
    @EnvironmentObject var service: WeatherService

    var body: some View {
        if let weather = service.weather {
            if kind == .forecast && !compact {
                HStack(spacing: 0) {
                    ForEach(weather.days.prefix(5)) { day in
                        VStack(spacing: 1) {
                            Text(day.date.formatted(.dateTime.weekday(.narrow))).font(.system(size: tile * 0.15, weight: .semibold)).foregroundStyle(.secondary)
                            Image(systemName: day.symbol).symbolRenderingMode(.multicolor).font(.system(size: tile * 0.23)).frame(height: tile * 0.27)
                            Text("\(Int(day.high.rounded()))°").font(.system(size: tile * 0.17, weight: .medium).monospacedDigit())
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, tile * 0.08)
            } else if kind == .sunTimes {
                let rows = [("sunrise.fill", weather.sunrise), ("sunset.fill", weather.sunset)]
                VStack(alignment: .leading, spacing: tile * 0.05) {
                    ForEach(rows, id: \.0) { symbol, date in
                        HStack(spacing: tile * 0.08) {
                            if !compact { Image(systemName: symbol).symbolRenderingMode(.multicolor).frame(width: tile * 0.32) }
                            Text(date?.formatted(date: .omitted, time: .shortened) ?? "–").monospacedDigit()
                        }
                    }
                }
                .font(.system(size: tile * (compact ? 0.2 : 0.23), weight: .semibold)).lineLimit(1)
            } else if compact {
                VStack(spacing: 1) {
                    Image(systemName: weather.symbol).symbolRenderingMode(.multicolor).font(.system(size: tile * 0.32))
                    Text("\(Int(weather.temperature.rounded()))°").font(.system(size: tile * 0.25, weight: .semibold))
                }
            } else {
                HStack(spacing: tile * 0.1) {
                    Image(systemName: weather.symbol).symbolRenderingMode(.multicolor).font(.system(size: tile * 0.38))
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(Int(weather.temperature.rounded()))°").font(.system(size: tile * 0.35, weight: .semibold, design: .rounded))
                        Text(weather.place).font(.system(size: tile * 0.15)).foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 5)
            }
        } else {
            SymbolTile(tile: tile, symbol: "cloud.sun.fill", title: AppSettings.shared.weatherCity.isEmpty ? L("Set city") : "…", showsTitle: true)
        }
    }
}

struct MoonTile: View {
    let tile: CGFloat
    /// 0 = new moon, 0.5 = full moon.
    static func phase(at date: Date) -> Double {
        let days = date.timeIntervalSince1970 / 86_400 - 10_962.76 // new moon on 6 January 2000, 18:14 UTC
        let turn = days / 29.530588853
        return turn - turn.rounded(.down)
    }
    static func symbol(_ phase: Double) -> String {
        ["moonphase.new.moon", "moonphase.waxing.crescent", "moonphase.first.quarter", "moonphase.waxing.gibbous", "moonphase.full.moon",
         "moonphase.waning.gibbous", "moonphase.last.quarter", "moonphase.waning.crescent"][Int((phase * 8).rounded()) % 8]
    }
    var body: some View {
        TimelineView(.everyMinute) { context in
            Image(systemName: Self.symbol(Self.phase(at: context.date))).font(.system(size: tile * 0.55)).foregroundStyle(Color(red: 1, green: 0.93, blue: 0.75))
        }
    }
}

// MARK: - Productivity

struct TimerTile: View {
    let tile: CGFloat
    @ObservedObject private var timer = WidgetServices.shared.timer
    var body: some View {
        if timer.isActive {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                RingTile(tile: tile, progress: timer.duration > 0 ? timer.remaining(at: context.date) / timer.duration : 0,
                         text: timer.display(at: context.date), tint: .orange)
            }
        } else { SymbolTile(tile: tile, symbol: "timer", title: "", tint: .orange) }
    }
}

struct StopwatchTile: View {
    let tile: CGFloat, compact: Bool
    @ObservedObject private var stopwatch = WidgetServices.shared.stopwatch
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            NumberTile(tile: tile, value: stopwatch.isActive ? stopwatch.display(at: context.date) : "0:00",
                       caption: stopwatch.isActive && !stopwatch.isPaused ? L("Running") : L("Stopwatch"), scale: compact ? 0.26 : 0.36)
        }
    }
}

struct FocusTile: View {
    let tile: CGFloat
    @EnvironmentObject var focus: FocusService
    var body: some View {
        if focus.isActive {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                RingTile(tile: tile, progress: focus.progress(at: context.date), text: focus.display(at: context.date),
                         tint: focus.phase == .work ? .red : .green)
            }
        } else { SymbolTile(tile: tile, symbol: "brain.head.profile", title: "", tint: .red) }
    }
}

struct TodosTile: View {
    let tile: CGFloat
    @EnvironmentObject var todos: TodoStore
    var body: some View { NumberTile(tile: tile, value: "\(todos.openCount)", caption: L("To-Dos"), tint: .blue) }
}

struct NotesTile: View {
    let tile: CGFloat
    @EnvironmentObject var notes: NotesStore
    var body: some View {
        if notes.text.isEmpty { SymbolTile(tile: tile, symbol: "note.text", title: "", tint: .yellow) }
        else {
            Text(notes.text).font(.system(size: tile * 0.14)).lineLimit(5).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(tile * 0.1)
                .foregroundStyle(.black.opacity(0.8)).background(Color(red: 1, green: 0.88, blue: 0.45))
        }
    }
}

struct ClipboardTile: View {
    let tile: CGFloat
    @EnvironmentObject var clipboard: ClipboardStore
    var body: some View {
        SymbolTile(tile: tile, symbol: "doc.on.clipboard.fill", title: "").overlay(alignment: .bottomTrailing) {
            if !clipboard.items.isEmpty {
                Text("\(clipboard.items.count)").font(.system(size: tile * 0.17, weight: .bold)).foregroundStyle(.secondary).padding(tile * 0.09)
            }
        }
    }
}

struct ShelfTile: View {
    let tile: CGFloat
    @EnvironmentObject var shelf: ShelfStore
    @State private var isTargeted = false
    var body: some View {
        SymbolTile(tile: tile, symbol: shelf.items.isEmpty ? "tray" : "tray.full.fill", title: "", tint: isTargeted ? .accentColor : .primary)
            .overlay(alignment: .bottomTrailing) {
                if !shelf.items.isEmpty { Text("\(shelf.items.count)").font(.system(size: tile * 0.17, weight: .bold)).foregroundStyle(.secondary).padding(tile * 0.09) }
            }
    }
}

struct ColorTile: View {
    let tile: CGFloat
    @EnvironmentObject var colors: ColorPickerService
    var body: some View {
        let color = colors.recent.first
        SymbolTile(tile: tile, symbol: "eyedropper.halffull", title: "", tint: color.map { $0.brightnessComponent > 0.6 ? .black : .white } ?? .primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(color.map { Color(nsColor: $0) } ?? .clear)
    }
}

struct MailTile: View {
    let tile: CGFloat
    @EnvironmentObject var monitor: AppMonitor
    var body: some View {
        let count = monitor.badges.first { $0.key.hasSuffix("/Mail.app") }?.value
        NumberTile(tile: tile, value: count ?? "0", caption: L("Unread"), tint: count == nil ? .secondary : .blue)
    }
}

struct WaterTile: View {
    let tile: CGFloat
    @EnvironmentObject var daily: DailyCounters
    @EnvironmentObject var settings: AppSettings
    var body: some View {
        RingTile(tile: tile, progress: Double(daily.water) / Double(max(1, settings.waterGoal)), text: "\(daily.water)/\(settings.waterGoal)", symbol: "drop.fill", tint: .cyan)
    }
}

struct CounterTile: View {
    let tile: CGFloat, item: DockItem
    @EnvironmentObject var daily: DailyCounters
    var body: some View {
        NumberTile(tile: tile, value: "\(daily.value(item.id))", caption: item.config["title"].flatMap { $0.isEmpty ? nil : $0 } ?? L("Counter"))
    }
}

// MARK: - System

struct StatsTile: View {
    let tile: CGFloat, kind: WidgetKind, compact: Bool
    @EnvironmentObject var service: SystemStatsService

    var body: some View {
        let stats = service.stats
        let memory = stats.memoryTotal > 0 ? stats.memoryUsed / stats.memoryTotal : 0
        let disk = stats.diskTotal > 0 ? 1 - stats.diskFree / stats.diskTotal : 0
        switch kind {
        case .memory: RingTile(tile: tile, progress: memory, text: "\(Int(memory * 100))%", caption: "RAM", tint: Self.tint(memory))
        case .disk: RingTile(tile: tile, progress: disk, text: "\(Int(disk * 100))%", caption: "SSD", tint: Self.tint(disk))
        case .network:
            VStack(alignment: .leading, spacing: tile * 0.05) {
                Label(SystemStatsService.rate(stats.download), systemImage: "arrow.down")
                Label(SystemStatsService.rate(stats.upload), systemImage: "arrow.up").foregroundStyle(.secondary)
            }
            .font(.system(size: tile * (compact ? 0.13 : 0.19), weight: .medium).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 5)
        case .systemOverview where !compact:
            VStack(spacing: tile * 0.07) {
                ForEach([("CPU", stats.cpu), ("RAM", memory), ("SSD", disk)], id: \.0) { name, value in
                    HStack(spacing: tile * 0.09) {
                        Text(name).font(.system(size: tile * 0.16, weight: .semibold)).frame(width: tile * 0.4, alignment: .leading)
                        LevelBar(value: value, tint: Self.tint(value)).frame(height: 5)
                        Text("\(Int(value * 100))%").font(.system(size: tile * 0.15).monospacedDigit()).foregroundStyle(.secondary).frame(width: tile * 0.4, alignment: .trailing)
                    }
                }
            }
            .padding(.horizontal, tile * 0.14)
        default: RingTile(tile: tile, progress: stats.cpu, text: "\(Int(stats.cpu * 100))%", caption: "CPU", tint: Self.tint(stats.cpu))
        }
    }

    static func tint(_ value: Double) -> Color { value > 0.9 ? .red : value > 0.7 ? .orange : .green }
}

struct LevelBar: View {
    var value: Double
    var tint: Color = .primary
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.15))
                Capsule().fill(tint).frame(width: min(1, max(0, value)) * geometry.size.width)
            }
        }
        .frame(height: 5).animation(.easeOut(duration: 0.3), value: value)
    }
}

struct BatteryTile: View {
    let tile: CGFloat
    @EnvironmentObject var power: PowerService
    var body: some View {
        if power.hasBattery {
            RingTile(tile: tile, progress: Double(power.level) / 100, text: "\(power.level)", symbol: power.isOnAC ? "bolt.fill" : nil,
                     tint: power.level <= 20 && !power.isOnAC ? .red : .green)
        } else { SymbolTile(tile: tile, symbol: "powerplug.fill", title: "") }
    }
}

struct DevicesTile: View {
    let tile: CGFloat
    @EnvironmentObject var devices: DeviceBatteryService
    var body: some View {
        let lowest = devices.devices.compactMap { device in device.levels.map(\.percent).min().map { (device, $0) } }.min { $0.1 < $1.1 }
        if let (device, percent) = lowest {
            RingTile(tile: tile, progress: Double(percent) / 100, text: "\(percent)", symbol: device.symbol, tint: percent <= 20 ? .red : .green)
        } else { SymbolTile(tile: tile, symbol: "airpodspro", title: "", tint: .secondary) }
    }
}

// MARK: - Developer

extension AgentSession.Status {
    var color: Color {
        switch self {
        case .idle: return .secondary
        case .working: return .blue
        case .waiting: return .orange
        case .done: return .green
        case .failed: return .red
        }
    }
}

struct AgentsTile: View {
    let tile: CGFloat, compact: Bool
    @EnvironmentObject var agents: AgentService

    var body: some View {
        if let session = agents.sessions.first {
            if compact {
                SymbolTile(tile: tile, symbol: "sparkle", title: "", tint: session.status.color)
            } else {
                HStack(spacing: tile * 0.13) {
                    ZStack {
                        Circle().fill(session.status.color.opacity(0.25)).frame(width: tile * 0.5)
                        Image(systemName: session.status == .done ? "checkmark" : session.status == .waiting ? "hand.raised.fill" : "sparkle")
                            .font(.system(size: tile * 0.24, weight: .bold)).foregroundStyle(session.status.color)
                            .symbolEffect(.pulse, isActive: session.status == .working)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(session.project).font(.system(size: tile * 0.21, weight: .semibold))
                        Text(session.detail).font(.system(size: tile * 0.16)).foregroundStyle(.secondary)
                    }
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, tile * 0.14)
            }
        } else if compact { SymbolTile(tile: tile, symbol: "sparkle", title: "", tint: .secondary) }
        else { NumberTile(tile: tile, value: L("No agents running"), caption: "Claude Code · Codex", scale: 0.2) }
    }
}

struct UsageTile: View {
    let tile: CGFloat
    @EnvironmentObject var usage: UsageService
    var body: some View {
        let tokens = usage.claude?.tokens5h ?? 0
        NumberTile(tile: tile, value: tokens.formatted(.number.notation(.compactName)), caption: L("Tokens · 5 h"), scale: 0.32,
                   tint: Color(nsColor: AgentKind.claude.color))
    }
}

struct GitHubTile: View {
    let tile: CGFloat, compact: Bool
    @EnvironmentObject var github: GitHubService
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if github.days.isEmpty {
            SymbolTile(tile: tile, symbol: "square.grid.3x3.fill", title: AppSettings.shared.githubUser.isEmpty ? L("Set GitHub user") : "…", showsTitle: true)
        } else {
            Canvas { context, size in
                let cell = (size.height - 6 * 1.5) / 7
                let columns = Int((size.width + 1.5) / (cell + 1.5))
                // The last column is the current week, which may not be complete yet
                let weekday = (github.days.count - 1) % 7
                let shown = Array(github.days.suffix((columns - 1) * 7 + weekday + 1))
                for (index, day) in shown.enumerated() {
                    let rect = CGRect(x: Double(index / 7) * (cell + 1.5), y: Double(index % 7) * (cell + 1.5), width: cell, height: cell)
                    let color = day.level == 0 ? Color.primary.opacity(0.12) : Color.green.opacity(0.25 + Double(day.level) * 0.19)
                    context.fill(Path(roundedRect: rect, cornerRadius: 1.2), with: .color(color))
                }
            }
            .padding(tile * 0.11)
        }
    }
}

struct CommandTile: View {
    let tile: CGFloat, config: [String: String]
    @State private var output = ""

    var body: some View {
        let command = config["command"] ?? ""
        Group {
            if command.isEmpty { SymbolTile(tile: tile, symbol: "terminal.fill", title: L("Set a command"), showsTitle: true) }
            else {
                VStack(alignment: .leading, spacing: 1) {
                    if let title = config["title"], !title.isEmpty { Text(title).font(.system(size: tile * 0.15, weight: .semibold)).foregroundStyle(.secondary) }
                    Text(output.isEmpty ? "…" : output).font(.system(size: tile * 0.18, design: .monospaced)).lineLimit(3).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).padding(.horizontal, tile * 0.13)
            }
        }
        .task(id: config) {
            guard !command.isEmpty else { return }
            while !Task.isCancelled {
                output = await ProbeService.output(of: command)
                try? await Task.sleep(for: .seconds(max(5, Double(config["interval"] ?? "") ?? 60)))
            }
        }
    }
}

struct WebsiteTile: View {
    let tile: CGFloat, address: String
    @State private var milliseconds: Int?
    @State private var hasChecked = false

    var body: some View {
        Group {
            if address.isEmpty { SymbolTile(tile: tile, symbol: "antenna.radiowaves.left.and.right", title: L("Set address"), showsTitle: true) }
            else if !hasChecked { ProgressView().controlSize(.small) }
            else {
                let host = URL(string: address.contains("://") ? address : "https://" + address)?.host ?? address
                NumberTile(tile: tile, value: milliseconds.map { "\($0) ms" } ?? L("Down"), caption: host, scale: 0.22, tint: milliseconds == nil ? .red : .green)
            }
        }
        .task(id: address) {
            hasChecked = false
            guard !address.isEmpty else { return }
            while !Task.isCancelled {
                milliseconds = await ProbeService.check(address)
                hasChecked = true
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }
}

// MARK: - Extras

struct RandomTile: View {
    let tile: CGFloat, isDice: Bool
    @EnvironmentObject var state: DockState
    @State private var value = 1

    var body: some View {
        Group {
            if isDice { Image(systemName: "die.face.\(value).fill").font(.system(size: tile * 0.6)) }
            else { NumberTile(tile: tile, value: value % 2 == 0 ? L("Heads") : L("Tails"), caption: L("Flip"), scale: 0.24, tint: .yellow) }
        }
        .rotationEffect(.degrees(isDice ? Double(state.roll) * 360 : 0)).animation(.spring(duration: 0.5), value: state.roll)
        .onChange(of: state.roll) { value = Int.random(in: 1...6) }
    }
}

struct BreatheTile: View {
    let tile: CGFloat
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { context in
            // Four seconds in, four seconds out
            let wave = (1 - cos(context.date.timeIntervalSinceReferenceDate / 8 * 2 * .pi)) / 2
            ZStack {
                ForEach(0..<6) { index in
                    Circle().fill(Color.teal.opacity(0.35)).frame(width: tile * 0.34)
                        .offset(x: tile * 0.17 * wave).rotationEffect(.degrees(Double(index) * 60 + wave * 60))
                }
            }
            .scaleEffect(0.55 + wave * 0.55)
        }
    }
}

struct PhotoTile: View {
    let tile: CGFloat, path: String
    var body: some View {
        if let image = IconCache.shared.picture(at: path) {
            Color.clear.overlay { Image(nsImage: image).resizable().aspectRatio(contentMode: .fill) }.clipped()
        } else { SymbolTile(tile: tile, symbol: "photo.fill", title: L("Choose a picture"), showsTitle: true) }
    }
}
