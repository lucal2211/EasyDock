import AppKit
import Combine
import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, appearance, apps, workspaces, widgets, agents, permissions, about
    var id: String { rawValue }
    var title: String {
        switch self {
        case .general: return L("General")
        case .appearance: return L("Appearance")
        case .apps: return L("Apps & Windows")
        case .workspaces: return L("Workspaces")
        case .widgets: return L("Widgets")
        case .agents: return L("AI Agents")
        case .permissions: return L("Permissions")
        case .about: return L("About")
        }
    }
    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .appearance: return "paintbrush.fill"
        case .apps: return "macwindow.on.rectangle"
        case .workspaces: return "square.stack.3d.up.fill"
        case .widgets: return "square.grid.2x2.fill"
        case .agents: return "sparkle"
        case .permissions: return "hand.raised.fill"
        case .about: return "info.circle.fill"
        }
    }
    var color: Color {
        switch self {
        case .general: return .gray
        case .appearance: return .pink
        case .apps: return .blue
        case .workspaces: return .indigo
        case .widgets: return .orange
        case .agents: return Color(nsColor: AgentKind.claude.color)
        case .permissions: return .green
        case .about: return .teal
        }
    }
}

final class SettingsWindow: ObservableObject {
    static let shared = SettingsWindow()
    @Published var pane = SettingsPane.general
    private var window: NSWindow?

    func show(_ pane: SettingsPane? = nil) {
        DockState.shared.closePopover()
        if let pane { self.pane = pane }
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: 560),
                                  styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
            window.title = L("EasyDock Settings")
            window.isReleasedWhenClosed = false
            window.titlebarAppearsTransparent = true
            window.contentMinSize = NSSize(width: 700, height: 460)
            let updater = (NSApp.delegate as? AppDelegate)?.updater ?? Updater(repository: "lucal2211/EasyDock")
            window.contentView = NSHostingView(rootView: SettingsView().dockEnvironment().environmentObject(self).environmentObject(updater))
            // SwiftUI resizes the window after it is shown, so centre it by hand on the display with the pointer
            let mouse = NSEvent.mouseLocation
            if let screen = (NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main)?.visibleFrame {
                window.setFrame(NSRect(x: screen.midX - 410, y: screen.midY - 300, width: 820, height: 600), display: false)
            }
            self.window = window
        }
        // EasyDock runs in the background, where the polite activate() is often ignored
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }
}

struct SettingsView: View {
    @EnvironmentObject var window: SettingsWindow

    var body: some View {
        NavigationSplitView {
            List(SettingsPane.allCases, selection: Binding(get: { window.pane }, set: { if let pane = $0 { window.pane = pane } })) { pane in
                Label {
                    Text(pane.title)
                } icon: {
                    Image(systemName: pane.symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 22, height: 22).background(pane.color.gradient, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .tag(pane)
            }
            .navigationSplitViewColumnWidth(200)
        } detail: {
            Group {
                switch window.pane {
                case .general: GeneralPane()
                case .appearance: AppearancePane()
                case .apps: AppsPane()
                case .workspaces: WorkspacesPane()
                case .widgets: WidgetsPane()
                case .agents: AgentsPane()
                case .permissions: PermissionsPane()
                case .about: AboutPane()
                }
            }
            .formStyle(.grouped).navigationTitle(window.pane.title)
        }
    }
}

private struct Footnote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
}

/// A slider with its value next to it.
private struct ValueSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step = 1.0
    var text: (Double) -> String = { "\(Int($0)) pt" }
    var body: some View {
        LabeledContent(title) {
            HStack {
                Slider(value: Binding(get: { value }, set: { value = ($0 / step).rounded() * step }), in: range)
                Text(text(value)).monospacedDigit().foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
            }
            .frame(width: 280)
        }
    }
}

private struct GeneralPane: View {
    @EnvironmentObject var settings: AppSettings
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var language = AppLanguage.current

