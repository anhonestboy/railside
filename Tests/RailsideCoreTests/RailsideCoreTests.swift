import Foundation
import Testing
@testable import RailsideCore

// MARK: - argv parsing

@Test func parsesProcArgs2Layout() {
    var bytes: [UInt8] = []
    var argc = Int32(3).littleEndian
    withUnsafeBytes(of: &argc) { bytes += $0 }
    bytes += Array("/usr/local/bin/node".utf8) + [0, 0, 0, 0]
    for arg in ["node", "/proj/node_modules/.bin/next", "dev"] { bytes += Array(arg.utf8) + [0] }
    bytes += Array("PATH=/usr/bin".utf8) + [0]

    #expect(ProcArgsParser.parse(bytes) == ["node", "/proj/node_modules/.bin/next", "dev"])
}

@Test func rejectsGarbageProcArgs() {
    #expect(ProcArgsParser.parse([0, 0]) == nil)
    #expect(ProcArgsParser.parse([0, 0, 0, 0, 0]) == nil)
}

// MARK: - framework detection

@Test(arguments: [
    (["node", "/p/node_modules/.bin/next", "dev"], "node", DevFramework.next),
    (["node", "/p/node_modules/next/dist/server/lib/start-server.js"], "node", .next),
    (["next-server (v15.1.0)"], "next-server (v1", .next),
    (["node", "/p/node_modules/.bin/vite"], "node", .vite),
    (["node", "/p/node_modules/vite/bin/vite.js", "--port", "5174"], "node", .vite),
    (["node", "/p/node_modules/.bin/nuxi", "dev"], "node", .nuxt),
    (["node", "/p/node_modules/.bin/astro", "dev"], "node", .astro),
    (["node", "/p/node_modules/.bin/storybook", "dev", "-p", "6006"], "node", .storybook),
    (["node", "/p/node_modules/@expo/cli/build/bin/cli", "start"], "node", .expo),
    (["node", "/p/node_modules/.bin/ng", "serve"], "node", .angular),
])
func detectsFrameworks(arguments: [String], name: String, expected: DevFramework) {
    #expect(DevFramework.detect(arguments: arguments, processName: name) == expected)
}

@Test func ignoresUnrelatedNodeProcesses() {
    #expect(DevFramework.detect(arguments: ["node", "/opt/homebrew/bin/agentflow-mcp"], processName: "node") == nil)
    #expect(DevFramework.detect(arguments: ["node", "server.js"], processName: "node") == nil)
}

@Test func summarizesCommands() {
    #expect(DevServerDetector.summarizeCommand(["/opt/homebrew/bin/node", "/x/lib/cli/npm-cli.js", "run", "dev"]) == "npm run dev")
    #expect(DevServerDetector.summarizeCommand(["node", "/p/node_modules/.bin/next", "dev"]) == "next dev")
}

// MARK: - process tree grouping

struct FakeResolver: ProjectResolving {
    var projects: [String: ProjectInfo]
    mutating func project(forDirectory directory: String) -> ProjectInfo? { projects[directory] }
}

private func proc(_ pid: Int32, _ ppid: Int32, _ name: String, mem: UInt64 = 100, cpu: Double = 0) -> ProcessRecord {
    ProcessRecord(pid: pid, ppid: ppid, uid: 501, name: name, path: "/usr/bin/\(name)", startSeconds: 1000,
                  memory: mem, cpuPercent: cpu, isOwnedByCurrentUser: true)
}

@Test func groupsNpmNextTreeIntoOneServer() {
    // Terminal zsh -> npm run dev -> sh -c next dev -> node next dev -> next-server (listens :3000)
    //                                                                -> esbuild worker
    let processes = [
        proc(10, 1, "zsh"),
        proc(20, 10, "node", mem: 50),
        proc(30, 20, "sh", mem: 1),
        proc(40, 30, "node", mem: 300, cpu: 1),
        proc(50, 40, "node", mem: 900, cpu: 3),
        proc(60, 50, "esbuild", mem: 40),
        proc(99, 1, "node", mem: 30), // unrelated MCP server, no project
    ]
    let project = ProjectInfo(path: "/Users/me/Dev/web", name: "web", repoRoot: "/Users/me/Dev/web")
    let details: [Int32: ProcessDetails] = [
        20: .init(arguments: ["node", "/x/npm-cli.js", "run", "dev"], cwd: "/Users/me/Dev/web"),
        40: .init(arguments: ["node", "/Users/me/Dev/web/node_modules/.bin/next", "dev"], cwd: "/Users/me/Dev/web"),
        50: .init(arguments: ["node", "/Users/me/Dev/web/node_modules/next/dist/server/lib/start-server.js"], cwd: "/Users/me/Dev/web"),
        99: .init(arguments: ["node", "/opt/homebrew/bin/agentflow-mcp"], cwd: "/"),
    ]
    var resolver = FakeResolver(projects: ["/Users/me/Dev/web": project])
    let servers = DevServerDetector.detect(processes: processes, details: details, ports: [50: [3000]], resolver: &resolver)

    #expect(servers.count == 1)
    let server = try! #require(servers.first)
    #expect(server.rootPID == 20)
    #expect(Set(server.pids) == [20, 30, 40, 50, 60])
    #expect(server.framework == .next)
    #expect(server.mode == .dev)
    #expect(server.ports == [3000])
    #expect(server.memory == 50 + 1 + 300 + 900 + 40)
    #expect(server.command == "npm run dev")
}

