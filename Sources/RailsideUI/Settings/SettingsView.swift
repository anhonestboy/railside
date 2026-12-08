import AppKit
import RailsideCore
import ServiceManagement
import SwiftUI

/// "Launch at login" via SMAppService (works from an installed .app bundle).
public enum LoginItem {
    public static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    public static func set(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSSound.beep()
        }
    }
}

/// Settings window content, in the same dark notch style as the panel.
public struct SettingsView: View {
    let state: NotchState
    @State private var page: Page

    /// `initialPage`: "general", "rail", "sections", "plugins", "updates" or "about".
    public init(state: NotchState, initialPage: String? = nil) {
        self.state = state
        _page = State(initialValue: Page(rawValue: initialPage ?? "") ?? .general)
    }

    enum Page: String, CaseIterable, Identifiable {
        case general, rail, sections, plugins, updates, about
        var id: Self { self }

        var title: String {
            switch self {
            case .general: L("General")
            case .rail: L("Side rail")
            case .sections: L("Sections")
            case .plugins: L("Plugins")
            case .updates: L("Updates")
            case .about: L("About")
            }
        }

        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .rail: "sidebar.right"
            case .sections: "square.stack.3d.up"
            case .plugins: "puzzlepiece.extension"
            case .updates: "arrow.down.circle"
            case .about: "info.circle"
            }
        }
    }

    public var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(Theme.hairline).frame(width: 0.5)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    Text(page.title).font(.system(size: 20, weight: .semibold))
                    switch page {
                    case .general: GeneralPage(settings: state.settings)
                    case .rail: RailPage(state: state, settings: state.settings)
                    case .sections: SectionsPage(layout: state.layout)
                    case .plugins: PluginsPage(state: state, store: PluginStore.shared, catalog: PluginCatalogStore.shared)
                    case .updates: UpdatesPage(center: UpdateCenter.shared)
                    case .about: AboutPage()
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 44)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 720, height: 620)
        .background(Theme.panel)
        .foregroundStyle(Theme.text)
        .environment(\.colorScheme, .dark)
        .id(state.settings.language)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30)
                Text(verbatim: "Railside").font(.system(size: 15, weight: .semibold))
            }
            .padding(.horizontal, 8)
            .padding(.top, 40)
            .padding(.bottom, 16)

            ForEach(Page.allCases) { item in
                let selected = item == page
                Button { page = item } label: {
                    HStack(spacing: 9) {
                        Image(systemName: item.symbol).font(.system(size: 12, weight: .semibold)).frame(width: 18)
                        Text(item.title).font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .layoutPriority(1) // never wrap ("Aggiornamenti" + the update dot)
                        Spacer(minLength: 4)
                        if item == .updates, UpdateCenter.shared.availableVersion != nil {
                            Circle().fill(Theme.purple).frame(width: 7, height: 7)
                        }
                    }
                    .foregroundStyle(selected ? Theme.text : Theme.muted)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? Theme.selected : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 10)
        .frame(width: 200)
        .background(Color.white.opacity(0.03))
    }
}

// MARK: - Building blocks

struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
    }
}

struct SettingsRow<Control: View>: View {
    let title: String
    var detail: String? = nil
    var showsDivider = true
    @ViewBuilder var control: () -> Control

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .medium))
                    if let detail {
                        Text(detail).font(.system(size: 11.5)).foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 12)
                control()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            if showsDivider { Rectangle().fill(Theme.hairline).frame(height: 0.5).padding(.leading, 14) }
        }
    }
}

// MARK: - Pages

private struct GeneralPage: View {
    @Bindable var settings: NotchSettings
    @State private var launchAtLogin = LoginItem.isEnabled

    var body: some View {
        SettingsCard {
            SettingsRow(title: L("Language")) {
                Picker("", selection: $settings.language) {
                    ForEach(Localization.Language.allCases, id: \.self) { Text($0.nativeName).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(title: L("Launch at login"), detail: L("Start Railside automatically when you log in.")) {
                Toggle("", isOn: $launchAtLogin)
                    .toggleStyle(.switch).tint(Theme.purple)
                    .labelsHidden()
                    .onChange(of: launchAtLogin) { _, enabled in
                        LoginItem.set(enabled)
                        launchAtLogin = LoginItem.isEnabled
                    }
            }
            SettingsRow(title: L("Show other listening ports"),
                        detail: L("In the Dev section, also list ports that don't belong to a dev server (databases, Docker…).")) {
                Toggle("", isOn: $settings.showOtherPorts).toggleStyle(.switch).tint(Theme.purple).labelsHidden()
            }
            SettingsRow(title: L("Open / close the panel"), detail: L("Global shortcut, works from any app."), showsDivider: false) {
                Text(verbatim: "⌥ ⌘ N")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.1)))
            }
        }
    }
}

