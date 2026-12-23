import AppKit
import SwiftUI

/// The panel that opens above a widget.
struct WidgetPopover: View {
    let item: DockItem

    var body: some View {
        Group {
            switch item.widget {
            case .nowPlaying, .miniPlayer: PlayerPanel()
            case .lyrics: LyricsPanel()
            case .volumeMixer: MixerPanel()
            case .soundOutput: OutputPanel()
            case .volume: LevelPanel(isVolume: true)
            case .brightness: LevelPanel(isVolume: false)
            case .worldClock: WorldClockPanel()
            case .date: MonthPanel()
            case .calendar: EventsPanel()
            case .reminders: RemindersPanel()
            case .weather, .forecast: WeatherPanel()
            case .timer: TimerPanel()
            case .focus: FocusPanel()
            case .todos: TodosPanel()
            case .notes: NotesPanel()
            case .clipboard: ClipboardPanel()
            case .shelf: ShelfPanel()
            case .calculator: CalculatorPanel()
            case .screenshot: ScreenshotPanel()
            case .downloads:
                FolderPanel(root: FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0], title: L("Downloads"))
            case .deviceBatteries: DevicesPanel()
            case .agents: AgentsPanel()
            default: StatsPanel()
            }
        }
        .frame(width: 300)
    }
}

/// Title, optional button and content, the frame of every panel.
struct Panel<Content: View, Accessory: View>: View {
    let title: String, symbol: String
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(title, systemImage: symbol).font(.system(size: 13, weight: .semibold))
                Spacer()
                accessory.controlSize(.small)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension Panel where Accessory == EmptyView {
    init(title: String, symbol: String, @ViewBuilder content: () -> Content) {
        self.init(title: title, symbol: symbol, accessory: { EmptyView() }, content: content)
    }
}

private struct Hint: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
}

/// A list that grows with its rows up to a limit and scrolls beyond it.
private struct Rows<Content: View>: View {
    let count: Int, rowHeight: CGFloat
    var limit: CGFloat = 280
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView { LazyVStack(alignment: .leading, spacing: 4) { content } }
            .scrollIndicators(.never).frame(height: min(limit, CGFloat(count) * (rowHeight + 4)))
    }
}

// MARK: - Media

private struct PlayerPanel: View {
    @EnvironmentObject var player: NowPlayingService
    @EnvironmentObject var lyrics: LyricsService

