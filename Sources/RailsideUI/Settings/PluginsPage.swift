import AppKit
import RailsideCore
import SwiftUI

/// Settings → Plugins: what's installed, the shared catalog (install in one click), adding a
/// folder someone shared, and the commands plugins are allowed to run.
struct PluginsPage: View {
    let state: NotchState
    let store: PluginStore
    let catalog: PluginCatalogStore
    @State private var folderError: String?

    var body: some View {
        Text(L("Plugins are small scripts that add a section: backups, disks, websites, CI… Install one from the catalog, or add a folder someone shared with you."))
            .font(.system(size: 12))
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)

        header(L("Installed"))
        if store.plugins.isEmpty {
            Text(L("No plugins yet.")).font(.system(size: 12)).foregroundStyle(Theme.faint)
        } else {
            SettingsCard {
                ForEach(Array(store.plugins.enumerated()), id: \.element.id) { index, plugin in
                    InstalledRow(plugin: plugin, store: store, catalog: catalog, state: state,
                                 showsDivider: index < store.plugins.count - 1)
                }
            }
        }

        HStack {
            header(L("Catalog"))
            Spacer()
            if catalog.phase == .loaded {
                IconButton(symbol: "arrow.clockwise", help: L("Reload")) { Task { await catalog.load(force: true) } }
            }
        }
        switch catalog.phase {
        case .idle, .loading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(L("Loading the catalog…")).font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
        case .failed(let error):
            HStack(spacing: 10) {
                Text(L("Couldn't load the catalog: %@", error)).font(.system(size: 12)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                PillButton(title: L("Retry")) { Task { await catalog.load(force: true) } }
            }
        case .loaded:
            VStack(spacing: 8) {
                ForEach(catalog.entries) { entry in CatalogRow(entry: entry, catalog: catalog, state: state) }
            }
        }

        header(L("More"))
        SettingsCard {
            SettingsRow(title: L("Add from folder…"), detail: folderError ?? L("A plugin someone shared with you: a folder with run.sh and manifest.json.")) {
                PillButton(title: L("Choose…")) { chooseFolder() }
            }
            SettingsRow(title: L("Write your own"), detail: L("A script that ends with railside status. Five minutes, with the tutorial.")) {
                HStack(spacing: 6) {
                    PillButton(title: L("How to")) {
                        NSWorkspace.shared.open(URL(string: "https://github.com/anhonestboy/railside/tree/main/examples/plugins#write-your-own-in-5-minutes")!)
                    }
                    PillButton(title: L("Open folder")) {
                        try? FileManager.default.createDirectory(at: PluginStorage.root, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(PluginStorage.root)
                    }
                }
            }
            SettingsRow(title: L("Allowed commands"),
                        detail: store.permissions.isEmpty
                            ? L("Plugins ask before running a command for the first time, and again when their code changes.")
                            : Lp("1 command allowed. Revoke to be asked again.", "%ld commands allowed. Revoke to be asked again.",
                                 store.permissions.count),
                        showsDivider: false) {
                PillButton(title: L("Revoke all")) { store.revokeAllPermissions() }
                    .disabled(store.permissions.isEmpty)
                    .opacity(store.permissions.isEmpty ? 0.45 : 1)
            }
        }

        Text(L("The catalog is loaded from GitHub only while this page is open. Plugins run as you: read the code of plugins you didn't write — every catalog plugin is reviewed, and its files are checked against the catalog when installed."))
            .font(.system(size: 11))
            .foregroundStyle(Theme.faint)
            .fixedSize(horizontal: false, vertical: true)
            .task { await catalog.load() }
    }

    private func header(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(0.7)
            .foregroundStyle(Theme.faint)
            .padding(.top, 4)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = L("Add")
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in folderError = catalog.addFolder(url) }
        }
    }
}

