import AppKit
import RailsideCore
import SwiftUI

struct ProcessesModule: NotchModule {
    let id = "processes"
    var title: String { L("Processes") }
    let symbol = "list.bullet.rectangle"

    /// One ring for both: CPU outside, RAM inside; label "CPU · RAM" in their colors.
    func gauges(_ context: ModuleContext) -> [RailGauge] {
        guard let snapshot = context.store.snapshot else {
            return [RailGauge(id: "cpu-ram", moduleID: id, symbol: "cpu", value: 0, label: "–",
                              caption: "cpu · ram", tint: Theme.green,
                              inner: GaugeRing(value: 0, tint: Theme.green, label: "–"))]
        }
        let memoryTint: Color = switch snapshot.pressure {
        case .normal: Theme.level(snapshot.memory.usedFraction, warn: 0.8, bad: 0.95)
        case .warning: Theme.orange
        case .critical: Theme.red
        }
        let cpu = snapshot.cpu.total
        return [RailGauge(
            id: "cpu-ram", moduleID: id, symbol: "cpu", value: cpu,
            label: "\(Int((cpu * 100).rounded()))", caption: "cpu · ram",
            tint: Theme.level(cpu, warn: 0.6, bad: 0.85),
            inner: GaugeRing(value: snapshot.memory.usedFraction, tint: memoryTint,
                             label: "\(Int((snapshot.memory.usedFraction * 100).rounded()))"),
            tooltip: [
                TooltipItem("CPU \(Format.percent(cpu))",
                            detail: snapshot.appGroups.max { $0.cpuPercent < $1.cpuPercent }
                                .map { L("Top: %@ %@", $0.name, Format.cpu($0.cpuPercent)) },
                            tint: Theme.level(cpu, warn: 0.6, bad: 0.85)),
                TooltipItem("RAM \(Format.percent(snapshot.memory.usedFraction))",
                            detail: L("%@ used of %@", Format.bytes(snapshot.memory.used), Format.bytes(snapshot.memory.total))
                                + (snapshot.swap.used > 0 ? " · " + L("Swap %@", Format.bytes(snapshot.swap.used)) : ""),
                            tint: memoryTint),
            ]
        )]
    }

    func content(_ context: ModuleContext) -> AnyView {
        AnyView(ProcessesView(context: context))
    }
}

private enum SortKey: String, CaseIterable {
    case memory, cpu

    var label: String { self == .memory ? L("Memory") : "CPU" }
}

private struct ProcessesView: View {
    let context: ModuleContext
    @State private var sort: SortKey = .memory
    @State private var query = ""
    @State private var expanded: String?

    var body: some View {
        let groups = filteredGroups
        let maxValue = groups.map(value).max() ?? 1

        VStack(spacing: 8) {
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.faint)
                    TextField(L("Search app, process or PID"), text: $query)
                        .textFieldStyle(.plain)
                }
                .font(.system(size: 12))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.card))

                Picker("", selection: $sort) {
                    ForEach(SortKey.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 140)
            }

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 2) {
                    ForEach(groups) { group in
                        GroupRow(group: group, sort: sort, fraction: value(group) / max(maxValue, 0.0001),
                                 isExpanded: expanded == group.id) {
                            expanded = expanded == group.id ? nil : group.id
                        } terminate: {
                            quit(group)
                        }
                    }
                    if groups.isEmpty {
                        Text(L("No results")).font(.system(size: 12)).foregroundStyle(Theme.faint).padding(.top, 30)
                    }
                    Button(L("Open Activity Monitor")) { SystemActions.openActivityMonitor() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.link)
                        .padding(.top, 10)
                }
            }
        }
    }

    private var filteredGroups: [AppGroup] {
        let groups = context.store.snapshot?.appGroups ?? []
        let trimmed = query.trimmingCharacters(in: .whitespaces).lowercased()
        let filtered = trimmed.isEmpty ? groups : groups.filter { group in
            group.name.lowercased().contains(trimmed)
                || group.processes.contains { $0.name.lowercased().contains(trimmed) || "\($0.pid)" == trimmed }
        }
        return filtered.sorted { value($0) > value($1) }.prefix(40).map { $0 }
    }

    private func value(_ group: AppGroup) -> Double {
        sort == .memory ? Double(group.memory) : group.cpuPercent
    }

    private func quit(_ group: AppGroup) {
        if let bundle = group.bundlePath,
           let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleURL?.path == bundle }) {
            app.terminate()
        } else {
            context.store.terminate(group: group)
        }
    }
}

private struct GroupRow: View {
    let group: AppGroup
    let sort: SortKey
    let fraction: Double
    let isExpanded: Bool
    let toggle: () -> Void
    let terminate: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 10) {
                    AppIcon(bundlePath: group.bundlePath, name: group.name)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(group.name).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                            if group.processCount > 1 {
                                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                    .font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.faint)
                            }
                        }
                        Text(group.processCount == 1 ? L("1 process") : L("%ld processes", group.processCount))
                            .font(.system(size: 10.5)).foregroundStyle(Theme.faint)
                        UsageBar(fraction: fraction, tint: sort == .memory ? Theme.orange : Theme.green)
                    }
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(sort == .memory ? Format.bytes(group.memory) : Format.cpu(group.cpuPercent))
                            .font(.system(size: 12, weight: .semibold))
                        Text(sort == .memory ? "\(Format.cpu(group.cpuPercent)) CPU" : Format.bytes(group.memory))
                            .font(.system(size: 10.5)).foregroundStyle(Theme.faint)
                    }
                    .monospacedDigit()
                    .frame(minWidth: 66, alignment: .trailing)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(hovering ? Theme.card : .clear))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .contextMenu {
                Button(group.bundlePath == nil ? L("Stop processes") : L("Quit %@", group.name), role: .destructive, action: terminate)
                if let bundle = group.bundlePath {
                    Button(L("Show in Finder")) { SystemActions.revealInFinder(bundle) }
                }
            }

            if isExpanded {
                VStack(spacing: 0) {
                    ForEach(group.processes.prefix(12)) { process in
                        HStack {
                            Text(process.name).lineLimit(1).foregroundStyle(Theme.muted)
                            Text(verbatim: "\(process.pid)").font(.system(size: 10, design: .monospaced)).foregroundStyle(Theme.faint)
                            Spacer()
                            Text(verbatim: "\(Format.cpu(process.cpuPercent)) · \(Format.bytes(process.memory))").monospacedDigit()
                        }
                        .font(.system(size: 11))
                        .padding(.vertical, 3)
                    }
                    if group.processCount > 12 {
                        Text(L("+ %ld more", group.processCount - 12)).font(.system(size: 10.5)).foregroundStyle(Theme.faint)
                    }
                }
                .padding(.leading, 44)
                .padding(.trailing, 8)
                .padding(.bottom, 6)
            }
        }
    }
}

private struct AppIcon: View {
    let bundlePath: String?
    let name: String

    var body: some View {
        Group {
            if let bundlePath {
                Image(nsImage: NSWorkspace.shared.icon(forFile: bundlePath)).resizable()
            } else {
                Image(systemName: name.lowercased().contains("node") ? "hexagon" : "terminal")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.08)))
            }
        }
        .frame(width: 26, height: 26)
    }
}