    var body: some View {
        if let track = player.track {
            let accent = track.accent.map { Color(nsColor: $0) } ?? .accentColor
            VStack(spacing: 12) {
                Button { player.openPlayer() } label: {
                    ArtworkView(track: track, size: 210, radius: 16).shadow(color: accent.opacity(0.5), radius: 18, y: 6)
                }
                .buttonStyle(.plain).help(L("Open player"))
                VStack(spacing: 2) {
                    Text(track.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    Text(track.artist.isEmpty ? track.album : track.artist).foregroundStyle(.secondary).lineLimit(1)
                }
                if let duration = track.duration, duration > 0 {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let position = track.position(at: context.date)
                        VStack(spacing: 3) {
                            GeometryReader { geometry in
                                LevelBar(value: position / duration, tint: accent).frame(maxHeight: .infinity).contentShape(Rectangle())
                                    .gesture(DragGesture(minimumDistance: 0).onEnded { player.seek(to: $0.location.x / geometry.size.width * duration) })
                            }
                            .frame(height: 14)
                            HStack { Text(TimerService.format(position)); Spacer(); Text("-" + TimerService.format(max(0, duration - position))) }
                                .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
                HStack(spacing: 18) {
                    button("shuffle", 12, track.isShuffling ? accent : .secondary) { player.toggleShuffle() }
                    button("backward.fill", 17, .primary) { player.send(.previousTrack) }
                    button(track.isPlaying ? "pause.fill" : "play.fill", 26, .primary) { player.send(.togglePlayPause) }
                    button("forward.fill", 17, .primary) { player.send(.nextTrack) }
                    button(track.repeatMode == 2 ? "repeat.1" : "repeat", 12, (track.repeatMode ?? 1) > 1 ? accent : .secondary) { player.cycleRepeat() }
                }
            }
        } else {
            Panel(title: L("Now Playing"), symbol: "music.note") {
                Hint(player.isAvailable ? L("Start music, a podcast or a video and it shows up here.") : L("Now Playing is unavailable on this macOS version."))
            }
        }
    }

    private func button(_ symbol: String, _ size: CGFloat, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold)).foregroundStyle(color)
                .contentTransition(.symbolEffect(.replace)).frame(width: 32, height: 34).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct LyricsPanel: View {
    @EnvironmentObject var player: NowPlayingService
    @EnvironmentObject var lyrics: LyricsService

    var body: some View {
        Panel(title: player.track?.title ?? L("Lyrics"), symbol: "quote.bubble.fill") {
            if let track = player.track, !lyrics.lines.isEmpty {
                TimelineView(.periodic(from: .now, by: 0.4)) { context in
                    let position = track.position(at: context.date)
                    let current = lyrics.lines.lastIndex { $0.time <= position + 0.3 } ?? 0
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 9) {
                                ForEach(Array(lyrics.lines.enumerated()), id: \.offset) { index, line in
                                    Button { player.seek(to: line.time) } label: {
                                        Text(line.text.isEmpty ? "♪" : line.text).font(.system(size: 15, weight: index == current ? .bold : .medium))
                                            .opacity(index == current ? 1 : 0.4).frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .buttonStyle(.plain).id(index)
                                }
                            }
                            .padding(.vertical, 100)
                        }
                        .scrollIndicators(.never).frame(height: 300)
                        .onAppear { proxy.scrollTo(current, anchor: .center) }
                        .onChange(of: current) { withAnimation(.easeInOut(duration: 0.4)) { proxy.scrollTo(current, anchor: .center) } }
                    }
                }
            } else { Hint(player.track == nil ? L("Nothing playing") : L("No synced lyrics")) }
        }
    }
}

private struct MixerPanel: View {
    @EnvironmentObject var mixer: AppVolumeService
    var body: some View {
        Panel(title: L("Volume Mixer"), symbol: "slider.vertical.3") {
            Button(L("Reset")) { mixer.reset() }
        } content: {
            if mixer.apps.isEmpty { Hint(L("Apps that play sound show up here.")) }
            ForEach(mixer.apps) { app in
                HStack(spacing: 8) {
                    Image(nsImage: app.icon).resizable().frame(width: 24, height: 24)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(app.name).font(.system(size: 11)).lineLimit(1)
                        Slider(value: Binding(get: { mixer.volume(for: app) }, set: { mixer.setVolume($0, for: app) }), in: 0...1).controlSize(.mini)
                    }
                    Text("\(Int(mixer.volume(for: app) * 100))%").font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary).frame(width: 36, alignment: .trailing)
                }
            }
            if let error = mixer.error { Text(error).font(.system(size: 11)).foregroundStyle(.orange) }
        }
        .onAppear { mixer.start() }.onDisappear { mixer.stopIfIdle() }
    }
}

private struct OutputPanel: View {
    @State private var devices = AudioDevices.outputs()
    @State private var current = Volume.defaultOutputDevice
    var body: some View {
        Panel(title: L("Sound Output"), symbol: "hifispeaker.fill") {
            LevelSlider(isVolume: true)
            ForEach(devices) { device in
                PanelRow(symbol: device.symbol, title: device.name, isOn: device.id == current) {
                    AudioDevices.setDefaultOutput(device.id)
                    current = device.id
                }
            }
        }
    }
}

/// A clickable row with a symbol and an optional check mark.
struct PanelRow: View {
    let symbol: String, title: String
    var detail = "", isOn = false
    let action: () -> Void
    @State private var isHovering = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol).frame(width: 20).foregroundStyle(isOn ? Color.accentColor : .primary)
                Text(title).lineLimit(1)
                Spacer()
                if !detail.isEmpty { Text(detail).foregroundStyle(.secondary) }
                if isOn { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.accentColor) }
            }
            .font(.system(size: 12)).padding(.horizontal, 8).frame(height: 28)
            .background(Color.primary.opacity(isHovering ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { isHovering = $0 }
    }
}

