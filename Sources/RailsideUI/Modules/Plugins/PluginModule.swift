import AppKit
import RailsideCore
import SwiftUI

/// One generic section that renders any status plugin (see docs/plugins.md).
struct PluginModule: NotchModule {
    let pluginID: String

    var id: String { Plugin.moduleIDPrefix + pluginID }
    private var plugin: Plugin? { PluginStore.shared.plugin(pluginID) }
    var title: String { plugin?.name ?? pluginID }
    var symbol: String { plugin?.symbol ?? "puzzlepiece.extension" }

    func gauges(_ context: ModuleContext) -> [RailGauge] {
        guard let plugin else { return [] }
        let store = PluginStore.shared
        let evaluation = plugin.evaluate(now: store.now)
        let tint = PluginText.tint(evaluation.state)
        let progress = plugin.status?.progress.map { max(0, min(1, $0)) }

        let value: Double
        let label: String
        switch evaluation.state {
        case .running:
            value = progress ?? 1
            label = progress.map { "\(Int(($0 * 100).rounded()))%" } ?? "…"
        case .unknown:
            value = 0
            label = "—"
        default:
            value = 1
            label = evaluation.lastRun.map { Format.compactAge(store.now.timeIntervalSince($0)) } ?? "—"
        }

        let headline = store.needsSchedulePermission(plugin) ? L("Open to allow it to run.") : PluginText.headline(plugin, evaluation)
        var tooltip = [TooltipItem("\(plugin.name) · \(PluginText.stateLabel(evaluation.state))",
                                   detail: headline, tint: tint)]
        if let lastRun = evaluation.lastRun {
            tooltip.append(TooltipItem(PluginText.lastRunLine(plugin, evaluation, now: store.now) ?? "",
                                       detail: lastRun.formatted(date: .abbreviated, time: .shortened)))
        }
        return [RailGauge(id: "plugin-\(plugin.id)", moduleID: id, symbol: plugin.symbol, value: value, label: label,
                          caption: plugin.name, tint: tint, badge: evaluation.errorCount > 0 ? evaluation.errorCount : nil,
                          tooltip: tooltip)]
    }

    func content(_ context: ModuleContext) -> AnyView {
        AnyView(PluginPanel(store: PluginStore.shared, pluginID: pluginID, state: context.state))
    }

    /// Ring for a slot made only of plugins: the worst plugin's ring, every plugin in the tooltip,
    /// and the errors of all of them in the badge.
    static func combinedGauge(_ modules: [PluginModule], _ context: ModuleContext) -> RailGauge? {
        let store = PluginStore.shared
        let rated = modules.compactMap { module -> (gauge: RailGauge, state: PluginState, errors: Int)? in
            guard let plugin = store.plugin(module.pluginID), let gauge = module.gauges(context).first else { return nil }
            let evaluation = plugin.evaluate(now: store.now)
            return (gauge, evaluation.state, evaluation.errorCount)
        }
        guard let lead = modules.first, let worst = rated.max(by: { $0.state < $1.state }) else { return nil }
        let errors = rated.reduce(0) { $0 + $1.errors }
        return RailGauge(id: "group-\(lead.id)", moduleID: lead.id, symbol: worst.gauge.symbol, value: worst.gauge.value,
                         label: worst.gauge.label, caption: rated.map(\.gauge.caption).joined(separator: " · "),
                         tint: worst.gauge.tint, badge: errors > 0 ? errors : nil,
                         tooltip: rated.compactMap { $0.gauge.tooltip.first })
    }
}

// MARK: - Texts shared by the ring, the panel and notifications

enum PluginText {
    static func stateLabel(_ state: PluginState) -> String {
        switch state {
        case .ok: L("OK")
        case .warning: L("Warning")
        case .error: L("Error")
        case .running: L("In progress")
        case .unknown: L("No status yet")
        }
    }

    static func tint(_ state: PluginState) -> Color {
        switch state {
        case .ok: Theme.green
        case .warning: Theme.orange
        case .error: Theme.red
        case .running: Theme.blue
        case .unknown: Theme.faint
        }
    }

    static func symbol(_ state: PluginState) -> String {
        switch state {
        case .ok: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        case .running: "arrow.triangle.2.circlepath"
        case .unknown: "questionmark.circle"
        }
    }

    /// Why Railside shows this state, when it overrides the script.
    static func reason(_ reason: PluginEvaluation.Reason) -> String {
        switch reason {
        case .manifestUnreadable(let detail): L("manifest.json is unreadable: %@", detail)
        case .statusUnreadable(let detail): L("status.json is unreadable: %@", detail)
        case .noStatus: L("Waiting for the first status.json.")
        case .stale(let hours): L("No run for %@.", Format.duration(TimeInterval(hours) * 3600))
        case .stuck(let hours): L("Running for %@: the script may have stopped.", Format.duration(TimeInterval(hours) * 3600))
        }
    }

