import SwiftUI

/// The tile of an app folder: the first nine apps as small icons on glass, like on the iPhone.
struct AppGroupIcon: View {
    let item: DockItem, size: CGFloat
    @EnvironmentObject var monitor: AppMonitor
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        // App icons fill about 82 % of their canvas, the folder should look just as large
        let side = size * 0.82
        let apps = Array((item.children ?? []).prefix(9))
        let columns = apps.count > 4 ? 3 : 2
        let gap = side * 0.05
        let icon = (side * 0.8 - gap * CGFloat(columns - 1)) / CGFloat(columns)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: side * 0.23, style: .continuous).fill(Color.primary.opacity(0.16))
                .overlay(RoundedRectangle(cornerRadius: side * 0.23, style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.7))
            if apps.isEmpty {
                Image(systemName: "plus").font(.system(size: side * 0.32, weight: .medium)).foregroundStyle(.secondary).frame(width: side, height: side)
            }
            ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                AppIcon(item: app, size: icon, isMiniature: true).frame(width: icon, height: icon)
                    .offset(x: side * 0.1 + CGFloat(index % columns) * (icon + gap), y: side * 0.1 + CGFloat(index / columns) * (icon + gap))
            }
        }
        .frame(width: side, height: side).frame(width: size, height: size)
        .overlay(alignment: .topTrailing) {
            // The badges of all apps inside, added up
            let count = (item.children ?? []).compactMap { monitor.badge(for: $0) }.reduce(0) { $0 + (Int($1.filter(\.isNumber)) ?? 1) }
            if count > 0 { BadgeView(text: "\(count)", size: size) }
        }
    }
}

struct BadgeView: View {
    let text: String, size: CGFloat
    var body: some View {
        Text(text).font(.system(size: max(9, size * 0.2), weight: .semibold)).foregroundStyle(.white).lineLimit(1)
            .padding(.horizontal, size * 0.08).frame(minWidth: size * 0.34, minHeight: size * 0.34)
            .background(Color.red, in: Capsule()).fixedSize()
    }
}

/// The open folder: its name (editable) and all apps in it.
struct AppGroupPanel: View {
    let id: UUID
    @EnvironmentObject var store: DockStore
    @EnvironmentObject var monitor: AppMonitor

    var body: some View {
        if let group = store.item(id) {
            let apps = group.children ?? []
            VStack(spacing: 12) {
                HStack {
                    TextField(L("Name"), text: Binding(get: { group.title }, set: { var group = group; group.title = $0; store.update(group) }))
                        .textFieldStyle(.plain).font(.system(size: 15, weight: .semibold))
                    Button { DockMenus.chooseApps(for: id) } label: { Image(systemName: "plus") }
                        .buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.small).help(L("Add Apps…"))
                }
                if apps.isEmpty {
                    Text(L("Drag apps from the Dock onto the folder, or add them with the plus button."))
                        .font(.system(size: 12)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 10) {
                        ForEach(apps) { app in GroupedApp(app: app, group: id) }
                    }
                }
                .scrollIndicators(.never).frame(height: min(360, CGFloat((apps.count + 3) / 4) * 88))
            }
            .frame(width: 330)
        }
    }
}

private struct GroupedApp: View {
    let app: DockItem, group: UUID
    @EnvironmentObject var monitor: AppMonitor
    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 2) {
            AppIcon(item: app, size: 54).frame(width: 54, height: 54)
            Text(app.title).font(.system(size: 11)).lineLimit(1)
            Circle().fill(Color.primary.opacity(monitor.isRunning(app) ? 0.6 : 0)).frame(width: 4, height: 4)
        }
        .padding(.vertical, 4).frame(maxWidth: .infinity)
        .background(Color.primary.opacity(isHovering ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle()).onHover { isHovering = $0 }.help(app.title)
        .onTapGesture { DockState.shared.closePopover(); DockActions.openApp(app) }
        .overlay { SecondaryClick(closesPanel: false) { DockMenus.groupedAppMenu(app, in: group) } }
    }
}