private struct LevelSlider: View {
    let isVolume: Bool
    @State private var level: Double = 0
    var body: some View {
        HStack {
            Image(systemName: isVolume ? "speaker.fill" : "sun.min.fill")
            Slider(value: $level, in: 0...1) { _ in }
                .onChange(of: level) { if isVolume { Volume.level = Float(level) } else { Brightness.level = Float(level) } }
            Image(systemName: isVolume ? "speaker.wave.3.fill" : "sun.max.fill")
        }
        .foregroundStyle(.secondary)
        .onAppear { level = Double(isVolume ? Volume.level : Brightness.level) }
    }
}

private struct LevelPanel: View {
    let isVolume: Bool
    var body: some View {
        Panel(title: isVolume ? L("Volume") : L("Brightness"), symbol: isVolume ? "speaker.wave.2.fill" : "sun.max.fill") {
            if isVolume || Brightness.isAvailable { LevelSlider(isVolume: isVolume) }
            else { Hint(L("Only the built-in display can be dimmed.")) }
        }
    }
}

// MARK: - Time

private struct WorldClockPanel: View {
    private let zones = ["America/Los_Angeles", "America/New_York", "America/Sao_Paulo", "Europe/London", "Europe/Berlin", "Asia/Dubai",
                         "Asia/Kolkata", "Asia/Shanghai", "Asia/Tokyo", "Australia/Sydney"]
    var body: some View {
        Panel(title: L("World Clock"), symbol: "globe") {
            TimelineView(.everyMinute) { context in
                VStack(spacing: 6) {
                    ForEach(zones, id: \.self) { zone in
                        let timeZone = TimeZone(identifier: zone)
                        let hours = ((timeZone?.secondsFromGMT(for: context.date) ?? 0) - TimeZone.current.secondsFromGMT(for: context.date)) / 3600
                        HStack {
                            Text(ClockTile.city(zone))
                            Text(hours == 0 ? "" : String(format: "%+d h", hours)).foregroundStyle(.secondary)
                            Spacer()
                            Text(ClockTile.format(context.date, timeZone, .time)).fontWeight(.semibold).monospacedDigit()
                        }
                        .font(.system(size: 12))
                    }
                }
            }
        }
    }
}

struct MonthPanel: View {
    @State private var offset = 0

    var body: some View {
        let calendar = Calendar.current
        let month = calendar.date(byAdding: .month, value: offset, to: Date()) ?? Date()
        Panel(title: month.formatted(.dateTime.month(.wide).year()), symbol: "calendar") {
            HStack(spacing: 2) {
                Button { offset -= 1 } label: { Image(systemName: "chevron.left") }
                Button(L("Today")) { offset = 0 }
                Button { offset += 1 } label: { Image(systemName: "chevron.right") }
            }
            .buttonStyle(.borderless)
        } content: {
            let days = Self.days(of: month, calendar: calendar)
            let first = calendar.firstWeekday - 1
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
                // Both loops share one grid, so their IDs must not be the same
                ForEach(-7..<0, id: \.self) { index in
                    Text(calendar.veryShortStandaloneWeekdaySymbols[(first + index + 7) % 7]).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                }
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    let isToday = calendar.isDateInToday(day)
                    Text("\(calendar.component(.day, from: day))").font(.system(size: 12, weight: isToday ? .bold : .regular).monospacedDigit())
                        .foregroundStyle(isToday ? .white : .primary).opacity(calendar.isDate(day, equalTo: month, toGranularity: .month) ? 1 : 0.3)
                        .frame(width: 28, height: 26).background(isToday ? Color.red : .clear, in: Circle())
                }
            }
            EventList(limit: 3)
        }
    }

    /// Six full weeks that contain the month.
    static func days(of month: Date, calendar: Calendar) -> [Date] {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return [] }
        let lead = (calendar.component(.weekday, from: interval.start) - calendar.firstWeekday + 7) % 7
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0 - lead, to: interval.start) }
    }
}