    /// One line: the problem if there is one, otherwise the script's summary.
    static func headline(_ plugin: Plugin, _ evaluation: PluginEvaluation) -> String {
        if let reason = evaluation.reason { return Self.reason(reason) }
        if let issue = plugin.status?.issues?.first(where: { $0.severity == .error }) ?? plugin.status?.issues?.first,
           evaluation.state == .error || evaluation.state == .warning {
            return issue.message
        }
        return plugin.status?.summary ?? stateLabel(evaluation.state)
    }

    static func lastRunLine(_ plugin: Plugin, _ evaluation: PluginEvaluation, now: Date) -> String? {
        guard let status = plugin.status else { return nil }
        if status.state == .running, let started = status.startedAt {
            return L("Started %@ ago", Format.duration(now.timeIntervalSince(started)))
        }
        guard let lastRun = evaluation.lastRun else { return nil }
        var line = L("Last run %@ ago", Format.duration(now.timeIntervalSince(lastRun)))
        if let started = status.startedAt, let finished = status.finishedAt, finished >= started {
            line += " · " + L("took %@", Format.duration(finished.timeIntervalSince(started)))
        }
        return line
    }
}

// MARK: - Panel

private struct PluginPanel: View {
    let store: PluginStore
    let pluginID: String
    let state: NotchState
    /// Action waiting for the user's permission (shown inline, the panel never opens a dialog).
    @State private var pending: PluginAction?

    var body: some View {
        if let plugin = store.plugin(pluginID) {
            let evaluation = plugin.evaluate(now: store.now)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    if let scheduled = plugin.scheduledAction, store.needsSchedulePermission(plugin),
                       let every = plugin.manifest?.schedule?.interval {
                        PermissionCard(action: scheduled, directory: plugin.directory.path,
                                       title: L("Allow “%@” to run this every %@?", plugin.name, Format.duration(every)),
                                       cancel: nil,
                                       allow: { store.allowSchedule(of: plugin) })
                    }
                    StatusCard(plugin: plugin, evaluation: evaluation, now: store.now)

                    if let issues = plugin.status?.issues, !issues.isEmpty {
                        SectionHeader(L("Issues"))
                        ForEach(Array(issues.enumerated()), id: \.offset) { _, issue in IssueRow(issue: issue) }
                    }

                    if let items = plugin.status?.items, !items.isEmpty {
                        SectionHeader(L("Details"))
                        VStack(spacing: 0) {
                            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(verbatim: item.label).font(.system(size: 12)).foregroundStyle(Theme.muted)
                                    Spacer(minLength: 8)
                                    Text(verbatim: item.value).font(.system(size: 12, weight: .medium))
                                        .multilineTextAlignment(.trailing).textSelection(.enabled)
                                }
                                .padding(.vertical, 7)
                                if index < items.count - 1 { Rectangle().fill(Theme.hairline).frame(height: 0.5) }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Theme.card))
                    }

                    if !plugin.actions.isEmpty || hasSettings(plugin) {
                        SectionHeader(L("Actions"))
                        if let pending {
                            PermissionCard(action: pending, directory: plugin.directory.path,
                                           cancel: { self.pending = nil },
                                           allow: {
                                               store.allow(pending, of: plugin)
                                               store.perform(pending, of: plugin)
                                               self.pending = nil
                                           })
                        }
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                            ForEach(plugin.actions) { action in
                                ActionButton(action: action, busy: isBusy(action, plugin)) {
                                    if store.isAllowed(action, of: plugin) {
                                        store.perform(action, of: plugin)
                                    } else {
                                        pending = action
                                    }
                                }
                            }
                            if hasSettings(plugin) {
                                ActionButton(action: PluginAction(id: "settings", title: L("Settings"), symbol: "slider.horizontal.3"),
                                             busy: false) {
                                    PluginCatalogStore.shared.editingSettings = plugin.id
                                    state.openSettings(page: "plugins")
                                }
                            }
                        }
                    }

                    if let failure = store.actionErrors[plugin.id] {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Theme.red)
                            Text(failure.message).font(.system(size: 11.5)).foregroundStyle(Theme.text)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            if let log = failure.log {
                                PillButton(title: L("Open log")) { NSWorkspace.shared.open(log) }
                            }
                        }
                        .card(padding: 10)
                    }

                    HStack(spacing: 6) {
                        Text(verbatim: Format.abbreviatingHome(plugin.directory.path))
                            .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Theme.faint)
                            .lineLimit(1).truncationMode(.middle)
                        Spacer()
                        IconButton(symbol: "folder", help: L("Show the plugin folder")) {
                            NSWorkspace.shared.activateFileViewerSelecting([plugin.directory])
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 8)
                }
            }
        } else {
            EmptyStateView(symbol: "puzzlepiece.extension", title: L("Plugin not found"),
                           message: L("Its folder was removed from %@.", Format.abbreviatingHome(PluginStorage.root.path)))
        }
    }

    private func hasSettings(_ plugin: Plugin) -> Bool { !(plugin.manifest?.settings ?? []).isEmpty }

    private func isBusy(_ action: PluginAction, _ plugin: Plugin) -> Bool {
        action.command != nil && store.isRunning(plugin)
    }
}