private struct InstalledRow: View {
    let plugin: Plugin
    let store: PluginStore
    let catalog: PluginCatalogStore
    let state: NotchState
    let showsDivider: Bool

    private var hasSettings: Bool { !(plugin.manifest?.settings ?? []).isEmpty }
    private var editing: Bool { hasSettings && catalog.editingSettings == plugin.id }

    /// The catalog entry for this plugin, when the catalog has a newer version.
    private var updateEntry: PluginCatalog.Entry? {
        guard let entry = catalog.entries.first(where: { $0.id == plugin.id }),
              case .installed(let updateAvailable, _) = catalog.state(of: entry), updateAvailable else { return nil }
        return entry
    }

    var body: some View {
        let evaluation = plugin.evaluate(now: store.now)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: plugin.symbol).font(.system(size: 14, weight: .semibold)).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: plugin.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    HStack(spacing: 5) {
                        Circle().fill(PluginText.tint(evaluation.state)).frame(width: 6, height: 6)
                        Text(PluginText.stateLabel(evaluation.state)).foregroundStyle(Theme.muted)
                            .lineLimit(1).fixedSize()
                        if let description = plugin.manifest?.description {
                            Text(verbatim: "· " + description).foregroundStyle(Theme.faint).lineLimit(1)
                        }
                    }
                    .font(.system(size: 11))
                    if let message = catalog.messages[plugin.id], message.isError {
                        Text(message.text).font(.system(size: 11)).foregroundStyle(Theme.red)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // The buttons keep their natural width (Italian labels are longer); the name and
                // description truncate instead of the labels wrapping one letter per line.
                HStack(spacing: 8) {
                    if let update = updateEntry {
                        if catalog.installing.contains(plugin.id) {
                            ProgressView().controlSize(.small)
                        } else {
                            AccentPill(title: L("Update")) { Task { await catalog.install(update) } }
                                .help(L("A newer version is in the catalog"))
                        }
                    }
                    if hasSettings {
                        PillButton(title: editing ? L("Close") : L("Settings")) {
                            catalog.editingSettings = editing ? nil : plugin.id
                        }
                    }
                    IconButton(symbol: "folder", help: L("Show the plugin folder")) {
                        NSWorkspace.shared.activateFileViewerSelecting([plugin.directory])
                    }
                    .help(L("Show the plugin folder"))
                    IconButton(symbol: "eye", help: L("Show on the rail")) { state.open(plugin.moduleID) }
                        .help(L("Show on the rail"))
                    ConfirmButton(title: L("Remove"), confirmTitle: L("Move to Trash?"), symbol: "trash") { catalog.remove(plugin) }
                }
                .fixedSize()
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 14)
            if editing {
                PluginSettingsForm(plugin: plugin, store: store) { catalog.editingSettings = nil }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
                    .padding(.leading, 34)
                    .id(plugin.codeHash + plugin.id)
            }
            if showsDivider { Rectangle().fill(Theme.hairline).frame(height: 0.5).padding(.leading, 48) }
        }
    }
}

private struct CatalogRow: View {
    let entry: PluginCatalog.Entry
    let catalog: PluginCatalogStore
    let state: NotchState
    @State private var showsCode = false