private struct EventList: View {
    let limit: Int
    @EnvironmentObject var calendar: CalendarService
    var body: some View {
        if calendar.status != .fullAccess {
            AccessButton(title: L("Allow Calendar Access"), pane: "Privacy_Calendars", isDenied: calendar.status != .notDetermined) { calendar.requestAccess() }
        } else if calendar.events.isEmpty { Hint(L("No upcoming events")) }
        ForEach(calendar.events.prefix(limit)) { event in
            HStack(spacing: 8) {
                Capsule().fill(Color(nsColor: event.color)).frame(width: 3, height: 28)
                VStack(alignment: .leading, spacing: 0) {
                    Text(event.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Text(CalendarTile.when(event, now: Date()) + (event.location.map { " · " + $0 } ?? "")).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if let link = event.meetingURL { Button(L("Join")) { NSWorkspace.shared.open(link) }.controlSize(.small).buttonStyle(.glassProminent) }
            }
        }
    }
}

/// Asks for access, or opens System Settings when it was denied before.
private struct AccessButton: View {
    let title: String, pane: String, isDenied: Bool, request: () -> Void
    var body: some View {
        Button(title) {
            if isDenied, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(url) } else { request() }
        }
        .buttonStyle(.glass)
    }
}

/// One line of text that adds an event, a reminder or a to-do.
private struct QuickAddField: View {
    let placeholder: String, action: (String) -> String?
    @State private var text = ""
    @State private var message: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            TextField(placeholder, text: $text).textFieldStyle(.roundedBorder).onSubmit {
                guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                message = action(text)
                text = ""
            }
            if let message { Text(message).font(.system(size: 11)).foregroundStyle(.secondary) }
        }
    }
}

private struct EventsPanel: View {
    @EnvironmentObject var calendar: CalendarService
    var body: some View {
        Panel(title: L("Calendar"), symbol: "calendar") {
            Button(L("Open")) { calendar.openCalendar() }
        } content: {
            EventList(limit: 6)
            if calendar.status == .fullAccess {
                QuickAddField(placeholder: L("New event, e.g. Fri 2 pm Study group")) { text in
                    do { return try calendar.quickAdd(text, asReminder: false) } catch { return error.localizedDescription }
                }
            }
        }
    }
}

private struct RemindersPanel: View {
    @EnvironmentObject var calendar: CalendarService
    var body: some View {
        Panel(title: L("Reminders"), symbol: "checklist") {
            Button(L("Open")) { calendar.openReminders() }
        } content: {
            if calendar.reminderStatus != .fullAccess {
                AccessButton(title: L("Allow Reminders Access"), pane: "Privacy_Reminders", isDenied: calendar.reminderStatus != .notDetermined) { calendar.requestReminderAccess() }
            } else {
                if calendar.reminders.isEmpty { Hint(L("All done")) }
                ForEach(calendar.reminders) { reminder in
                    HStack(spacing: 8) {
                        Button { calendar.complete(reminder) } label: { Image(systemName: "circle").foregroundStyle(Color(nsColor: reminder.color)) }.buttonStyle(.plain)
                        Text(reminder.title).lineLimit(1)
                        Spacer()
                        if let due = reminder.due {
                            Text(due.formatted(.dateTime.day().month(.abbreviated))).foregroundStyle(due < Date() ? .red : .secondary)
                        }
                    }
                    .font(.system(size: 12))
                }
                QuickAddField(placeholder: L("New reminder, e.g. tomorrow 9 am Call")) { text in
                    do { return try calendar.quickAdd(text, asReminder: true) } catch { return error.localizedDescription }
                }
            }
        }
    }
}

private struct WeatherPanel: View {
    @EnvironmentObject var service: WeatherService
    @EnvironmentObject var settings: AppSettings
    @State private var city = ""
    var body: some View {
        Panel(title: service.weather?.place ?? L("Weather"), symbol: "cloud.sun.fill") {
            if let weather = service.weather {
                HStack(spacing: 14) {
                    Image(systemName: weather.symbol).symbolRenderingMode(.multicolor).font(.system(size: 40))
                    Text("\(Int(weather.temperature.rounded()))°").font(.system(size: 42, weight: .light, design: .rounded))
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Label("\(Int(weather.wind.rounded())) km/h", systemImage: "wind")
                        Label("\(Int(weather.humidity.rounded())) %", systemImage: "humidity.fill")
                    }
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                ForEach(weather.days) { day in
                    HStack {
                        Text(Calendar.current.isDateInToday(day.date) ? L("Today") : day.date.formatted(.dateTime.weekday(.wide))).frame(width: 96, alignment: .leading)
                        Image(systemName: day.symbol).symbolRenderingMode(.multicolor).frame(width: 26)
                        Spacer()
                        Text("\(Int(day.low.rounded()))°").foregroundStyle(.secondary)
                        Text("\(Int(day.high.rounded()))°").fontWeight(.semibold).frame(width: 34, alignment: .trailing)
                    }
                    .font(.system(size: 12).monospacedDigit())
                }
            }
            TextField(L("City"), text: $city).textFieldStyle(.roundedBorder)
                .onSubmit { settings.weatherCity = city; service.refresh() }
                .onAppear { city = settings.weatherCity }
            if let error = service.error { Hint(error) }
        }
    }
}

