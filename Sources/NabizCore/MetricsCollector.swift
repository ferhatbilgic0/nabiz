import Foundation

/// Gathers one `Snapshot` from all samplers.
/// Not thread-safe: the app only ever calls it from a single serial queue,
/// which is why the unchecked Sendable conformance is sound.
public final class MetricsCollector: @unchecked Sendable {
    private let cpu = CPUSampler()
    private let processes = ProcessSampler()
    private let sensors: SensorReader
    public let smcAvailable: Bool

    public init() {
        let smc = try? SMC()
        smcAvailable = smc != nil
        sensors = SensorReader(smc: smc)
    }

    public func collect(topProcessCount: Int = 5) -> Snapshot {
        var s = Snapshot()
        s.cpu = cpu.sample()
        s.memory = MemorySampler.sample()
        s.gpus = GPUSampler.sample()
        s.temperatures = SensorCatalog.temperatures.compactMap { def in
            sensors.read(def).map { TemperatureReading(id: def.id, name: def.name, celsius: $0) }
        }
        s.powers = SensorCatalog.powers.compactMap { def in
            sensors.read(def).map { PowerReading(id: def.id, name: def.name, watts: $0) }
        }
        s.fans = sensors.fans()
        s.battery = BatterySampler.sample()
        s.thermal = ThermalSampler.level()
        s.cpuSpeedLimit = ThermalSampler.cpuSpeedLimit()
        s.topProcesses = topProcessCount > 0 ? processes.sample(limit: topProcessCount) : []
        return s
    }
}