    var body: some View {
        Form {
            Section {
                Toggle(L("Replace the macOS Dock"), isOn: $settings.replaceSystemDock)
                Toggle(L("Open at login"), isOn: $launchAtLogin).onChange(of: launchAtLogin) { LoginItem.isEnabled = launchAtLogin }
            } footer: {
                Footnote(L("Hides the macOS Dock while EasyDock runs. Your own Dock settings come back when you turn this off or quit EasyDock."))
            }
            Section(L("Position")) {
                Picker(L("Screen edge"), selection: $settings.edge) { ForEach(DockEdge.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                Picker(L("Display"), selection: $settings.displayChoice) { ForEach(DisplayChoice.allCases) { Text($0.title).tag($0) } }
            }
            Section {
                Picker(L("Hide automatically"), selection: $settings.hideMode) { ForEach(HideMode.allCases) { Text($0.title).tag($0) } }
                if settings.hideMode == .never {
                    Toggle(L("Keep windows clear of the Dock"), isOn: $settings.fitWindows)
                    if settings.fitWindows, !AXIsProcessTrusted() {
                        LabeledContent(L("Needs Accessibility access")) {
                            Button(L("Allow…")) {
                                _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
                                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
                            }
                        }
                    }
                }
            } footer: { Footnote(L("Move the pointer to the screen edge to bring it back. In full screen apps it is always hidden.")) }
            Section {
                Toggle(L("Icon in the menu bar"), isOn: $settings.showStatusItem)
                Picker(L("Language"), selection: $language) { ForEach(AppLanguage.allCases) { Text($0.title).tag($0) } }
                    .onChange(of: language) { AppLanguage.current = language }
                if language != AppLanguage.launched { Button(L("Relaunch to apply")) { AppDelegate.relaunch() } }
            }
            Section { Button(L("Quit EasyDock")) { NSApp.terminate(nil) } }
        }
    }
}

extension AppLanguage {
    /// The language this run started with.
    static let launched = AppLanguage.current
}

private struct AppearancePane: View {
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        Form {
            Section(L("Themes")) { ThemeGrid(themes: DockTheme.still, selection: $settings.theme) }
            Section(L("Animated Themes")) {
                ThemeGrid(themes: DockTheme.animated, selection: $settings.theme)
                Toggle(L("Animate"), isOn: $settings.animateThemes)
            }
            Section(L("Icons")) {
                Picker(L("Style"), selection: $settings.iconStyle) { ForEach(IconStyle.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                ColorPicker(L("Accent color"), selection: Binding(get: { settings.accent }, set: { settings.accentHex = NSColor($0).hexString }), supportsOpacity: false)
                Footnote(L("Right-click an icon in the Dock to give it a picture of your own."))
            }
            Section(L("Size")) {
                ValueSlider(title: L("Icon size"), value: $settings.tileSize, range: 32...96)
                ValueSlider(title: L("Spacing"), value: $settings.tileSpacing, range: 0...16)
                ValueSlider(title: L("Roundness"), value: $settings.cornerRadius, range: 0.1...0.5, step: 0.02) { "\(Int($0 * 200)) %" }
                ValueSlider(title: L("Glass tint"), value: $settings.glassTint, range: 0...0.8, step: 0.05) { "\(Int($0 * 100)) %" }
                Toggle(L("Magnify under the pointer"), isOn: $settings.magnification)
                if settings.magnification { ValueSlider(title: L("Magnification"), value: $settings.magnifiedScale, range: 1.1...2.2, step: 0.05) { "\(Int($0 * 100)) %" } }
                Toggle(L("Show names"), isOn: $settings.showLabels)
            }
        }
    }
}

private struct ThemeGrid: View {
    let themes: [DockTheme]
    @Binding var selection: DockTheme
    @EnvironmentObject var settings: AppSettings
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 12)], spacing: 12) {
            ForEach(themes) { theme in
                Button { selection = theme } label: {
                    VStack(spacing: 5) {
                        ZStack {
                            LinearGradient(colors: [.indigo.opacity(0.7), .cyan.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            DockBackground(theme: theme, radius: 11, accent: settings.accent, isMoving: selection == theme && settings.animateThemes).frame(height: 38).padding(.horizontal, 8)
                            HStack(spacing: 5) {
                                ForEach(0..<4, id: \.self) { index in
                                    RoundedRectangle(cornerRadius: 5, style: .continuous).fill([Color.blue, .green, .orange, .pink][index].gradient).frame(width: 17, height: 17)
                                        .padding(theme == .cards ? 3 : 0).background(theme == .cards ? AnyShapeStyle(.thinMaterial) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                }
                            }
                        }
                        .frame(height: 58).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(selection == theme ? Color.accentColor : .clear, lineWidth: 3))
                        Text(theme.title).font(.caption).lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct AppsPane: View {
    @EnvironmentObject var settings: AppSettings
    var body: some View {
        Form {
            Section {
                Toggle(L("Show running apps that aren't pinned"), isOn: $settings.showRunningApps)
                Toggle(L("Mark running apps"), isOn: $settings.showIndicators)
                Toggle(L("Bounce while an app starts"), isOn: $settings.bounceIcons)
                Toggle(L("Click the active app to hide it"), isOn: $settings.hideOnSecondClick)
            }
            Section {
                Toggle(L("Badges"), isOn: $settings.showBadges)
                Toggle(L("Window previews"), isOn: $settings.windowPreviews)
            } footer: { Footnote(L("Badges need Accessibility access, window previews need Screen Recording access (see Permissions).")) }
            Section(L("Clicks")) {
                LabeledContent(L("⌘ click"), value: L("Show in Finder"))
                LabeledContent(L("⌥ click"), value: L("Open and hide all others"))
                LabeledContent(L("Right-click"), value: L("Windows, quit, options and adding tiles"))
                LabeledContent(L("Drag a file onto an app"), value: L("Open it with that app"))
            }
        }
    }
}

private struct WorkspacesPane: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var store: DockStore
    private let symbols = ["dock.rectangle", "briefcase.fill", "graduationcap.fill", "music.note", "paintpalette.fill", "gamecontroller.fill", "house.fill",
                           "theatermasks.fill", "chevron.left.forwardslash.chevron.right", "flame.fill", "book.fill", "star.fill", "square.grid.2x2"]

    var body: some View {
        Form {
            Section {
                ForEach($store.workspaces) { $workspace in
                    HStack {
                        Menu {
                            ForEach(symbols, id: \.self) { symbol in Button { workspace.symbol = symbol } label: { Image(systemName: symbol) } }
                        } label: { Image(systemName: workspace.symbol) }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 28)
                        TextField("", text: $workspace.name).labelsHidden().textFieldStyle(.plain)
                        Spacer()
                        Picker("", selection: $workspace.theme) {
                            Text(L("General theme")).tag(DockTheme?.none)
                            ForEach(DockTheme.allCases) { Text($0.title).tag(DockTheme?.some($0)) }
                        }
                        .labelsHidden().fixedSize()
                        if let index = store.workspaces.firstIndex(where: { $0.id == workspace.id }), index < 9 {
                            Text("⌃⌥\(index + 1)").foregroundStyle(.secondary).monospacedDigit()
                        }
                        if workspace.id == store.activeID { Image(systemName: "checkmark").foregroundStyle(Color.accentColor).frame(width: 40) }
                        else { Button(L("Use")) { store.activeID = workspace.id }.controlSize(.small).frame(width: 40) }
                        Button { confirmDelete(workspace) } label: { Image(systemName: "trash") }.buttonStyle(.borderless).disabled(store.workspaces.count < 2)
                    }
                }
                .onMove { store.workspaces.move(fromOffsets: $0, toOffset: $1) }
                Menu(L("New Workspace")) {
                    Button(L("Empty")) { store.addWorkspace(Workspace(name: L("New"), items: [DockItem.app(bundleID: "com.apple.finder")].compactMap { $0 } + [DockItem(kind: .trash, title: L("Trash"))])) }
                    Button(L("Copy of the current one")) { var copy = store.active; copy.id = UUID(); copy.name += " 2"; store.addWorkspace(copy) }
                    Button(L("From the macOS Dock")) { store.addWorkspace(WorkspaceTemplate.imported()) }
                    Divider()
                    ForEach(WorkspaceTemplate.allCases) { template in Button(template.title) { store.addWorkspace(template.make()) } }
                }
                .fixedSize()
            }
            Section(LF("Tiles in “%@”", store.active.name)) {
                List {
                    ForEach(store.active.items) { item in
                        HStack {
                            if let kind = item.widget { Image(systemName: kind.symbol).frame(width: 20) }
                            else if item.kind == .separator || item.kind == .spacer { Image(systemName: item.kind == .separator ? "line.diagonal" : "space").frame(width: 20) }
                            else if item.kind == .trash { Image(systemName: "trash").frame(width: 20) }
                            else if item.kind == .group { Image(systemName: "square.grid.3x3.square").frame(width: 20) }
                            else { Image(nsImage: IconCache.shared.icon(for: item)).resizable().frame(width: 20, height: 20) }
                            Text(item.kind == .separator ? L("Separator") : item.kind == .spacer ? L("Space") : item.title)
                            Spacer()
                            Button { store.remove(item.id) } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
                        }
                    }
                    .onMove { store.active.items.move(fromOffsets: $0, toOffset: $1) }
                }
                .frame(height: 230)
                HStack {
                    Button(L("Add App or Folder…")) { DockMenus.chooseFiles(at: nil) }
                    Button(L("Add Web Link…")) { DockMenus.addLink(at: nil) }
                    Button(L("Add Separator")) { store.add(DockItem(kind: .separator)) }
                }
            }
            Section {
                Toggle(L("Switch with ⌃⌥1 to ⌃⌥9 and ⌃⌥W"), isOn: $settings.workspaceHotKeys)
                Toggle(L("Switch by swiping sideways over the Dock"), isOn: $settings.scrollSwitchesWorkspace)
            }
        }
    }

    private func confirmDelete(_ workspace: Workspace) {
        let alert = NSAlert()
        alert.messageText = LF("Delete “%@”?", workspace.name)
        alert.informativeText = L("Its tiles are removed. Apps and files stay where they are.")
        alert.addButton(withTitle: L("Delete")).hasDestructiveAction = true
        alert.addButton(withTitle: L("Cancel"))
        if alert.runModal() == .alertFirstButtonReturn { store.deleteWorkspace(workspace.id) }
    }
}

private struct WidgetsPane: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var store: DockStore
    @State private var query = ""

    var body: some View {
        Form {
            Section {
                TextField(L("Search"), text: $query, prompt: Text(LF("%d widgets", WidgetKind.allCases.count)))
            } footer: { Footnote(LF("Click a widget to add it to “%@”. Right-click it in the Dock for its options.", store.active.name)) }
            ForEach(WidgetCategory.allCases) { category in
                let kinds = WidgetKind.allCases.filter { $0.category == category && (query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)) }
                if !kinds.isEmpty {
                    Section(category.title) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                            ForEach(kinds) { kind in
                                Button { store.add(.widget(kind)) } label: {
                                    VStack(spacing: 6) {
                                        Image(systemName: kind.symbol).font(.system(size: 20)).frame(height: 26)
                                        Text(kind.title).font(.caption).multilineTextAlignment(.center).lineLimit(2).frame(height: 28, alignment: .top)
                                    }
                                    .frame(maxWidth: .infinity).padding(.top, 10).padding(.horizontal, 4)
                                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                    .overlay(alignment: .topTrailing) {
                                        if store.usedWidgets.contains(kind) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor).padding(5) }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            Section(L("Options")) {
                TextField(L("City for the weather"), text: $settings.weatherCity).onSubmit { WidgetServices.shared.weather.refresh() }
                TextField(L("GitHub user name"), text: $settings.githubUser).onSubmit { WidgetServices.shared.github.refresh() }
                Stepper(LF("Glasses of water per day: %d", settings.waterGoal), value: $settings.waterGoal, in: 1...20)
                Stepper(LF("Clipboard entries: %d", settings.clipboardLimit), value: $settings.clipboardLimit, in: 10...100, step: 10)
                Toggle(L("Don't store passwords and keys in the clipboard history"), isOn: $settings.clipboardSkipSecrets)
                TextField(L("Shortcut when a focus block starts"), text: $settings.focusShortcutOn, prompt: Text(L("optional")))
                TextField(L("Shortcut when it ends"), text: $settings.focusShortcutOff, prompt: Text(L("optional")))
            }
        }
    }
}

private struct AgentsPane: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var agents: AgentService
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                ForEach(AgentKind.allCases, id: \.self) { kind in
                    LabeledContent(kind.title) {
                        if agents.installed[kind] == true { Button(L("Disconnect")) { attempt { try agents.uninstall(kind) } } }
                        else if agents.isAgentPresent(kind) { Button(L("Connect")) { attempt { try agents.install(kind) } } }
                        else { Text(L("Not installed on this Mac")).foregroundStyle(.secondary) }
                    }
                }
                if let error { Text(error).foregroundStyle(.red) }
            } footer: {
                Footnote(L("Connecting adds hooks to the agent's settings file (a backup is made first), so EasyDock knows when it works, waits or is done. If EasyNotch is already connected, this isn't needed."))
            }
            Section {
                Toggle(L("Tell me when an agent is done or needs me"), isOn: $settings.agentAlerts)
                Toggle(L("Play a sound"), isOn: $settings.agentSound).disabled(!settings.agentAlerts)
            }
        }
        .onAppear { agents.refreshInstalled() }
    }
    private func attempt(_ action: () throws -> Void) {
        do { try action(); error = nil } catch { self.error = error.localizedDescription }
    }
}

private struct PermissionsPane: View {
    @EnvironmentObject var calendar: CalendarService
    @State private var refresh = 0
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                row(L("Accessibility"), L("Windows that end at the Dock, badges and the window list of an app"), AXIsProcessTrusted(), "Privacy_Accessibility") {
                    _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
                }
                row(L("Screen Recording"), L("Window previews"), CGPreflightScreenCaptureAccess(), "Privacy_ScreenCapture") { CGRequestScreenCaptureAccess() }
                row(L("Calendar"), L("Calendar & Meetings widget"), calendar.status == .fullAccess, "Privacy_Calendars") { calendar.requestAccess() }
                row(L("Reminders"), L("Reminders widget"), calendar.reminderStatus == .fullAccess, "Privacy_Reminders") { calendar.requestReminderAccess() }
            } footer: { Footnote(L("Everything else works without any of these.")) }
        }
        .id(refresh).onReceive(timer) { _ in refresh += 1 }
    }

    private func row(_ title: String, _ detail: String, _ isGranted: Bool, _ pane: String, request: @escaping () -> Void) -> some View {
        LabeledContent {
            if isGranted { Label(L("Allowed"), systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
            else {
                Button(L("Allow…")) {
                    request()
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(url) }
                }
            }
        } label: { Text(title); Text(detail) }
    }
}

private struct AboutPane: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var updater: Updater

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                    VStack(alignment: .leading) {
                        Text("EasyDock").font(.title2.bold())
                        Text(LF("Version %@", Updater.currentVersion)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("GitHub") { NSWorkspace.shared.open(URL(string: "https://github.com/lucal2211/EasyDock")!) }
                }
            }
            Section(L("Updates")) {
                Toggle(L("Check for updates automatically"), isOn: $settings.checkForUpdates)
                LabeledContent(status) {
                    if updater.phase == .available, let release = updater.release {
                        Button(LF("Install %@", release.version)) { updater.install() }.buttonStyle(.borderedProminent)
                    } else { Button(L("Check now")) { updater.check() } }
                }
            }
            Section(L("Thanks")) {
                Footnote(L("Weather: Open-Meteo. Lyrics: LRCLIB. Media information: mediaremote-adapter by Jonas van den Berg (BSD 3-Clause)."))
            }
        }
    }

    private var status: String {
        switch updater.phase {
        case .idle: return L("Updates")
        case .checking: return L("Checking …")
        case .upToDate: return L("Up to date")
        case .available: return L("Update available")
        case .downloading: return L("Downloading …")
        case .installing: return L("Installing …")
        case .failed(let message): return message
        }
    }
}