// MARK: - Productivity

private struct TimerPanel: View {
    @ObservedObject private var timer = WidgetServices.shared.timer
    @State private var minutes = 10.0
    var body: some View {
        Panel(title: L("Timer"), symbol: "timer") {
            if timer.isActive {
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    Text(timer.display(at: context.date)).font(.system(size: 44, weight: .semibold, design: .rounded).monospacedDigit()).frame(maxWidth: .infinity)
                }
                HStack {
                    Button(timer.isPaused ? L("Resume") : L("Pause")) { timer.togglePause() }
                    Button(L("Stop"), role: .destructive) { timer.stop() }
                }
                .buttonStyle(.glass).frame(maxWidth: .infinity)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4)) {
                    ForEach([1.0, 3, 5, 10, 15, 20, 30, 60], id: \.self) { value in
                        Button("\(Int(value))′") { timer.startTimer(minutes: value) }.buttonStyle(.glass)
                    }
                }
                HStack {
                    Slider(value: $minutes, in: 1...180, step: 1)
                    Button(LF("Start %d min", Int(minutes))) { timer.startTimer(minutes: minutes) }.controlSize(.small)
                }
            }
        }
    }
}

private struct FocusPanel: View {
    @EnvironmentObject var focus: FocusService
    @EnvironmentObject var settings: AppSettings
    var body: some View {
        Panel(title: L("Focus Timer"), symbol: "brain.head.profile") {
            if focus.isActive {
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    VStack(spacing: 6) {
                        Text(focus.display(at: context.date)).font(.system(size: 44, weight: .semibold, design: .rounded).monospacedDigit())
                        LevelBar(value: focus.progress(at: context.date), tint: focus.phase == .work ? .red : .green)
                    }
                }
                HStack {
                    Button(focus.isPaused ? L("Resume") : L("Pause")) { focus.togglePause() }
                    Button(L("Skip")) { focus.skip() }
                    Button(L("Stop"), role: .destructive) { focus.stop() }
                }
                .buttonStyle(.glass).frame(maxWidth: .infinity)
            } else {
                Stepper(LF("Focus: %d min", settings.focusWorkMinutes), value: $settings.focusWorkMinutes, in: 5...120, step: 5)
                Stepper(LF("Break: %d min", settings.focusShortBreakMinutes), value: $settings.focusShortBreakMinutes, in: 1...30)
                Button(L("Start Focus")) { focus.start() }.buttonStyle(.glassProminent)
            }
            Hint(LF("Finished today: %d", focus.completedToday))
        }
        .font(.system(size: 12))
    }
}

private struct TodosPanel: View {
    @EnvironmentObject var todos: TodoStore
    var body: some View {
        Panel(title: L("To-Dos"), symbol: "checkmark.circle.fill") {
            Button(L("Clear done")) { todos.clearDone() }
        } content: {
            QuickAddField(placeholder: L("New to-do")) { todos.add($0); return nil }
            Rows(count: todos.todos.count, rowHeight: 22) {
                ForEach(todos.todos) { todo in
                    HStack(spacing: 8) {
                        Button { withAnimation { todos.toggle(todo) } } label: {
                            Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle").foregroundStyle(todo.isDone ? .green : .secondary)
                        }
                        .buttonStyle(.plain)
                        Text(todo.text).strikethrough(todo.isDone).foregroundStyle(todo.isDone ? .secondary : .primary).lineLimit(1).help(todo.text)
                        Spacer()
                        Button { todos.remove(todo) } label: { Image(systemName: "xmark").font(.system(size: 9)) }.buttonStyle(.plain).foregroundStyle(.tertiary)
                    }
                    .font(.system(size: 12)).frame(height: 22)
                }
            }
        }
    }
}

