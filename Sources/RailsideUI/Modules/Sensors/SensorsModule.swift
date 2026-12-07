import RailsideCore
import SwiftUI

struct SensorsModule: NotchModule {
    let id = "sensors"
    var title: String { L("Temperatures & sensors") }
    var tabTitle: String { L("Sensors") }
    let symbol = "thermometer.medium"

    func gauges(_ context: ModuleContext) -> [RailGauge] {
        let temperature = context.store.snapshot?.thermal.cpu
        return [RailGauge(id: "temp", moduleID: id, symbol: symbol,
                          value: ((temperature ?? 30) - 30) / 70,
                          label: temperature.map(Format.temperature) ?? "–",
                          caption: "temp", tint: temperature.map(Theme.temperature) ?? Theme.faint,
                          tooltip: tooltip(context))]
    }

    private func tooltip(_ context: ModuleContext) -> [TooltipItem] {
        guard let snapshot = context.store.snapshot else { return [TooltipItem(L("Temperatures & sensors"))] }
        var details = [L("Thermal state %@", snapshot.thermalLevel.label.lowercased())]
        if let fan = snapshot.fans.first { details.append("\(Int(fan.rpm.rounded())) rpm") }
        if let watts = snapshot.systemPower { details.append(String(format: "%.0f W", watts)) }
        let title = snapshot.thermal.cpu.map { "CPU \(Format.temperature($0))C" } ?? L("Temperatures & sensors")
        return [TooltipItem(title, detail: details.joined(separator: " · "),
                            tint: snapshot.thermal.cpu.map(Theme.temperature) ?? Theme.faint)]
    }

    func content(_ context: ModuleContext) -> AnyView {
        AnyView(SensorsView(context: context))
    }
}

private struct SensorsView: View {
    let context: ModuleContext
    @State private var showAll = false

    var body: some View {
        if let snapshot = context.store.snapshot {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        TemperatureDial(celsius: snapshot.thermal.cpu, max: snapshot.thermal.cpuMax)
                            .frame(maxWidth: .infinity)
                            .card()
                        VStack(alignment: .leading, spacing: 10) {
                            info(L("Thermal state"), snapshot.thermalLevel.label,
                                 color: snapshot.thermalLevel == .nominal ? Theme.green : Theme.orange)
                            if let watts = snapshot.systemPower {
                                info(L("System power"), String(format: "%.1f W", watts))
                            } else {
                                info(L("Cores"), "\(snapshot.machine.performanceCores)P + \(snapshot.machine.efficiencyCores)E")
                            }
                            if let battery = snapshot.battery {
                                info(L("Battery"), "\(battery.chargePercent)%\(battery.isCharging ? " ⚡︎" : "") · " + L("health %@", battery.healthPercent.map { "\($0)%" } ?? L("n/a")))
                            } else {
                                info("Uptime", Format.duration(ProcessInfo.processInfo.systemUptime))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                    .fixedSize(horizontal: false, vertical: true)

                    SectionHeader(L("Sensors"))
                    VStack(spacing: 2) {
                        ForEach(summaryRows(snapshot), id: \.0) { row in
                            SensorBar(label: row.0, celsius: row.1)
                        }
                        if snapshot.sensors.isEmpty {
                            Text(L("No temperature sensors available on this Mac."))
                                .font(.system(size: 11.5)).foregroundStyle(Theme.muted).padding(.vertical, 8)
                        }
                    }
                    .card(padding: 10)

                    if !snapshot.fans.isEmpty {
                        SectionHeader(L("Fans"))
                        VStack(spacing: 2) {
                            ForEach(snapshot.fans) { fan in
                                FanRow(fan: fan, count: snapshot.fans.count)
                            }
                        }
                        .card(padding: 10)
                    }

                    SectionHeader(title: L("CPU history")) {
                        Text(Lp("1 sample", "%ld samples", context.store.temperatureHistory.values.count))
                            .font(.system(size: 10.5)).foregroundStyle(Theme.faint)
                    }
                    Sparkline(values: context.store.temperatureHistory.values, tint: Theme.yellow, range: 30...100)
                        .frame(height: 46)
                        .card(padding: 10)

                    if !snapshot.sensors.isEmpty {
                        Button {
                            showAll.toggle()
                        } label: {
                            HStack {
                                Text(showAll ? L("Hide raw sensors") : L("All sensors (%ld)", snapshot.sensors.count))
                                Image(systemName: showAll ? "chevron.up" : "chevron.down")
                            }
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.link)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 4)
                        .padding(.top, 6)

                        if showAll {
                            VStack(spacing: 0) {
                                ForEach(snapshot.sensors) { sensor in
                                    HStack {
                                        Text(sensor.name).foregroundStyle(Theme.muted)
                                        Spacer()
                                        Text(String(format: "%.1f °C", sensor.celsius)).monospacedDigit()
                                    }
                                    .font(.system(size: 11))
                                    .padding(.vertical, 2.5)
                                }
                            }
                            .card(padding: 10)
                        }
                    }
                }
            }
        } else {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func info(_ label: String, _ value: String, color: Color = Theme.text) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 10.5)).foregroundStyle(Theme.muted)
            Text(value).font(.system(size: 14, weight: .semibold)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func summaryRows(_ snapshot: SystemSnapshot) -> [(String, Double)] {
        let t = snapshot.thermal
        var rows: [(String, Double)] = []
        if let v = t.cpu { rows.append((L("CPU (average)"), v)) }
        if let v = t.cpuMax, v != t.cpu { rows.append((L("CPU (hottest core)"), v)) }
        if let v = t.gpu { rows.append(("GPU", v)) }
        if let v = t.soc { rows.append(("SoC", v)) }
        if let v = t.storage { rows.append(("SSD", v)) }
        if let v = t.battery ?? snapshot.battery?.temperature { rows.append((L("Battery"), v)) }
        return rows
    }
}

