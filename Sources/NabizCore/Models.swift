import Foundation

public struct FanReading: Equatable, Sendable {
    public let index: Int
    public let rpm: Double
    public let minRPM: Double
    public let maxRPM: Double
    /// 0...1 position between min and max speed.
    public var fraction: Double {
        guard maxRPM > minRPM else { return 0 }
        return min(1, max(0, (rpm - minRPM) / (maxRPM - minRPM)))
    }
}

public struct CPUUsage: Equatable, Sendable {
    public var total: Double      // 0...1
    public var user: Double
    public var system: Double
    public var perCore: [Double]
    public static let zero = CPUUsage(total: 0, user: 0, system: 0, perCore: [])
}

public struct MemoryUsage: Equatable, Sendable {
    public var total: UInt64
    public var used: UInt64
    public var app: UInt64
    public var wired: UInt64
    public var compressed: UInt64
    public var cached: UInt64
    public var swapUsed: UInt64
    public var pressure: Pressure
    public var fraction: Double { total == 0 ? 0 : Double(used) / Double(total) }

    public enum Pressure: String, Sendable { case normal, warning, critical, unknown }
}

public struct GPUUsage: Equatable, Sendable {
    public var name: String
    public var utilization: Double // 0...1
}

public struct BatteryInfo: Equatable, Sendable {
    public var percent: Double
    public var isCharging: Bool
    public var onAC: Bool
    public var cycleCount: Int?
    public var healthPercent: Double?
    public var adapterWatts: Int?
    public var minutesRemaining: Int?
}

public enum ThermalLevel: String, Sendable {
    case nominal, fair, serious, critical
}

public struct TemperatureReading: Equatable, Sendable {
    public let id: String
    public let name: String
    public let celsius: Double
}

public struct PowerReading: Equatable, Sendable {
    public let id: String
    public let name: String
    public let watts: Double
}

public struct Snapshot: Equatable, Sendable {
    public var date = Date()
    public var cpu = CPUUsage.zero
    public var memory: MemoryUsage?
    public var gpus: [GPUUsage] = []
    public var temperatures: [TemperatureReading] = []
    public var powers: [PowerReading] = []
    public var fans: [FanReading] = []
    public var battery: BatteryInfo?
    public var thermal: ThermalLevel = .nominal
    /// Percent of max CPU speed the OS currently allows (100 = no throttling). Intel only.
    public var cpuSpeedLimit: Int?
    public var topProcesses: [ProcessUsage] = []

    public init() {}

    public func temperature(_ id: String) -> Double? { temperatures.first { $0.id == id }?.celsius }
    public func power(_ id: String) -> Double? { powers.first { $0.id == id }?.watts }

    /// True when the machine is being slowed down because of heat or power limits.
    public var isThrottling: Bool {
        if let limit = cpuSpeedLimit, limit < 100 { return true }
        return thermal == .serious || thermal == .critical
    }
}

public struct ProcessUsage: Equatable, Sendable, Identifiable {
    public let pid: Int32
    public let name: String
    public let cpu: Double // 0...N (1.0 = one full core)
    public var id: Int32 { pid }
}