private struct NotesPanel: View {
    @EnvironmentObject var notes: NotesStore
    var body: some View {
        Panel(title: L("Quick Note"), symbol: "note.text") {
            HStack { Button(L("Copy")) { notes.copy() }; Button(L("To Apple Notes")) { notes.sendToAppleNotes() } }
        } content: {
            TextEditor(text: $notes.text).font(.system(size: 13)).scrollContentBackground(.hidden).frame(height: 190)
                .padding(6).background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            if let message = notes.message { Hint(message) }
        }
    }
}

private struct ClipboardPanel: View {
    @EnvironmentObject var clipboard: ClipboardStore
    @State private var query = ""
    var body: some View {
        let items = clipboard.visibleItems(matching: query)
        Panel(title: L("Clipboard"), symbol: "doc.on.clipboard.fill") {
            Button(L("Clear")) { clipboard.clear() }
        } content: {
            TextField(L("Search"), text: $query).textFieldStyle(.roundedBorder)
            if items.isEmpty { Hint(L("Copy something and it shows up here. Passwords are skipped.")) }
            Rows(count: items.count, rowHeight: 34, limit: 320) {
                ForEach(items) { item in
                    HStack(spacing: 8) {
                        Button {
                            clipboard.copy(item)
                            DockState.shared.toast(L("Copied"), symbol: "doc.on.doc.fill")
                            DockState.shared.closePopover()
                        } label: {
                            HStack {
                                if case .image(let image) = item.content {
                                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: 60, maxHeight: 28)
                                } else { Text(item.preview).lineLimit(2) }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Button { clipboard.togglePin(item) } label: { Image(systemName: item.isPinned ? "pin.fill" : "pin") }
                            .buttonStyle(.plain).foregroundStyle(item.isPinned ? Color.accentColor : .secondary)
                    }
                    .font(.system(size: 11)).frame(height: 34).padding(.horizontal, 8)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
    }
}

private struct ShelfPanel: View {
    @EnvironmentObject var shelf: ShelfStore
    var body: some View {
        Panel(title: L("File Shelf"), symbol: "tray.full.fill") {
            HStack {
                Button { shelf.airDrop(shelf.items) } label: { Image(systemName: "dot.radiowaves.up.forward") }.help("AirDrop").disabled(shelf.items.isEmpty)
                Button(L("Clear")) { shelf.clear() }.disabled(shelf.items.isEmpty)
            }
        } content: {
            if shelf.items.isEmpty { Hint(L("Drop files on the tray in the Dock to park them, and drag them out wherever you need them.")) }
            else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
                        ForEach(shelf.items, id: \.self) { url in
                            FileTile(url: url, size: 44) { shelf.open(url) }
                                .contextMenu {
                                    Button(L("Quick Look")) { shelf.quickLook(url) }
                                    Button(L("Show in Finder")) { shelf.revealInFinder(url) }
                                    Button(L("Remove")) { shelf.remove(url) }
                                }
                        }
                    }
                }
                .scrollIndicators(.never).frame(height: min(260, CGFloat((shelf.items.count + 3) / 4) * 84))
            }
        }
        .dropDestination(for: URL.self) { urls, _ in shelf.add(urls); return true }
    }
}

/// A file or folder with its icon that can be opened and dragged out.
struct FileTile: View {
    let url: URL, size: CGFloat, action: () -> Void
    @State private var isHovering = false
    var body: some View {
        VStack(spacing: 3) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: size, height: size)
            Text(FileManager.default.displayName(atPath: url.path)).font(.system(size: 10)).lineLimit(2).multilineTextAlignment(.center).frame(height: 26, alignment: .top)
        }
        .padding(4).frame(maxWidth: .infinity)
        .background(Color.primary.opacity(isHovering ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .contentShape(Rectangle()).onHover { isHovering = $0 }
        .onTapGesture(perform: action)
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .help(url.lastPathComponent)
    }
}

/// The contents of a folder in the Dock; subfolders open inside the panel.
struct FolderPanel: View {
    let root: URL, title: String
    @State private var folder: URL?
    @State private var files: [URL] = []
    @State private var error: String?