private struct TemperatureDial: View {
    let celsius: Double?
    let max: Double?

    var body: some View {
        let fraction = ((celsius ?? 30) - 30) / 70
        ZStack {
            Circle()
                .trim(from: 0, to: 0.5)
                .stroke(Theme.track, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(180))
            Circle()
                .trim(from: 0, to: 0.5 * Swift.max(0, Swift.min(1, fraction)))
                .stroke(AngularGradient(colors: [Theme.green, Theme.yellow, Theme.orange, Theme.red],
                                        center: .center, startAngle: .degrees(0), endAngle: .degrees(180)), // local coords, before rotation
                        style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(180))
                .animation(Motion.value, value: fraction)
            VStack(spacing: 0) {
                Text(celsius.map(Format.temperature) ?? L("n/a")).font(.system(size: 28, weight: .bold)).monospacedDigit()
                Text(max.map { "CPU · max \(Format.temperature($0))" } ?? "CPU").font(.system(size: 10.5)).foregroundStyle(Theme.muted)
            }
            .offset(y: -6)
        }
        .frame(width: 130, height: 130)
        .padding(.bottom, -44)
    }
}

private struct FanRow: View {
    let fan: FanReading
    let count: Int

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "fan")
                .foregroundStyle(Theme.muted)
                .frame(width: 16)
            Text(count == 1 ? L("Fan") : L("Fan %ld", fan.id + 1))
                .foregroundStyle(Theme.muted)
                .frame(width: 106, alignment: .leading)
            UsageBar(fraction: fan.fraction, tint: fan.fraction > 0.7 ? Theme.orange : Theme.teal, height: 5)
            Text(verbatim: "\(Int(fan.rpm.rounded())) rpm")
                .fontWeight(.semibold)
                .monospacedDigit()
                .frame(width: 70, alignment: .trailing)
        }
        .font(.system(size: 12))
        .padding(.vertical, 4)
        .notchTooltip(fan.maxRPM.map { "min \(Int(fan.minRPM ?? 0)) · max \(Int($0)) rpm" } ?? "")
    }
}

private struct SensorBar: View {
    let label: String
    let celsius: Double

    var body: some View {
        HStack(spacing: 8) {
            Text(label).foregroundStyle(Theme.muted).frame(width: 130, alignment: .leading)
            UsageBar(fraction: (celsius - 20) / 80, tint: Theme.temperature(celsius), height: 5)
            Text(String(format: "%.0f °C", celsius)).fontWeight(.semibold).monospacedDigit().frame(width: 46, alignment: .trailing)
        }
        .font(.system(size: 12))
        .padding(.vertical, 4)
    }
}
