import RailsideCore
import SwiftUI

struct DevServersModule: NotchModule {
    let id = "dev"
    var title: String { L("Dev servers & ports") }
    let tabTitle = "Dev"
    let symbol = "chevron.left.forwardslash.chevron.right"

    func gauges(_ context: ModuleContext) -> [RailGauge] {
        let servers = context.store.snapshot?.devServers ?? []
        let memory = servers.reduce(UInt64(0)) { $0 + $1.memory }
        let total = Double(context.store.snapshot?.memory.total ?? 1)
        return [RailGauge(id: "dev", moduleID: id, symbol: symbol,
                          value: Double(memory) / max(total, 1) * 2.5, // 40% of RAM = full ring
                          label: servers.isEmpty ? "0" : Format.bytesCompact(memory),
                          caption: "dev", tint: Theme.teal, badge: servers.count,
                          tooltip: [tooltip(servers, memory: memory, now: context.store.snapshot?.timestamp ?? Date())])]
    }

    private func tooltip(_ servers: [DevServer], memory: UInt64, now: Date) -> TooltipItem {
        guard !servers.isEmpty else { return TooltipItem(L("No dev servers running"), tint: Theme.teal) }
        let idle = servers.filter { $0.isIdle(at: now) }.count
        let ports = servers.flatMap(\.ports).prefix(4).map { ":\($0)" }.joined(separator: " ")
        let detail = [ports.isEmpty ? nil : ports, idle > 0 ? Lp("1 idle", "%ld idle", idle) : nil].compactMap { $0 }.joined(separator: " · ")
        return TooltipItem(servers.count == 1 ? L("1 dev server · %@", Format.bytes(memory)) : L("%ld dev servers · %@", servers.count, Format.bytes(memory)),
                           detail: detail.isEmpty ? nil : detail, tint: Theme.teal)
    }

    func content(_ context: ModuleContext) -> AnyView {
        AnyView(DevServersView(context: context))
    }
}

private struct DevServersView: View {
    let context: ModuleContext

    var body: some View {
        let snapshot = context.store.snapshot
        let servers = snapshot?.devServers ?? []
        let now = snapshot?.timestamp ?? Date()
        let idle = servers.filter { $0.isIdle(at: now) }

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    StatTile(label: L("Running"), value: "\(servers.count)")
                    StatTile(label: L("Total RAM"), value: Format.bytes(servers.reduce(0) { $0 + $1.memory }))
                    StatTile(label: L("Idle ≥ %ld min", Int(DevDefaults.idleThreshold / 60)), value: "\(idle.count)",
                             valueColor: idle.isEmpty ? Theme.text : Theme.orange)
                }

                SectionHeader(title: L("Dev servers")) {
                    if !idle.isEmpty {
                        ConfirmButton(title: L("Stop idle (%ld)", idle.count), confirmTitle: L("Confirm?")) {
                            context.store.terminateIdle()
                        }
                    }
                }

                if servers.isEmpty {
                    EmptyStateView(symbol: "chevron.left.forwardslash.chevron.right",
                                   title: L("No dev servers running"),
                                   message: L("Start next dev, vite, nuxt, astro… and it shows up here with its port, RAM and project."))
                } else {
                    ForEach(servers) { server in
                        DevServerRow(server: server, now: now,
                                     isTerminating: server.pids.contains { context.store.terminating.contains($0) }) {
                            context.store.terminate(server)
                        }
                    }
                }

                if context.state.settings.showOtherPorts, let listeners = snapshot?.listeners, !listeners.isEmpty {
                    SectionHeader(L("Other listening ports"))
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                        ForEach(listeners) { listener in
                            Button { SystemActions.openLocalhost(port: listener.port) } label: {
                                HStack(spacing: 8) {
                                    Text(verbatim: ":\(listener.port)")
                                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(Theme.link)
                                    Text(listener.processName).font(.system(size: 11.5)).lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.card))
                            }
                            .buttonStyle(.plain)
                            .notchTooltip(L("Open http://localhost:%ld · pid %ld", Int(listener.port), Int(listener.pid)))
                        }
                    }
                }
            }
        }
    }
}

