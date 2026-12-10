import Foundation

/// A logical sensor that can be backed by different SMC keys on different Macs.
/// The first candidate key that returns a plausible value wins.
public struct SensorDefinition: Sendable {
    public let id: String
    public let name: String
    public let candidates: [String]
    public let range: ClosedRange<Double>

    public init(id: String, name: String, candidates: [String], range: ClosedRange<Double>) {
        self.id = id; self.name = name; self.candidates = candidates; self.range = range
    }
}

public enum SensorCatalog {
    static let temp = -20.0...130.0
    static let watts = 0.0...400.0

    // Intel keys were verified on a MacBookPro15,1. Apple Silicon keys are
    // best-effort and may need tuning per chip.
    public static let cpuTemp = SensorDefinition(id: "cpuTemp", name: "CPU",
        candidates: ["TCXC", "TC0F", "TC0D", "TC0E", "TCMX", "TC0P", "Tp01", "Tp05", "Tp09", "Te05"], range: temp)
    public static let cpuProximity = SensorDefinition(id: "cpuProx", name: L.t("CPU yakını", "CPU proximity"),
        candidates: ["TC0P"], range: temp)
    public static let gpuTemp = SensorDefinition(id: "gpuTemp", name: "GPU",
        candidates: ["TGDD", "TG0D", "TG0P", "TCGC", "Tg05", "Tg0D"], range: temp)
    public static let igpuTemp = SensorDefinition(id: "igpuTemp", name: L.t("Dahili GPU", "Integrated GPU"),
        candidates: ["TCGC"], range: temp)
    public static let memoryTemp = SensorDefinition(id: "memTemp", name: L.t("Bellek", "Memory"),
        candidates: ["TM0P", "Tm0P"], range: temp)
    public static let ssdTemp = SensorDefinition(id: "ssdTemp", name: "SSD",
        candidates: ["TH0x", "TH0X", "TH0a", "TH0F"], range: temp)
    public static let batteryTemp = SensorDefinition(id: "batTemp", name: L.t("Pil", "Battery"),
        candidates: ["TB0T", "TB1T"], range: temp)
    public static let palmRestTemp = SensorDefinition(id: "palmTemp", name: L.t("Bilek desteği", "Palm rest"),
        candidates: ["Ts0P", "Ts1P"], range: temp)

    public static let systemPower = SensorDefinition(id: "sysPower", name: L.t("Sistem", "System"),
        candidates: ["PSTR"], range: watts)
    public static let cpuPower = SensorDefinition(id: "cpuPower", name: L.t("CPU paketi", "CPU package"),
        candidates: ["PCPT", "PCPC", "PC0C"], range: watts)
    public static let igpuPower = SensorDefinition(id: "igpuPower", name: L.t("Dahili GPU", "Integrated GPU"),
        candidates: ["PCPG"], range: watts)
    public static let dgpuPower = SensorDefinition(id: "dgpuPower", name: L.t("Harici GPU", "Discrete GPU"),
        candidates: ["PG0R", "PG0C"], range: watts)
    public static let dcInPower = SensorDefinition(id: "dcIn", name: L.t("Adaptörden gelen", "From adapter"),
        candidates: ["PDTR"], range: watts)

    public static let temperatures = [cpuTemp, gpuTemp, igpuTemp, memoryTemp, ssdTemp, batteryTemp, palmRestTemp, cpuProximity]
    public static let powers = [systemPower, cpuPower, igpuPower, dgpuPower, dcInPower]
}

/// Resolves sensor definitions against the SMC once, then reads the resolved keys.
public final class SensorReader {
    private let smc: SMC?
    private var resolved: [String: String] = [:] // sensor id -> key
    private var unresolved: Set<String> = []

    public init(smc: SMC?) { self.smc = smc }

    public func read(_ def: SensorDefinition) -> Double? {
        guard let smc else { return nil }
        if let key = resolved[def.id] {
            return smc.double(key).flatMap { def.range.contains($0) ? $0 : nil }
        }
        if unresolved.contains(def.id) { return nil }
        for key in def.candidates {
            if let v = smc.double(key), def.range.contains(v) {
                resolved[def.id] = key
                return v
            }
        }
        unresolved.insert(def.id)
        return nil
    }

    public func fans() -> [FanReading] {
        guard let smc, let n = smc.double("FNum") else { return [] }
        let count = max(0, min(Int(n), 8))
        return (0..<count).compactMap { i in
            guard let rpm = smc.double("F\(i)Ac"), (0...20_000).contains(rpm) else { return nil }
            let minR = smc.double("F\(i)Mn") ?? 0
            let maxR = smc.double("F\(i)Mx") ?? 0
            return FanReading(index: i, rpm: rpm, minRPM: minR, maxRPM: maxR)
        }
    }
}