@Test func doesNotClimbIntoTerminalHostNode() {
    // An editor's node pty host (same cwd!) -> zsh -> vite. The host must not be part of the group.
    let processes = [proc(5, 1, "node"), proc(10, 5, "zsh"), proc(20, 10, "node", mem: 200)]
    let project = ProjectInfo(path: "/p", name: "p", repoRoot: nil)
    let details: [Int32: ProcessDetails] = [
        5: .init(arguments: ["node", "/Applications/Editor.app/pty-host.js"], cwd: "/p"),
        20: .init(arguments: ["node", "/p/node_modules/.bin/vite"], cwd: "/p"),
    ]
    var resolver = FakeResolver(projects: ["/p": project])
    let servers = DevServerDetector.detect(processes: processes, details: details, ports: [20: [5173]], resolver: &resolver)
    #expect(servers.map(\.rootPID) == [20])
}

@Test func genericNodeServerNeedsAPort() {
    let processes = [proc(20, 1, "node")]
    let details: [Int32: ProcessDetails] = [20: .init(arguments: ["node", "server.js"], cwd: "/p")]
    var resolver = FakeResolver(projects: ["/p": ProjectInfo(path: "/p", name: "api", repoRoot: nil)])
    #expect(DevServerDetector.detect(processes: processes, details: details, ports: [:], resolver: &resolver).isEmpty)
    let withPort = DevServerDetector.detect(processes: processes, details: details, ports: [20: [4000]], resolver: &resolver)
    #expect(withPort.first?.framework == .node)
}

// MARK: - misc

@Test func findsOutermostBundle() {
    #expect(AppGrouper.outermostBundle(in: "/Applications/Google Chrome.app/Contents/Frameworks/X.framework/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)") == "/Applications/Google Chrome.app")
    #expect(AppGrouper.outermostBundle(in: "/opt/homebrew/bin/node") == nil)
}

@Test func healthScorePenalizesSwapAndIdleServers() {
    let gib: UInt64 = 1_073_741_824
    let memory = MemoryStats(total: 32 * gib, app: 10 * gib, wired: 3 * gib, compressed: 1 * gib, cached: 8 * gib)
    let healthy = HealthEvaluator.evaluate(HealthInputs(
        cpu: .zero, memory: memory, swap: .init(total: 0, used: 0), pressure: .normal,
        cpuTemperature: 50, thermalLevel: .nominal, disk: .init(total: 1000 * gib, available: 400 * gib),
        battery: nil, devServers: [], topApp: nil))
    #expect(healthy.score == 100)
    #expect(healthy.grade == .excellent)

    let idle = DevServer(rootPID: 1, pids: [1], framework: .next, mode: .dev,
                         project: .init(path: "/p", name: "p", repoRoot: nil), gitBranch: nil, ports: [3000],
                         memory: 2 * gib, cpuPercent: 0, startSeconds: 0, command: "next dev",
                         lastActive: Date().addingTimeInterval(-3600), firstSeen: Date().addingTimeInterval(-7200))
    let stressed = HealthEvaluator.evaluate(HealthInputs(
        cpu: .zero, memory: memory, swap: .init(total: 8 * gib, used: 6 * gib), pressure: .warning,
        cpuTemperature: 50, thermalLevel: .nominal, disk: nil, battery: nil, devServers: [idle], topApp: nil))
    #expect(stressed.score < 75)
    #expect(stressed.issues.contains { $0.action == .devServers })
}

@Test func formatsDurations() {
    #expect(Format.duration(30) == "30 s")
    #expect(Format.duration(60 * 12) == "12 min")
    #expect(Format.duration(60 * 134) == "2 h 14 min")
    #expect(Format.duration(3600 * 27) == "1 d 3 h") // English is the default language
}

