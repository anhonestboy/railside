import Foundation
import Observation
import RailsideCore

/// Fixed-size ring buffer for sparklines.
public struct History: Sendable {
    public private(set) var values: [Double] = []
    public let capacity: Int

    public init(capacity: Int) { self.capacity = capacity }

    public mutating func append(_ value: Double) {
        values.append(value)
        if values.count > capacity { values.removeFirst(values.count - capacity) }
    }
}

/// Owns the sampling loop and publishes the latest snapshot to every module.
/// Samples fast while the panel is open, slowly while only the rail is visible.
@MainActor
@Observable
public final class MonitorStore {
    public private(set) var snapshot: SystemSnapshot?
    public private(set) var cpuHistory = History(capacity: 150)
    public private(set) var memoryHistory = History(capacity: 150)
    public private(set) var temperatureHistory = History(capacity: 150)
    /// pids currently being terminated (to dim their rows).
    public private(set) var terminating: Set<Int32> = []

    public var isPanelOpen = false {
        didSet { if isPanelOpen && !oldValue { refresh() } }
    }

    @ObservationIgnored private let sampler = SystemSampler()
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var inFlight = false

    public init() {}

    public var interval: Duration { isPanelOpen ? .milliseconds(1500) : .seconds(4) }

    public func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sampleOnce()
                let interval = self?.interval ?? .seconds(4)
                try? await Task.sleep(for: interval)
            }
        }
    }

    public func stop() {
        loop?.cancel()
        loop = nil
    }

    public func refresh() {
        Task { await sampleOnce() }
    }

    private func sampleOnce() async {
        guard !inFlight else { return }
        inFlight = true
        defer { inFlight = false }
        let next = await sampler.sample()
        snapshot = next
        cpuHistory.append(next.cpu.total)
        memoryHistory.append(next.memory.usedFraction)
        if let temperature = next.thermal.cpu { temperatureHistory.append(temperature) }
        terminating = terminating.filter { pid in next.devServers.contains { $0.pids.contains(pid) } }
    }

    // MARK: - Actions

    public func terminate(_ server: DevServer) {
        terminating.formUnion(server.pids)
        Task {
            await ProcessKiller.terminate(pids: server.pids, root: server.rootPID)
            await sampleOnce()
        }
    }

    public func terminateIdle() {
        guard let snapshot else { return }
        snapshot.devServers.filter { $0.isIdle(at: snapshot.timestamp) }.forEach(terminate)
    }

    public func terminate(group: AppGroup) {
        let pids = group.processes.filter(\.isOwnedByCurrentUser).map(\.pid)
        Task {
            await ProcessKiller.terminate(pids: pids)
            await sampleOnce()
        }
    }
}