private struct DevServerRow: View {
    let server: DevServer
    let now: Date
    let isTerminating: Bool
    let terminate: () -> Void
    @State private var hovering = false

    var body: some View {
        let idleFor = server.idleDuration(at: now)
        let isIdle = server.isIdle(at: now)
        let badge = Theme.framework(server.framework)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(badge.badge)
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(badge.foreground)
                    .frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(badge.background))
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(server.project.displayName).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        if server.mode != .unknown {
                            Text(server.mode.label)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(Theme.muted)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.white.opacity(0.08)))
                        }
                    }
                    Text(Format.abbreviatingHome(server.project.path))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(Theme.faint)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 4)
                if hovering {
                    HStack(spacing: 4) {
                        if let port = server.ports.first {
                            IconButton(symbol: "safari", help: L("Open localhost:%ld", Int(port))) { SystemActions.openLocalhost(port: port) }
                        }
                        IconButton(symbol: "folder", help: L("Open in Finder")) { SystemActions.openInFinder(server.project.path) }
                        IconButton(symbol: "curlybraces", help: L("Open in %@", SystemActions.editorName)) { SystemActions.openInEditor(server.project.path) }
                        IconButton(symbol: "terminal", help: L("Open in Terminal")) { SystemActions.openInTerminal(server.project.path) }
                        IconButton(symbol: "xmark", help: L("Stop (SIGTERM, then SIGKILL)"), tint: Theme.red, action: terminate)
                    }
                } else {
                    HStack(spacing: 4) {
                        ForEach(server.ports.prefix(2), id: \.self) { port in
                            Button { SystemActions.openLocalhost(port: port) } label: {
                                Text(verbatim: ":\(port)")
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Theme.link)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(RoundedRectangle(cornerRadius: 7).fill(Theme.blue.opacity(0.16)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    Circle().fill(isIdle ? Theme.orange : Theme.green).frame(width: 6, height: 6)
                    Text(statusText(isIdle: isIdle, idleFor: idleFor))
                }
                if let branch = server.gitBranch {
                    Label(branch, systemImage: "arrow.triangle.branch").lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(verbatim: "\(Format.bytes(server.memory)) · \(Format.cpu(server.cpuPercent))")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .monospacedDigit()
            }
            .font(.system(size: 11))
            .foregroundStyle(Theme.muted)

            UsageBar(fraction: Double(server.memory) / Double(3 << 30), tint: isIdle ? Theme.orange : Theme.teal)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(hovering ? Theme.cardHover : Theme.card))
        .opacity(isTerminating ? 0.4 : 1)
        .onHover { hovering = $0 }
        .notchTooltip(TooltipContent(items: [TooltipItem(server.command, detail: L("%ld processes · pid %ld", server.pids.count, Int(server.rootPID)))], delay: 0.8))
        .contextMenu {
            ForEach(server.ports, id: \.self) { port in
                Button(L("Open localhost:%ld", Int(port))) { SystemActions.openLocalhost(port: port) }
            }
            Button(L("Open in Finder")) { SystemActions.openInFinder(server.project.path) }
            Button(L("Open in %@", SystemActions.editorName)) { SystemActions.openInEditor(server.project.path) }
            Button(L("Open in Terminal")) { SystemActions.openInTerminal(server.project.path) }
            Button(L("Copy path")) { SystemActions.copyPath(server.project.path) }
            Divider()
            Button(L("Stop server"), role: .destructive, action: terminate)
        }
    }

    private func statusText(isIdle: Bool, idleFor: TimeInterval) -> String {
        if isTerminating { return L("stopping…") }
        if isIdle { return L("idle for %@", Format.duration(idleFor)) }
        if let start = server.startDate { return L("active · started %@ ago", Format.duration(now.timeIntervalSince(start))) }
        return L("active")
    }
}
