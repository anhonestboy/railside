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

    var body: some View {
        let evaluation = plugin.evaluate(now: store.now)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: plugin.symbol).font(.system(size: 14, weight: .semibold)).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: plugin.name).font(.system(size: 13, weight: .medium))
                    HStack(spacing: 5) {
                        Circle().fill(PluginText.tint(evaluation.state)).frame(width: 6, height: 6)
                        Text(PluginText.stateLabel(evaluation.state)).foregroundStyle(Theme.muted)
                        if let description = plugin.manifest?.description {
                            Text(verbatim: "· " + description).foregroundStyle(Theme.faint).lineLimit(1)
                        }
                    }
                    .font(.system(size: 11))
                    if let message = catalog.messages[plugin.id], message.isError {
                        Text(message.text).font(.system(size: 11)).foregroundStyle(Theme.red)
                    }
                }
                Spacer(minLength: 8)
                IconButton(symbol: "folder", help: L("Show the plugin folder")) {
                    NSWorkspace.shared.activateFileViewerSelecting([plugin.directory])
                }
                PillButton(title: L("Show")) { state.open(plugin.moduleID) }
                ConfirmButton(title: L("Remove"), confirmTitle: L("Move to Trash?")) { catalog.remove(plugin) }
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 14)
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
