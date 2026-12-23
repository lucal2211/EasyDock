import AppKit
import Combine
import SwiftUI

/// Owns the services behind the widgets and only runs those the visible workspace needs.
final class WidgetServices {
    static let shared = WidgetServices()

    let nowPlaying = NowPlayingService()
    let lyrics = LyricsService()
    let mixer = AppVolumeService()
    let stats = SystemStatsService()
    let weather = WeatherService()
    let calendar = CalendarService()
    let timer = TimerService()
    let stopwatch = TimerService()
    let focus = FocusService()
    let todos = TodoStore()
    let notes = NotesStore()
    let clipboard = ClipboardStore()
    let shelf = ShelfStore()
    let colors = ColorPickerService()
    let power = PowerService()
    let devices = DeviceBatteryService()
    let awake = KeepAwakeService()
    let toggles = QuickToggles()
    let agents = AgentService()
    let usage = UsageService()
    let github = GitHubService()
    let probe = ProbeService()
    let daily = DailyCounters()

    private var lyricsObserver: AnyCancellable?
    private var powerStarted = false
    private var toggleTimer: Timer?

    private init() {
        lyricsObserver = nowPlaying.$track.receive(on: DispatchQueue.main).sink { [weak self] track in
            guard let self, self.wantsLyrics else { return }
            self.lyrics.update(for: track)
        }
        agents.start()
    }

    private var wantsLyrics = false

    func update(used: Set<WidgetKind>) {
        func uses(_ kinds: WidgetKind...) -> Bool { !used.isDisjoint(with: kinds) }

        if uses(.nowPlaying, .miniPlayer, .lyrics, .equalizer) { nowPlaying.start() } else { nowPlaying.stop() }
        wantsLyrics = uses(.lyrics, .nowPlaying)
        if wantsLyrics { lyrics.update(for: nowPlaying.track) }
        if uses(.systemOverview, .cpu, .memory, .disk, .network) { stats.start() } else { stats.stop() }
        if uses(.weather, .forecast, .sunTimes) { weather.start() }
        if uses(.calendar, .date) { calendar.start() }
        if uses(.reminders) { calendar.start(); calendar.startReminders() }
        if uses(.clipboard) { clipboard.start() } else { clipboard.stop() }
        if uses(.battery), !powerStarted { powerStarted = true; power.start() }
        if uses(.deviceBatteries) { devices.start() } else { devices.stop() }
        if uses(.claudeUsage) { usage.start() }
        if uses(.github) { github.start() }

        toggleTimer?.invalidate()
        toggleTimer = nil
        if uses(.microphone, .darkMode, .nightShift, .wifi, .desktopIcons, .hiddenFiles) {
            toggles.refresh()
            toggleTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.toggles.refresh() }
        }
    }
}

extension View {
    /// Everything widgets, tiles and popovers read from the environment.
    func dockEnvironment() -> some View {
        let s = WidgetServices.shared
        return self
            .environmentObject(AppSettings.shared).environmentObject(DockStore.shared)
            .environmentObject(AppMonitor.shared).environmentObject(DockState.shared)
            .environmentObject(s.nowPlaying).environmentObject(s.lyrics).environmentObject(s.mixer)
            .environmentObject(s.stats).environmentObject(s.weather).environmentObject(s.calendar)
            .environmentObject(s.focus).environmentObject(s.todos).environmentObject(s.notes)
            .environmentObject(s.clipboard).environmentObject(s.shelf).environmentObject(s.colors)
            .environmentObject(s.power).environmentObject(s.devices).environmentObject(s.awake)
            .environmentObject(s.toggles).environmentObject(s.agents).environmentObject(s.usage)
            .environmentObject(s.github).environmentObject(s.daily)
    }
}

/// Contributions of the last weeks from the public GitHub profile page (no token needed).
final class GitHubService: ObservableObject {
    @Published private(set) var days: [GitHubParser.Day] = []
    private var timer: Timer?
    private var loadedUser = ""

    func start() {
        if AppSettings.shared.githubUser != loadedUser { refresh() }
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func refresh() {
        let user = AppSettings.shared.githubUser.trimmingCharacters(in: .whitespaces)
        loadedUser = AppSettings.shared.githubUser
        guard !user.isEmpty, let name = user.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(["-"])),
              let url = URL(string: "https://github.com/users/\(name)/contributions") else {
            days = []
            return
        }
        Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url) else { return }
            let parsed = GitHubParser.parse(String(decoding: data, as: UTF8.self))
            await self?.apply(parsed)
        }
    }

    @MainActor private func apply(_ days: [GitHubParser.Day]) { self.days = days }
}

/// Runs the commands and website checks of single tiles.
final class ProbeService {
    static func output(of command: String) async -> String {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let result = Shell.run(command: command, timeout: 20)
                let text = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: text.isEmpty ? result.error : text)
            }
        }
    }

    /// Response time in milliseconds, or nil if the site doesn't answer properly.
    static func check(_ address: String) async -> Int? {
        guard let url = URL(string: address.contains("://") ? address : "https://" + address) else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpMethod = "HEAD"
        let start = Date()
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let status = (response as? HTTPURLResponse)?.statusCode, status < 500 else { return nil }
        return Int(Date().timeIntervalSince(start) * 1000)
    }

    /// Seconds since the Mac was started, time asleep included.
    static var uptime: TimeInterval {
        var boot = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &boot, &size, nil, 0) == 0 else { return ProcessInfo.processInfo.systemUptime }
        return Date().timeIntervalSince1970 - Double(boot.tv_sec)
    }

    /// The first private IPv4 address of a network interface.
    static func localAddress() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var pointer = list
        while let current = pointer {
            defer { pointer = current.pointee.ifa_next }
            guard let address = current.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  String(cString: current.pointee.ifa_name).hasPrefix("en") else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                return String(cString: host)
            }
        }
        return nil
    }
}

/// Water glasses (start at zero every day) and simple counters.
final class DailyCounters: ObservableObject {
    @Published private var values: [String: Int]
    private let defaults = UserDefaults.standard

    init() { values = defaults.dictionary(forKey: "counters") as? [String: Int] ?? [:] }

    private var waterKey: String { "water-" + Date().formatted(.iso8601.year().month().day()) }

    var water: Int { values[waterKey] ?? 0 }
    func value(_ id: UUID) -> Int { values[id.uuidString] ?? 0 }

    func addWater(_ change: Int) {
        let count = max(0, water + change)
        values = values.filter { !$0.key.hasPrefix("water-") }
        values[waterKey] = count
        save()
    }

    func change(_ id: UUID, by change: Int) {
        values[id.uuidString] = value(id) + change
        save()
    }

    func reset(_ id: UUID) {
        values[id.uuidString] = 0
        save()
    }

    private func save() { defaults.set(values, forKey: "counters") }
}
