import Darwin
import Foundation
import RailsideCore

// railside — terminal companion of Railside.
//   railside [ls]        dev servers (project, port, RAM, idle time)
//   railside ports       every listening TCP port of your processes
//   railside top [n]     apps by memory
//   railside health      health score, memory, swap, temperatures
//   railside sensors     raw temperature sensors, fans, power
//   railside kill <port> terminate the dev server listening on <port>
//   --json                machine readable output (ls only)

let arguments = Array(CommandLine.arguments.dropFirst())
let command = arguments.first { !$0.hasPrefix("-") } ?? "ls"
let wantsJSON = arguments.contains("--json")

func pad(_ text: String, _ width: Int) -> String {
    text.count >= width ? String(text.prefix(width)) : text + String(repeating: " ", count: width - text.count)
}

let usage = "Usage: railside [ls|ports|top [n]|health|sensors|kill <port>] [--json]"
if command == "help" || arguments.contains("--help") || arguments.contains("-h") {
    print(usage)
    exit(0)
}

let sampler = SystemSampler()
_ = await sampler.sample()                         // prime CPU deltas
try? await Task.sleep(for: .milliseconds(800))
let snapshot = await sampler.sample()

switch command {
case "ls", "dev":
    if wantsJSON {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(snapshot.devServers)
        print(String(decoding: data, as: UTF8.self))
        break
    }
    if snapshot.devServers.isEmpty {
        print("No dev servers running.")
        break
    }
    print(pad("PROJECT", 30), pad("FRAMEWORK", 12), pad("PORTS", 14), pad("RAM", 9), pad("CPU", 6), pad("PID", 7), "COMMAND")
    for server in snapshot.devServers {
        let ports = server.ports.map { ":\($0)" }.joined(separator: " ")
        let framework = server.framework.displayName + (server.mode == .unknown ? "" : " " + server.mode.label)
        print(pad(server.project.displayName, 30), pad(framework, 12), pad(ports.isEmpty ? "—" : ports, 14),
              pad(Format.bytes(server.memory), 9), pad(Format.cpu(server.cpuPercent), 6),
              pad("\(server.rootPID)", 7), server.command)
        print("  ", Format.abbreviatingHome(server.project.path), server.gitBranch.map { "⎇ \($0)" } ?? "",
              "· \(server.pids.count) processes")
    }
    let total = snapshot.devServers.reduce(UInt64(0)) { $0 + $1.memory }
    print("\nTotal: \(snapshot.devServers.count) servers · \(Format.bytes(total))")

case "ports":
    var rows: [(UInt16, String, pid_t)] = snapshot.listeners.map { ($0.port, $0.processName, $0.pid) }
    for server in snapshot.devServers {
        rows += server.ports.map { ($0, "\(server.framework.displayName) · \(server.project.displayName)", server.rootPID) }
    }
    print(pad("PORT", 8), pad("PID", 8), "PROCESS")
    for row in rows.sorted(by: { $0.0 < $1.0 }) { print(pad(":\(row.0)", 8), pad("\(row.2)", 8), row.1) }

case "top":
    let count = arguments.dropFirst().compactMap { Int($0) }.first ?? 15
    print(pad("APP", 34), pad("MEMORY", 10), pad("CPU", 7), "PROCESSES")
    for group in snapshot.appGroups.prefix(count) {
        print(pad(group.name, 34), pad(Format.bytes(group.memory), 10), pad(Format.cpu(group.cpuPercent), 7), group.processCount)
    }

case "health":
    let m = snapshot.memory
    print("Health: \(snapshot.health.score)/100 (\(snapshot.health.grade.label)) — \(snapshot.health.headline)")
    print("Mac: \(snapshot.machine.chip) · \(Format.bytes(snapshot.machine.totalMemory)) · \(snapshot.processCount) processes")
    print("CPU: \(Format.percent(snapshot.cpu.total))   CPU temp: \(snapshot.thermal.cpu.map(Format.temperature) ?? "n/a")   Thermal state: \(snapshot.thermalLevel.label)")
    print("Memory: \(Format.bytes(m.used)) / \(Format.bytes(m.total))  (app \(Format.bytes(m.app)), wired \(Format.bytes(m.wired)), compressed \(Format.bytes(m.compressed)), cached \(Format.bytes(m.cached)))")
    print("Swap: \(Format.bytes(snapshot.swap.used)) / \(Format.bytes(snapshot.swap.total))   Pressure: \(snapshot.pressure.label)")
    if let disk = snapshot.disk { print("Disk: \(Format.bytes(disk.available)) free of \(Format.bytes(disk.total))") }
    if let b = snapshot.battery {
        print("Battery: \(b.chargePercent)% · health \(b.healthPercent.map { "\($0)%" } ?? "n/a") · \(b.cycleCount ?? 0) cycles")
    }
    if let watts = snapshot.systemPower { print(String(format: "Power: %.1f W", watts)) }
    for issue in snapshot.health.issues { print(" • \(issue.title) — \(issue.detail)") }
    print(String(format: "(sampled in %.0f ms)", snapshot.sampleDuration * 1000))

case "sensors":
    for sensor in snapshot.sensors {
        print(pad(sensor.name, 34), pad(sensor.category.label, 12), String(format: "%.1f °C", sensor.celsius))
    }
    if snapshot.sensors.isEmpty { print("No temperature sensors available.") }
    for fan in snapshot.fans {
        print(pad("Fan \(fan.id + 1)", 34), pad("SMC", 12),
              String(format: "%.0f rpm (min %.0f, max %.0f)", fan.rpm, fan.minRPM ?? 0, fan.maxRPM ?? 0))
    }
    if let watts = snapshot.systemPower { print(pad("System power", 34), pad("SMC", 12), String(format: "%.1f W", watts)) }

case "kill":
    guard let port = arguments.dropFirst().compactMap({ UInt16($0) }).first else {
        print("Usage: railside kill <port>")
        exit(2)
    }
    if let server = snapshot.devServers.first(where: { $0.ports.contains(port) }) {
        print("Stopping \(server.project.displayName) (\(server.pids.count) processes, \(Format.bytes(server.memory)))…")
        await ProcessKiller.terminate(pids: server.pids, root: server.rootPID)
    } else if let listener = snapshot.listeners.first(where: { $0.port == port }) {
        print("Stopping \(listener.processName) (pid \(listener.pid))…")
        await ProcessKiller.terminate(pids: [listener.pid], root: listener.pid)
    } else {
        print("None of your processes is listening on :\(port)")
        exit(1)
    }

default:
    print(usage)
    exit(2)
}
