import RailsideCore
import SwiftUI

struct HealthModule: NotchModule {
    let id = "health"
    var title: String { L("System health") }
    var tabTitle: String { L("Health") }
    let symbol = "waveform.path.ecg"

    func gauges(_ context: ModuleContext) -> [RailGauge] {
        let score = context.store.snapshot?.health.score
        return [RailGauge(id: "health", moduleID: id, symbol: symbol,
                          value: Double(score ?? 0) / 100, label: score.map(String.init) ?? "–",
                          caption: L("health"), tint: Theme.score(score ?? 100),
                          tooltip: context.store.snapshot.map { snapshot in
                              [TooltipItem("\(L("Health")) \(snapshot.health.score)/100 · \(snapshot.health.grade.label)",
                                           detail: snapshot.health.headline, tint: Theme.score(snapshot.health.score))]
                          })]
    }

    func content(_ context: ModuleContext) -> AnyView {
        AnyView(HealthView(context: context))
    }
}

private struct HealthView: View {
    let context: ModuleContext

    var body: some View {
        if let snapshot = context.store.snapshot {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    hero(snapshot)
                    tiles(snapshot)
                    SectionHeader(title: L("Memory")) {
                        Text(L("pressure: %@", snapshot.pressure.label))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(snapshot.pressure == .normal ? Theme.muted : Theme.orange)
                    }
                    memory(snapshot)
                    if !snapshot.health.issues.isEmpty {
                        SectionHeader(L("Suggestions"))
                        ForEach(snapshot.health.issues) { issue in
                            IssueRow(issue: issue) { action in context.state.navigate(to: action) }
                        }
                    }
                }
            }
        } else {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func hero(_ snapshot: SystemSnapshot) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RingGauge(value: Double(snapshot.health.score) / 100, tint: Theme.score(snapshot.health.score),
                          lineWidth: 8, size: 84)
                VStack(spacing: 0) {
                    Text(verbatim: "\(snapshot.health.score)").font(.system(size: 26, weight: .bold)).monospacedDigit()
                    Text(verbatim: "/ 100").font(.system(size: 10)).foregroundStyle(Theme.muted)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "\(snapshot.health.grade.label) — \(snapshot.health.headline.lowercasedFirst)")
                    .font(.system(size: 14.5, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(summary(snapshot))
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .card()
    }

    private func summary(_ snapshot: SystemSnapshot) -> String {
        var parts: [String] = []
        if snapshot.swap.used > 0 { parts.append(L("Swap %@", Format.bytes(snapshot.swap.used))) }
        let servers = snapshot.devServers
        if !servers.isEmpty {
            let memory = servers.reduce(UInt64(0)) { $0 + $1.memory }
            parts.append(servers.count == 1 ? L("1 dev server · %@", Format.bytes(memory)) : L("%ld dev servers · %@", servers.count, Format.bytes(memory)))
        }
        parts.append(L("Thermal state %@", snapshot.thermalLevel.label.lowercased()))
        return parts.joined(separator: " · ")
    }

    private func tiles(_ snapshot: SystemSnapshot) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)
        return LazyVGrid(columns: columns, spacing: 6) {
            StatTile(label: "CPU", value: Format.percent(snapshot.cpu.total),
                     dot: Theme.level(snapshot.cpu.total, warn: 0.6, bad: 0.85))
            StatTile(label: L("Memory"), value: Format.bytes(snapshot.memory.used).replacingOccurrences(of: " GB", with: ""),
                     unit: "/ \(Format.bytes(snapshot.memory.total, fractionDigits: 0))",
                     dot: Theme.level(snapshot.memory.usedFraction, warn: 0.75, bad: 0.9))
            StatTile(label: "Swap", value: Format.bytes(snapshot.swap.used),
                     dot: snapshot.swap.used > 4 << 30 ? Theme.red : snapshot.swap.used > 1 << 30 ? Theme.orange : Theme.green)
            StatTile(label: "CPU temp", value: snapshot.thermal.cpu.map { "\(Int($0.rounded()))" } ?? L("n/a"),
                     unit: snapshot.thermal.cpu == nil ? nil : "°C",
                     dot: snapshot.thermal.cpu.map(Theme.temperature) ?? Theme.faint)
            if let disk = snapshot.disk {
                StatTile(label: L("Disk"), value: Format.bytes(disk.available, fractionDigits: 0), unit: L("free"),
                         dot: disk.freeFraction < 0.1 ? Theme.red : disk.freeFraction < 0.2 ? Theme.orange : Theme.green)
            }
            if let battery = snapshot.battery {
                StatTile(label: L("Battery"), value: "\(battery.healthPercent ?? battery.chargePercent)%",
                         unit: battery.cycleCount.map { L("· %ld cycles", $0) },
                         dot: (battery.healthPercent ?? 100) < 80 ? Theme.orange : Theme.green)
            } else {
                StatTile(label: "Uptime", value: Format.duration(ProcessInfo.processInfo.systemUptime), dot: Theme.blue)
            }
        }
    }

    private func memory(_ snapshot: SystemSnapshot) -> some View {
        let m = snapshot.memory
        let segments: [(String, UInt64, Color)] = [
            ("App", m.app, Theme.orange), ("Wired", m.wired, Theme.red),
            (L("Compressed"), m.compressed, Theme.purple), ("Cache", m.cached, Theme.blue),
            (L("Free"), m.free, Color.white.opacity(0.18)),
        ]
        let total = Double(max(m.total, 1))
        return VStack(alignment: .leading, spacing: 8) {
            GeometryReader { proxy in
                HStack(spacing: 2) {
                    ForEach(segments, id: \.0) { segment in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(segment.2)
                            .frame(width: max(0, proxy.size.width * Double(segment.1) / total - 2))
                    }
                }
            }
            .frame(height: 10)
            .clipShape(RoundedRectangle(cornerRadius: 5))

            HStack(spacing: 8) {
                ForEach(segments, id: \.0) { segment in
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2).fill(segment.2).frame(width: 7, height: 7)
                        Text(verbatim: "\(segment.0) \(Format.bytesCompact(segment.1))").lineLimit(1).fixedSize()
                    }
                }
            }
            .font(.system(size: 10))
            .foregroundStyle(Theme.muted)

            Sparkline(values: context.store.memoryHistory.values, tint: Theme.orange, range: 0...1)
                .frame(height: 40)
            HStack {
                Text(L("memory used · last %ld samples", context.store.memoryHistory.values.count))
                Spacer()
                Text(L("now"))
            }
            .font(.system(size: 9.5))
            .foregroundStyle(Theme.faint)
        }
        .card()
    }
}

private struct IssueRow: View {
    let issue: HealthIssue
    let navigate: (HealthAction) -> Void

    var body: some View {
        let tint = Theme.severity(issue.severity)
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(issue.title).font(.system(size: 12, weight: .semibold))
                Text(issue.detail).font(.system(size: 11)).foregroundStyle(Theme.muted)
            }
            Spacer()
            if let action = issue.action {
                PillButton(title: action == .devServers ? L("Review") : L("Details")) { navigate(action) }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: [tint.opacity(0.16), tint.opacity(0.04)], startPoint: .leading, endPoint: .trailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(tint.opacity(0.25), lineWidth: 0.5))
    }

    private var icon: String {
        switch issue.action {
        case .devServers: "chevron.left.forwardslash.chevron.right"
        case .processes: "memorychip"
        case .sensors: "thermometer.medium"
        case .storage: "internaldrive"
        case nil: "battery.75percent"
        }
    }
}

private extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