private struct StatusCard: View {
    let plugin: Plugin
    let evaluation: PluginEvaluation
    let now: Date

    var body: some View {
        let tint = PluginText.tint(evaluation.state)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: PluginText.symbol(evaluation.state))
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 3) {
                    Text(PluginText.stateLabel(evaluation.state)).font(.system(size: 15, weight: .semibold))
                    if let summary = plugin.status?.summary, !summary.isEmpty {
                        Text(verbatim: summary).font(.system(size: 12)).foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let line = PluginText.lastRunLine(plugin, evaluation, now: now) {
                        Text(line).font(.system(size: 11)).foregroundStyle(Theme.faint)
                    }
                }
                Spacer(minLength: 0)
            }
            if evaluation.state == .running, let progress = plugin.status?.progress {
                UsageBar(fraction: progress, tint: Theme.blue, height: 4)
            }
            if let reason = evaluation.reason, reason != .noStatus {
                Label(PluginText.reason(reason), systemImage: "clock.badge.exclamationmark")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(tint)
                    .fixedSize(horizontal: false, vertical: true)
            } else if evaluation.reason == .noStatus {
                Text(PluginText.reason(.noStatus)).font(.system(size: 11.5)).foregroundStyle(Theme.muted)
            }
        }
        .card()
    }
}

private struct IssueRow: View {
    let issue: PluginStatus.Issue

    var body: some View {
        let tint: Color = switch issue.severity {
        case .error: Theme.red
        case .warning: Theme.orange
        case .info: Theme.blue
        }
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(tint).frame(width: 7, height: 7).padding(.top, 5)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: issue.message).font(.system(size: 12.5, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                if let fix = issue.fix, !fix.isEmpty {
                    (Text(L("How to fix: ")).foregroundStyle(Theme.faint) + Text(verbatim: fix).foregroundStyle(Theme.muted))
                        .font(.system(size: 11.5))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            Spacer(minLength: 0)
        }
        .card(padding: 11)
    }
}

private struct ActionButton: View {
    let action: PluginAction
    let busy: Bool
    let run: () -> Void
    @State private var armed = false
    @State private var hovering = false

    var body: some View {
        Button {
            if action.confirm == true && !armed {
                armed = true
                Task {
                    try? await Task.sleep(for: .seconds(3))
                    armed = false
                }
            } else {
                armed = false
                run()
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: busy ? "hourglass" : (action.symbol ?? defaultSymbol))
                    .font(.system(size: 11.5, weight: .semibold))
                    .frame(width: 16)
                Text(verbatim: armed ? L("Confirm?") : (busy ? L("Running…") : action.title))
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(armed ? Theme.orange : Theme.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(armed ? Theme.orange.opacity(0.18) : (hovering ? Theme.cardHover : Theme.card)))
            .contentShape(Rectangle())
            .animation(Motion.hover, value: armed)
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .opacity(busy ? 0.55 : 1)
        .onHover { hovering = $0 }
    }

    private var defaultSymbol: String {
        if action.command != nil { return "play.fill" }
        if action.reveal != nil { return "folder" }
        return "arrow.up.forward.square"
    }
}

private struct PermissionCard: View {
    let action: PluginAction
    var directory: String = ""
    var title: String? = nil
    let cancel: (() -> Void)?
    let allow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title ?? (action.command != nil ? L("Allow “%@” to run this command?", action.title)
                                                  : L("Allow “%@” to open this?", action.title)))
                .font(.system(size: 12.5, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: action.displayCommand(directory: directory))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.text)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(9)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.black.opacity(0.5)))
            Text(L("It runs as you, without a shell. If the plugin changes this command, Railside asks again."))
                .font(.system(size: 11)).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Spacer()
                if let cancel { PillButton(title: L("Cancel"), action: cancel) }
                Button(action: allow) {
                    Text(action.command != nil ? L("Allow and run") : L("Allow and open"))
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Theme.purple))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Theme.purple.opacity(0.14)))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Theme.purple.opacity(0.5), lineWidth: 1))
    }
}