private struct RailPage: View {
    let state: NotchState
    @Bindable var settings: NotchSettings

    var body: some View {
        SettingsCard {
            SettingsRow(title: L("Screen edge")) {
                Picker("", selection: $settings.edge) {
                    ForEach(NotchEdge.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(title: L("Display"), showsDivider: false) {
                Picker("", selection: $settings.screenID) {
                    Text(L("Main (menu bar)")).tag(UInt32?.none)
                    ForEach(NSScreen.screens, id: \.self) { screen in
                        if let id = screen.displayID { Text(screen.localizedName).tag(UInt32?.some(id)) }
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
        }
        .onChange(of: settings.edge) { state.settingsChanged() }

        SettingsCard {
            SettingsRow(title: L("Holiday lights"), detail: L("Colored lights around the rail, from December 1 to January 7."),
                        showsDivider: false) {
                Toggle("", isOn: $settings.holidayLights).toggleStyle(.switch).tint(Theme.purple).labelsHidden()
                    .onChange(of: settings.holidayLights) { state.settingsChanged() }
            }
        }
        .onChange(of: settings.screenID) { state.settingsChanged() }

        SettingsCard {
            SettingsRow(title: L("Values under the rings"),
                        detail: L("95, 34, 4/10… Off: smaller rings and a shorter rail; the values stay in the tooltips."),
                        showsDivider: false) {
                Toggle("", isOn: $settings.showsRingValues).toggleStyle(.switch).tint(Theme.purple).labelsHidden()
                    .onChange(of: settings.showsRingValues) { state.settingsChanged() }
            }
        }

        SettingsCard {
            SettingsRow(title: L("Auto-hide"),
                        detail: L("The rail slides away when you don't need it and comes back when the cursor rests on the screen edge.")) {
                Toggle("", isOn: $settings.autoHide).toggleStyle(.switch).tint(Theme.purple).labelsHidden()
            }
            SettingsRow(title: L("Show delay"), detail: L("How long the cursor rests on the edge before the rail appears.")) {
                delayPicker($settings.revealDelay, options: NotchSettings.revealDelayOptions)
            }
            .disabled(!settings.autoHide)
            .opacity(settings.autoHide ? 1 : 0.45)
            SettingsRow(title: L("Hide delay"), detail: L("How long the cursor is away before the rail hides.")) {
                delayPicker($settings.hideDelay, options: NotchSettings.hideDelayOptions)
            }
            .disabled(!settings.autoHide)
            .opacity(settings.autoHide ? 1 : 0.45)
            SettingsRow(title: L("Reveal area"), detail: L("How much of the screen edge brings the rail back, centered on it.")) {
                Picker("", selection: $settings.revealZone) {
                    ForEach(NotchSettings.revealZoneOptions, id: \.self) { Text(NotchSettings.label(revealZone: $0)).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            .disabled(!settings.autoHide)
            .opacity(settings.autoHide ? 1 : 0.45)
            SettingsRow(title: L("Show handle"), detail: L("A thin bar on the edge while the rail is hidden. Without it the edge stays clean; the reveal area still works."),
                        showsDivider: false) {
                Toggle("", isOn: $settings.showsHandle).toggleStyle(.switch).tint(Theme.purple).labelsHidden()
                    .onChange(of: settings.showsHandle) { state.settingsChanged() }
            }
            .disabled(!settings.autoHide)
            .opacity(settings.autoHide ? 1 : 0.45)
        }
    }

    private func delayPicker(_ value: Binding<Double>, options: [Double]) -> some View {
        Picker("", selection: value) {
            ForEach(options, id: \.self) { Text(NotchSettings.label(seconds: $0)).tag($0) }
        }
        .labelsHidden()
        .fixedSize()
    }
}

private struct SectionsPage: View {
    let layout: ModuleLayout

    var body: some View {
        Text(L("Drag to reorder. Hide what you don't use. Link a section to the one above to share a ring: they become tabs in the panel."))
            .font(.system(size: 12))
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)

        HStack(alignment: .top, spacing: 18) {
            List {
                ForEach(Array(layout.items.enumerated()), id: \.element.id) { index, item in
                    SectionRow(layout: layout, item: item, isFirst: index == 0)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 1, leading: 0, bottom: 1, trailing: 0))
                }
                .onMove { layout.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .frame(height: CGFloat(layout.items.count) * 40 + 8)
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))

            RailPreview(layout: layout)
        }

        let rings = layout.groups(of: ModuleRegistry.all).count
        let fit = NotchState.maxRings(on: NotchSettings.shared.screen)
        if rings > fit {
            Label(L("This screen fits %ld rings: the last sections share the last ring, as tabs. Link or hide some to choose which.", fit),
                  systemImage: "exclamationmark.triangle")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.orange)
                .fixedSize(horizontal: false, vertical: true)
        }

        HStack {
            Spacer()
            PillButton(title: L("Reset to defaults")) { layout.reset() }
        }
    }
}

private struct SectionRow: View {
    let layout: ModuleLayout
    let item: ModuleSlotItem
    let isFirst: Bool

    /// A plugin whose folder isn't there right now keeps its slot until it comes back.
    private var missingTitle: String {
        guard item.id.hasPrefix(Plugin.moduleIDPrefix) else { return item.id }
        return L("%@ (missing)", String(item.id.dropFirst(Plugin.moduleIDPrefix.count)))
    }

    var body: some View {
        let module = ModuleRegistry.module(id: item.id)
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal").font(.system(size: 11)).foregroundStyle(Theme.faint)
            if item.joinsPrevious && !isFirst {
                Image(systemName: "arrow.turn.down.right").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.purple)
            }
            Image(systemName: module?.symbol ?? "square").font(.system(size: 12, weight: .semibold))
                .frame(width: 18)
                .foregroundStyle(item.visible ? Theme.text : Theme.faint)
            Text(module?.title ?? missingTitle)
                .font(.system(size: 13))
                .foregroundStyle(item.visible && module != nil ? Theme.text : Theme.faint)
                .lineLimit(1)
            if item.id.hasPrefix(Plugin.moduleIDPrefix) {
                Text(L("plugin")).font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 5).padding(.vertical, 1.5)
                    .background(Capsule().fill(Theme.card))
            }
            Spacer()
            Button { layout.setJoinsPrevious(item.id, !item.joinsPrevious) } label: {
                Image(systemName: item.joinsPrevious ? "link" : "link.badge.plus")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(item.joinsPrevious ? Theme.purple : Theme.faint)
                    .frame(width: 26, height: 24)
            }
            .buttonStyle(.plain)
            .disabled(isFirst)
            .opacity(isFirst ? 0 : 1)
            .help(item.joinsPrevious ? L("Own ring") : L("Share the ring above"))
            Button { layout.setVisible(item.id, !item.visible) } label: {
                Image(systemName: item.visible ? "eye" : "eye.slash")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(item.visible ? Theme.text : Theme.faint)
                    .frame(width: 26, height: 24)
            }
            .buttonStyle(.plain)
            .help(item.visible ? L("Hide") : L("Show"))
        }
        .padding(.leading, item.joinsPrevious && !isFirst ? 14 : 4)
        .padding(.trailing, 4)
        .frame(height: 38)
    }
}

/// Live mini rail: one ring per slot, with the number of tabs it holds.
private struct RailPreview: View {
    let layout: ModuleLayout

    var body: some View {
        let groups = layout.groups(of: ModuleRegistry.all)
        VStack(spacing: 6) {
            Text(L("Preview").uppercased())
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(Theme.faint)
            VStack(spacing: 10) {
                ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                    ZStack {
                        Circle().stroke(Theme.track, lineWidth: 3).frame(width: 34, height: 34)
                        if group.count > 1 { Circle().stroke(Theme.track, lineWidth: 2.5).frame(width: 23, height: 23) }
                        Image(systemName: group.first?.symbol ?? "circle").font(.system(size: group.count > 1 ? 9 : 12, weight: .semibold))
                    }
                    .overlay(alignment: .topTrailing) {
                        if group.count > 1 {
                            Text(verbatim: "\(group.count)")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundStyle(.black)
                                .frame(minWidth: 15, minHeight: 15)
                                .background(Circle().fill(Theme.purple))
                                .offset(x: 5, y: -4)
                        }
                    }
                }
            }
            .padding(.vertical, 18)
            .frame(width: 66)
            .background(RailShape(flare: 16, corner: 26).fill(Color.black).padding(.vertical, -16))
            .padding(.vertical, 16)
        }
    }
}

private struct AboutPage: View {
    var body: some View {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        HStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: "Railside").font(.system(size: 18, weight: .semibold))
                Text(L("Version %@", version)).font(.system(size: 12)).foregroundStyle(Theme.muted)
                Text(L("Open source · MIT license")).font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
        }
        SettingsCard {
            SettingsRow(title: L("Privacy"),
                        detail: L("Railside collects nothing. It goes online only to check for updates on GitHub (you can turn that off) and to load the plugin catalog while Settings → Plugins is open. Everything else is read locally; clipboard history stays in memory."),
                        showsDivider: false) { EmptyView() }
        }
    }
}