    var body: some View {
        let current = folder ?? root
        Panel(title: folder == nil ? title : current.lastPathComponent, symbol: "folder.fill") {
            HStack {
                if folder != nil { Button { folder = current.deletingLastPathComponent().path == root.path ? nil : current.deletingLastPathComponent() } label: { Image(systemName: "chevron.left") } }
                Button(L("Open in Finder")) { NSWorkspace.shared.open(current); DockState.shared.closePopover() }
            }
        } content: {
            if let error { Hint(error) } else if files.isEmpty { Hint(L("This folder is empty.")) }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 6) {
                    ForEach(files, id: \.self) { url in
                        FileTile(url: url, size: 44) {
                            if (try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])).map({ $0.isDirectory == true && $0.isPackage != true }) == true { folder = url }
                            else { NSWorkspace.shared.open(url); DockState.shared.closePopover() }
                        }
                    }
                }
            }
            .scrollIndicators(.never).frame(height: min(340, CGFloat((files.count + 3) / 4) * 90))
        }
        .onAppear(perform: load).onChange(of: folder) { load() }
    }

    private func load() {
        do {
            let keys: [URLResourceKey] = [.addedToDirectoryDateKey]
            files = try FileManager.default.contentsOfDirectory(at: folder ?? root, includingPropertiesForKeys: keys, options: .skipsHiddenFiles)
                .map { ($0, (try? $0.resourceValues(forKeys: Set(keys)))?.addedToDirectoryDate ?? .distantPast) }
                .sorted { $0.1 > $1.1 }.prefix(80).map(\.0)
            error = nil
        } catch { files = []; self.error = error.localizedDescription }
    }
}

private struct CalculatorPanel: View {
    @State private var input = ""
    @FocusState private var isFocused: Bool
    var body: some View {
        let result = Calculator.evaluate(input).map(Calculator.format)
        Panel(title: L("Calculator"), symbol: "plus.forwardslash.minus") {
            TextField(L("e.g. 12*7.5 or 5 km in m"), text: $input).textFieldStyle(.roundedBorder).focused($isFocused).onSubmit(copy)
            HStack {
                Text(result ?? "–").font(.system(size: 26, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.5).textSelection(.enabled)
                Spacer()
                Button(L("Copy"), action: copy).disabled(result == nil).controlSize(.small)
            }
        }
        .onAppear { isFocused = true }
    }
    private func copy() {
        guard let result = Calculator.evaluate(input).map(Calculator.format) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(result, forType: .string)
        DockState.shared.toast(LF("%@ copied", result), symbol: "equal.circle.fill")
    }
}

private struct ScreenshotPanel: View {
    var body: some View {
        Panel(title: L("Screenshot"), symbol: "camera.viewfinder") {
            PanelRow(symbol: "rectangle.dashed", title: L("Area to clipboard")) { capture(["-i", "-c"]) }
            PanelRow(symbol: "macwindow", title: L("Window to clipboard")) { capture(["-i", "-w", "-c"]) }
            PanelRow(symbol: "display", title: L("Whole screen to clipboard")) { capture(["-c"]) }
            PanelRow(symbol: "record.circle", title: L("More options and recording")) { capture(["-i", "-U"]) }
        }
    }
    private func capture(_ arguments: [String]) {
        DockState.shared.closePopover()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = arguments
            try? process.run()
        }
    }
}

// MARK: - System

private struct StatsPanel: View {
    @EnvironmentObject var service: SystemStatsService
    var body: some View {
        let stats = service.stats
        Panel(title: L("System Overview"), symbol: "gauge.with.dots.needle.50percent") {
            Button(L("Activity Monitor")) { WidgetAction.open("com.apple.ActivityMonitor") }
        } content: {
            row(L("CPU"), "\(Int(stats.cpu * 100)) %", stats.cpu)
            row(L("Memory"), "\(SystemStatsService.bytes(stats.memoryUsed)) / \(SystemStatsService.bytes(stats.memoryTotal))",
                stats.memoryTotal > 0 ? stats.memoryUsed / stats.memoryTotal : 0)
            row(L("Disk"), LF("%@ free", SystemStatsService.bytes(stats.diskFree)), stats.diskTotal > 0 ? 1 - stats.diskFree / stats.diskTotal : 0)
            HStack {
                Label(SystemStatsService.rate(stats.download), systemImage: "arrow.down")
                Spacer()
                Label(SystemStatsService.rate(stats.upload), systemImage: "arrow.up")
            }
            .font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary)
        }
    }
    private func row(_ name: String, _ value: String, _ level: Double) -> some View {
        VStack(spacing: 4) {
            HStack { Text(name).fontWeight(.medium); Spacer(); Text(value).foregroundStyle(.secondary).monospacedDigit() }.font(.system(size: 12))
            LevelBar(value: level, tint: StatsTile.tint(level))
        }
    }
}