    var body: some View {
        let local = catalog.state(of: entry)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                thumbnail
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: entry.symbol ?? "puzzlepiece.extension").font(.system(size: 12, weight: .semibold))
                        Text(verbatim: entry.name).font(.system(size: 13.5, weight: .semibold))
                    }
                    Text(verbatim: entry.description).font(.system(size: 12)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        if let author = entry.author {
                            Text(L("by %@", author)).font(.system(size: 10.5)).foregroundStyle(Theme.faint)
                        }
                        ForEach(entry.tags ?? [], id: \.self) { tag in
                            Text(verbatim: tag).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(Theme.muted)
                                .padding(.horizontal, 5).padding(.vertical, 1.5)
                                .background(Capsule().fill(Theme.card))
                        }
                    }
                    HStack(spacing: 8) {
                        Button {
                            showsCode.toggle()
                            if showsCode { Task { await catalog.loadCode(entry) } }
                        } label: {
                            Label(showsCode ? L("Hide code") : L("View code"), systemImage: "chevron.left.forwardslash.chevron.right")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.link)
                    }
                    .padding(.top, 2)
                }
                Spacer(minLength: 8)
                action(local)
            }
            if let message = catalog.messages[entry.id] {
                HStack(spacing: 8) {
                    Image(systemName: message.isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(message.isError ? Theme.red : Theme.green)
                    Text(message.text).font(.system(size: 11.5)).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if !message.isError {
                        PillButton(title: L("Show")) { state.open(Plugin.moduleIDPrefix + entry.id) }
                    }
                }
            }
            if showsCode {
                ScrollView {
                    Text(verbatim: catalog.code[entry.id] ?? L("Loading…"))
                        .font(.system(size: 10.5, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .frame(height: 220)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.black.opacity(0.5)))
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
    }

    @ViewBuilder private var thumbnail: some View {
        Group {
            if let image = catalog.screenshots[entry.id] {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Color.black.opacity(0.35)
            }
        }
        .frame(width: 54, height: 70)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    @ViewBuilder private func action(_ local: PluginCatalog.LocalState) -> some View {
        if catalog.installing.contains(entry.id) {
            ProgressView().controlSize(.small).frame(width: 70)
        } else {
            switch local {
            case .notInstalled:
                AccentPill(title: L("Install")) { Task { await catalog.install(entry) } }
            case .installed(let updateAvailable, let edited):
                if updateAvailable {
                    VStack(alignment: .trailing, spacing: 3) {
                        AccentPill(title: L("Update")) { Task { await catalog.install(entry) } }
                        if edited {
                            Text(L("Your edits are kept as .previous"))
                                .font(.system(size: 9.5)).foregroundStyle(Theme.faint)
                        }
                    }
                } else {
                    Label(L("Installed"), systemImage: "checkmark").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.green)
                }
            case .local:
                Text(L("A local plugin has this name")).font(.system(size: 10.5)).foregroundStyle(Theme.faint)
                    .frame(width: 110, alignment: .trailing).multilineTextAlignment(.trailing)
            }
        }
    }
}

private struct AccentPill: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(Theme.purple))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Plugin settings

/// The form for the settings a plugin declares in its manifest. Saving writes settings.json and
/// runs the check again, so the result shows up right away.
struct PluginSettingsForm: View {
    let plugin: Plugin
    let store: PluginStore
    let close: () -> Void
    @State private var values: [String: PluginSettingValue] = [:]
    @State private var note: String?

    private var settings: [PluginSetting] { (plugin.manifest?.settings ?? []).filter(\.hasValidKey) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(settings) { setting in
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: setting.title).font(.system(size: 12, weight: .semibold))
                    if let help = setting.help {
                        Text(verbatim: help).font(.system(size: 11)).foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    SettingField(setting: setting, value: binding(setting))
                }
            }
            HStack(spacing: 8) {
                if let note {
                    Text(note).font(.system(size: 11)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                PillButton(title: L("Cancel"), action: close)
                AccentPill(title: L("Save and check now")) { save() }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.35)))
        .onAppear(perform: load)
    }

    private func binding(_ setting: PluginSetting) -> Binding<PluginSettingValue> {
        Binding(get: { values[setting.key] ?? setting.fallback }, set: { values[setting.key] = $0 })
    }

    private func load() {
        values = Dictionary(PluginStorage.resolvedSettings(plugin).map { ($0.setting.key, $0.value) },
                            uniquingKeysWith: { first, _ in first })
    }

    private func save() {
        var cleaned: [String: PluginSettingValue] = [:]
        for setting in settings {
            let value = values[setting.key] ?? setting.fallback
            switch setting.type {
            case .list, .folders:
                cleaned[setting.key] = .list(value.strings.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
            case .text, .folder:
                cleaned[setting.key] = .string(value.text.trimmingCharacters(in: .whitespaces))
            default:
                cleaned[setting.key] = value
            }
        }
        do {
            try PluginStorage.saveSettings(cleaned, for: plugin)
            if plugin.scheduledAction != nil && store.needsSchedulePermission(plugin) {
                note = L("Saved. Open its ring on the rail and allow it to run to see the result.")
            } else {
                store.refresh(plugin)
                close()
            }
        } catch {
            note = error.localizedDescription
        }
    }
}