// MARK: - Updates

private struct UpdatesPage: View {
    @Bindable var center: UpdateCenter

    var body: some View {
        SettingsCard {
            SettingsRow(title: "Railside \(center.currentVersion)", detail: channelDescription) { EmptyView() }
            SettingsRow(title: L("Check for updates automatically"), detail: L("Once a day, in the background.")) {
                Toggle("", isOn: $center.automaticallyChecks)
                    .toggleStyle(.switch).tint(Theme.purple).labelsHidden()
                    .disabled(!center.isAvailable)
            }
            SettingsRow(title: L("Check now"), detail: lastChecked, showsDivider: false) {
                PillButton(title: L("Check now")) { center.checkNow() }
                    .disabled(!center.isAvailable || center.status == .checking)
                    .opacity(center.isAvailable ? 1 : 0.45)
            }
        }

        if center.isAvailable {
            statusCard
        }

        Text(L("Railside goes online only for this check (GitHub). With automatic checks off, it never connects unless you click Check now."))
            .font(.system(size: 11.5))
            .foregroundStyle(Theme.faint)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var isHomebrew: Bool {
        if case .homebrew = center.channel { return true }
        return false
    }

    private var channelDescription: String {
        switch center.channel {
        case .homebrew: L("Installed with Homebrew · updates with brew upgrade")
        case .direct: L("Installed from the disk image · updates inside the app")
        case .development: L("Development build · updates are disabled")
        }
    }

    private var lastChecked: String {
        guard let date = center.lastChecked else { return L("Not checked yet") }
        return L("Last checked %@", date.formatted(.relative(presentation: .named)))
    }

    @ViewBuilder private var statusCard: some View {
        switch center.status {
        case .idle:
            EmptyView()
        case .checking:
            statusRow(icon: nil, tint: Theme.muted, title: L("Checking for updates…"))
        case .upToDate:
            statusRow(icon: "checkmark.seal.fill", tint: Theme.green, title: L("Railside is up to date"))
        case .available(let version, let notes):
            SettingsCard {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.down.circle.fill").font(.system(size: 26)).foregroundStyle(Theme.purple)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("Railside %@ is available", version)).font(.system(size: 13.5, weight: .semibold))
                        if let notes {
                            Link(L("What's new"), destination: notes).font(.system(size: 12)).foregroundStyle(Theme.link)
                        }
                    }
                    Spacer()
                    Button { center.install() } label: {
                        Text(isHomebrew ? L("Update with Homebrew") : L("Install update…"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Theme.purple))
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
                if isHomebrew { manualCommand }
            }
        case .installing(let message):
            statusRow(icon: nil, tint: Theme.muted, title: message)
        case .failed(let message):
            SettingsCard {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.orange)
                    Text(message).font(.system(size: 12.5)).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(14)
                if isHomebrew { manualCommand }
            }
        }
    }

    private var manualCommand: some View {
        HStack(spacing: 8) {
            Text(L("Or in Terminal:")).font(.system(size: 11.5)).foregroundStyle(Theme.muted)
            Text(verbatim: HomebrewUpdateDriver.manualCommand)
                .font(.system(size: 11.5, design: .monospaced))
                .textSelection(.enabled)
            Spacer()
            CopyButton(text: HomebrewUpdateDriver.manualCommand)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
    }

    private func statusRow(icon: String?, tint: Color, title: String) -> some View {
        SettingsCard {
            HStack(spacing: 10) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 18)).foregroundStyle(tint)
                } else {
                    ProgressView().controlSize(.small)
                }
                Text(title).font(.system(size: 13, weight: .medium))
                Spacer()
            }
            .padding(14)
        }
    }
}