private struct DevicesPanel: View {
    @EnvironmentObject var devices: DeviceBatteryService
    var body: some View {
        Panel(title: L("Device Batteries"), symbol: "airpodspro") {
            if devices.devices.isEmpty { Hint(devices.isLoading ? L("Searching …") : L("No Bluetooth devices with a battery are connected.")) }
            ForEach(devices.devices) { device in
                HStack {
                    Image(systemName: device.symbol).frame(width: 22)
                    Text(device.name).lineLimit(1)
                    Spacer()
                    Text(device.levels.map { ($0.label.isEmpty ? "" : $0.label + " ") + "\($0.percent)%" }.joined(separator: "  ")).foregroundStyle(.secondary).monospacedDigit()
                }
                .font(.system(size: 12))
            }
        }
    }
}

// MARK: - Agents

private struct AgentsPanel: View {
    @EnvironmentObject var agents: AgentService
    var body: some View {
        Panel(title: L("AI Agents"), symbol: "sparkle") {
            if agents.sessions.isEmpty { Hint(L("Claude Code and Codex sessions show up here while they run.")) }
            ForEach(agents.sessions) { session in
                HStack(spacing: 9) {
                    Circle().fill(session.status.color).frame(width: 9, height: 9)
                    Button { agents.focus(session); DockState.shared.closePopover() } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(session.project).font(.system(size: 12, weight: .semibold))
                            Text("\(session.kind.title) · \(session.detail)").font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Text(session.updated, style: .relative).font(.system(size: 10)).foregroundStyle(.tertiary).lineLimit(1).frame(width: 70, alignment: .trailing)
                    Button { agents.dismiss(session) } label: { Image(systemName: "xmark").font(.system(size: 9)) }.buttonStyle(.plain).foregroundStyle(.tertiary)
                }
            }
            if agents.sessions.isEmpty { Button(L("Set up in Settings")) { SettingsWindow.shared.show(.agents) }.buttonStyle(.glass) }
        }
    }
}

/// The options of a single tile (time zone, command, address …).
struct ConfigurePanel: View {
    @State var item: DockItem
    var body: some View {
        Panel(title: item.widget?.title ?? item.title, symbol: item.widget?.symbol ?? "slider.horizontal.3") {
            ForEach(item.widget?.fields ?? [], id: \.key) { field in
                VStack(alignment: .leading, spacing: 3) {
                    Text(field.title).font(.system(size: 11)).foregroundStyle(.secondary)
                    TextField(field.placeholder, text: Binding(get: { item.config[field.key] ?? "" }, set: { item.config[field.key] = $0 }))
                        .textFieldStyle(.roundedBorder).onSubmit(save)
                }
            }
            Button(L("Save"), action: save).buttonStyle(.glassProminent).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(width: 280)
    }
    private func save() {
        DockStore.shared.update(item)
        DockState.shared.closePopover()
    }
}

/// Small pictures of an app's windows; a click brings the window to the front.
struct WindowsPanel: View {
    let app: NSRunningApplication
    @State private var windows: [WindowPreview] = []
    var body: some View {
        HStack(spacing: 10) {
            ForEach(windows) { window in
                Button { window.focus(); DockState.shared.closePopover() } label: {
                    VStack(spacing: 5) {
                        Image(nsImage: window.image).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: 190, maxHeight: 120)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        Text(window.title).font(.system(size: 11)).lineLimit(1).frame(maxWidth: 180)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .fixedSize()
        .task { windows = await WindowPreview.load(for: app) }
    }
}
