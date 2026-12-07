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

    /// `initialPage`: "general", "rail", "sections" or "about".
    public init(state: NotchState, initialPage: String? = nil) {
        self.state = state
        _page = State(initialValue: Page(rawValue: initialPage ?? "") ?? .general)
    }

    enum Page: String, CaseIterable, Identifiable {
        case general, rail, sections, about
        var id: Self { self }

        var title: String {
            switch self {
            case .general: L("General")
            case .rail: L("Side rail")
            case .sections: L("Sections")
            case .about: L("About")
            }
        }

        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .rail: "sidebar.right"
            case .sections: "square.stack.3d.up"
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
                        Spacer()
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
        .frame(width: 190)
        .background(Color.white.opacity(0.03))
    }
}

// MARK: - Building blocks

private struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
    }
}

private struct SettingsRow<Control: View>: View {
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
        .onChange(of: settings.screenID) { state.settingsChanged() }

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
            SettingsRow(title: L("Hide delay"), detail: L("How long the cursor is away before the rail hides."), showsDivider: false) {
                delayPicker($settings.hideDelay, options: NotchSettings.hideDelayOptions)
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
            Text(module?.title ?? item.id)
                .font(.system(size: 13))
                .foregroundStyle(item.visible ? Theme.text : Theme.faint)
                .lineLimit(1)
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
        let groups = layout.groups(of: ModuleRegistry.builtIn)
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
                        detail: L("Railside never connects to the network and collects nothing. Everything it shows is read locally; clipboard history stays in memory."),
                        showsDivider: false) { EmptyView() }
        }
    }
}