private struct SettingField: View {
    let setting: PluginSetting
    @Binding var value: PluginSettingValue

    var body: some View {
        switch setting.type {
        case .text:
            TextField(setting.placeholder ?? "", text: text).textFieldStyle(.roundedBorder).frame(maxWidth: 340)
        case .number:
            TextField(setting.placeholder ?? "", value: number, format: .number)
                .textFieldStyle(.roundedBorder).frame(width: 90)
        case .toggle:
            Toggle("", isOn: toggle).toggleStyle(.switch).tint(Theme.purple).labelsHidden()
        case .folder:
            folderRow(value.strings.first ?? "", remove: { value = .string("") }) {
                choose(multiple: false) { value = .string($0[0]) }
            }
        case .list:
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(value.strings.enumerated()), id: \.offset) { index, _ in
                    HStack(spacing: 6) {
                        TextField(setting.placeholder ?? "", text: item(index)).textFieldStyle(.roundedBorder)
                        IconButton(symbol: "minus", help: L("Remove")) { removeItem(index) }
                    }
                    .frame(maxWidth: 380)
                }
                PillButton(title: L("Add")) { value = .list(value.strings + [""]) }
            }
        case .folders:
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(value.strings.enumerated()), id: \.offset) { index, path in
                    folderRow(path, remove: { removeItem(index) }, choose: nil)
                }
                PillButton(title: L("Add folder…")) {
                    choose(multiple: true) { picked in value = .list(value.strings + picked) }
                }
            }
        }
    }

    private func folderRow(_ path: String, remove: @escaping () -> Void, choose: (() -> Void)?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "folder").foregroundStyle(Theme.muted)
            Text(verbatim: path.isEmpty ? L("None") : Format.abbreviatingHome(path))
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(path.isEmpty ? Theme.faint : Theme.text)
                .lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 6)
            if let choose { PillButton(title: L("Choose…"), action: choose) }
            if !path.isEmpty { IconButton(symbol: "xmark", help: L("Remove"), action: remove) }
        }
        .frame(maxWidth: 420)
    }

    private var text: Binding<String> {
        Binding(get: { value.text }, set: { value = .string($0) })
    }

    private var number: Binding<Double> {
        Binding(get: { if case .number(let n) = value { n } else { Double(value.text) ?? 0 } }, set: { value = .number($0) })
    }

    private var toggle: Binding<Bool> {
        Binding(get: { if case .bool(let b) = value { b } else { value.text == "1" } }, set: { value = .bool($0) })
    }

    private func item(_ index: Int) -> Binding<String> {
        Binding(get: { index < value.strings.count ? value.strings[index] : "" },
                set: { new in
                    var items = value.strings
                    guard index < items.count else { return }
                    items[index] = new
                    value = .list(items)
                })
    }

    private func removeItem(_ index: Int) {
        var items = value.strings
        guard index < items.count else { return }
        items.remove(at: index)
        value = .list(items)
    }

    private func choose(multiple: Bool, _ done: @escaping ([String]) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = multiple
        panel.prompt = L("Choose")
        panel.begin { response in
            guard response == .OK else { return }
            let paths = panel.urls.map(\.path)
            Task { @MainActor in if !paths.isEmpty { done(paths) } }
        }
    }
}