// MARK: - Tools

@Test(arguments: [
    ("2 + 2 * 3", 8.0), ("(2 + 2) * 3", 12.0), ("2^3^2", 512.0), ("-3 + 5", 2.0), ("10 / 4", 2.5),
    ("3,5 × 2", 7.0), ("15% * 200", 30.0), ("sqrt(16) + abs(-2)", 6.0), ("10 mod 3", 1.0), ("2pi", -1),
    ("round(pi)", 3.0), ("1e3", -1),
])
func calculatorEvaluates(input: String, expected: Double) {
    let result = Calculator.evaluate(input)
    if expected < 0 { #expect(result == nil) } else { #expect(result == expected) }
}

@Test func calculatorRejectsGarbageWithoutCrashing() {
    for input in ["", "2 +", "((1)", "1/0", "sqrt(-1)", "hello", "2 ** 3 )", "5 $ 3", "%", "log(0)"] {
        #expect(Calculator.evaluate(input) == nil, "\(input)")
    }
}

@Test func textTransforms() {
    #expect(TextTransform.camel.apply("Hello world_foo-bar") == "helloWorldFooBar")
    #expect(TextTransform.snake.apply("helloWorldFoo") == "hello_world_foo")
    #expect(TextTransform.kebab.apply("Hello World") == "hello-world")
    #expect(TextTransform.constant.apply("user id") == "USER_ID")
    #expect(TextTransform.base64Decode.apply(TextTransform.base64Encode.apply("Railside ✓")!) == "Railside ✓")
    #expect(TextTransform.urlEncode.apply("a b&c") == "a%20b%26c")
    #expect(TextTransform.jsonMinify.apply("{ \"b\": 1, \"a\": [1, 2] }") == "{\"b\":1,\"a\":[1,2]}" ||
            TextTransform.jsonMinify.apply("{ \"b\": 1, \"a\": [1, 2] }") == "{\"a\":[1,2],\"b\":1}")
    #expect(TextTransform.jsonPretty.apply("{oops") == nil)
    #expect(TextTransform.sha256.apply("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
}

@Test func loremIpsumIsDeterministic() {
    #expect(LoremIpsum.generate(5, .words).split(separator: " ").count == 5)
    #expect(LoremIpsum.generate(3, .words).hasPrefix("Lorem ipsum"))
    #expect(LoremIpsum.generate(2, .paragraphs) == LoremIpsum.generate(2, .paragraphs))
    #expect(LoremIpsum.generate(2, .paragraphs).components(separatedBy: "\n\n").count == 2)
}

@Test func timestampParsing() {
    #expect(TimestampTool.parse("0")?.date == Date(timeIntervalSince1970: 0))
    #expect(TimestampTool.parse("1700000000000")?.unixSeconds == "1700000000")
    #expect(TimestampTool.parse("2026-12-07T10:00:00Z")?.unixSeconds == "1796637600")
    #expect(TimestampTool.parse("not a date") == nil)
}

@Test func detectsModeFromRewrittenNpmTitle() {
    #expect(DevServerMode.detect(arguments: [["npm run dev"], ["node", "/p/node_modules/vite/bin/vite.js"]]) == .dev)
    #expect(DevServerMode.detect(arguments: [["node", "/p/node_modules/.bin/next", "build"]]) == .build)
}

@Test func comparesVersions() {
    #expect(VersionCompare.isNewer("0.1.2", than: "0.1.1"))
    #expect(VersionCompare.isNewer("0.10.0", than: "0.9.3"))
    #expect(VersionCompare.isNewer("1.0", than: "0.99.99"))
    #expect(!VersionCompare.isNewer("0.1.1", than: "0.1.1"))
    #expect(!VersionCompare.isNewer("0.1", than: "0.1.0"))
    #expect(!VersionCompare.isNewer("0.1.0", than: "0.2"))
}

@Test func holidaySeasonRunsFromDecember1ToJanuary7() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    func day(_ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
    }
    #expect(!HolidaySeason.isActive(on: day(11, 30), calendar: calendar))
    #expect(HolidaySeason.isActive(on: day(12, 1), calendar: calendar))
    #expect(HolidaySeason.isActive(on: day(12, 31), calendar: calendar))
    #expect(HolidaySeason.isActive(on: day(1, 7), calendar: calendar))
    #expect(!HolidaySeason.isActive(on: day(1, 8), calendar: calendar))
}
