import Darwin
import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt

// MARK: - CPU

/// Computes CPU usage from the difference between two kernel tick samples.
public final class CPUSampler {
    private var previous: [processor_cpu_load_info] = []

    public init() { _ = sample() }

    public func sample() -> CPUUsage {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let kr = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount)
        guard kr == KERN_SUCCESS, let info else { return .zero }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        let n = Int(count)
        guard Int(infoCount) >= n * Int(CPU_STATE_MAX) else { return .zero }
        let current: [processor_cpu_load_info] = info.withMemoryRebound(to: processor_cpu_load_info.self, capacity: n) {
            Array(UnsafeBufferPointer(start: $0, count: n))
        }
        defer { previous = current }
        guard previous.count == n else { return .zero }
        return CPUSampler.usage(from: previous, to: current)
    }

    static func usage(from old: [processor_cpu_load_info], to new: [processor_cpu_load_info]) -> CPUUsage {
        var perCore: [Double] = []
        var tUser = 0.0, tSys = 0.0, tAll = 0.0
        for (o, c) in zip(old, new) {
            // Ticks are unsigned 32-bit counters; wrapping subtraction handles overflow.
            let user = Double(c.cpu_ticks.0 &- o.cpu_ticks.0) + Double(c.cpu_ticks.3 &- o.cpu_ticks.3) // user + nice
            let sys = Double(c.cpu_ticks.1 &- o.cpu_ticks.1)
            let idle = Double(c.cpu_ticks.2 &- o.cpu_ticks.2)
            let all = user + sys + idle
            perCore.append(all > 0 ? (user + sys) / all : 0)
            tUser += user; tSys += sys; tAll += all
        }
        guard tAll > 0 else { return CPUUsage(total: 0, user: 0, system: 0, perCore: perCore) }
        return CPUUsage(total: (tUser + tSys) / tAll, user: tUser / tAll, system: tSys / tAll, perCore: perCore)
    }
}

// MARK: - Memory

public enum MemorySampler {
    public static func sample() -> MemoryUsage? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return nil }
        let page = UInt64(vm_kernel_page_size)
        let total = ProcessInfo.processInfo.physicalMemory
        let internalPages = UInt64(stats.internal_page_count)
        let purgeable = UInt64(stats.purgeable_count)
        let app = (internalPages > purgeable ? internalPages - purgeable : 0) * page
        let wired = UInt64(stats.wire_count) * page
        let compressed = UInt64(stats.compressor_page_count) * page
        let cached = (UInt64(stats.external_page_count) + purgeable) * page
        // Same definition Activity Monitor uses for "Memory Used".
        let used = min(total, app + wired + compressed)
        return MemoryUsage(total: total, used: used, app: app, wired: wired, compressed: compressed,
                           cached: cached, swapUsed: swapUsed(), pressure: pressure())
    }

    static func swapUsed() -> UInt64 {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return 0 }
        return usage.xsu_used
    }

    static func pressure() -> MemoryUsage.Pressure {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return .unknown }
        switch level {
        case 1: return .normal
        case 2: return .warning
        case 4: return .critical
        default: return .unknown
        }
    }
}

// MARK: - GPU

/// Reads the utilization the GPU drivers publish in the I/O Registry.
/// This is read-only registry access; no user client is opened.
public enum GPUSampler {
    public static func sample() -> [GPUUsage] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == kIOReturnSuccess else { return [] }
        defer { IOObjectRelease(iterator) }
        var result: [GPUUsage] = []
        var entry = IOIteratorNext(iterator)
        while entry != 0 {
            defer { IOObjectRelease(entry); entry = IOIteratorNext(iterator) }
            var propsRef: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(entry, &propsRef, kCFAllocatorDefault, 0) == kIOReturnSuccess,
                  let props = propsRef?.takeRetainedValue() as? [String: Any],
                  let stats = props["PerformanceStatistics"] as? [String: Any] else { continue }
            let util = (stats["Device Utilization %"] as? NSNumber)?.doubleValue
                ?? (stats["GPU Activity(%)"] as? NSNumber)?.doubleValue
            guard let util else { continue }
            result.append(GPUUsage(name: modelName(entry) ?? "GPU", utilization: min(max(util / 100, 0), 1)))
        }
        // Stable order: integrated (Intel) first, discrete after.
        return result.sorted { $0.name < $1.name }
    }

    private static func modelName(_ entry: io_registry_entry_t) -> String? {
        let opts = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        guard let value = IORegistryEntrySearchCFProperty(entry, kIOServicePlane, "model" as CFString, kCFAllocatorDefault, opts) else { return nil }
        if let data = value as? Data {
            let trimmed = data.prefix(128).prefix { $0 != 0 }
            return String(decoding: trimmed, as: UTF8.self)
        }
        return (value as? String).map { String($0.prefix(128)) }
    }
}

// MARK: - Battery

public enum BatterySampler {
    public static func sample() -> BatteryInfo? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let desc = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                  (desc[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let cur = (desc[kIOPSCurrentCapacityKey] as? Int) ?? 0
            let max = (desc[kIOPSMaxCapacityKey] as? Int) ?? 100
            let charging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
            let onAC = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            var minutes: Int?
            if let t = desc[charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int, t > 0 { minutes = t }
            var info = BatteryInfo(percent: max > 0 ? Double(cur) / Double(max) : 0, isCharging: charging,
                                   onAC: onAC, minutesRemaining: minutes)
            addSmartBatteryDetails(&info)
            return info
        }
        return nil
    }

    private static func addSmartBatteryDetails(_ info: inout BatteryInfo) {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        var propsRef: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == kIOReturnSuccess,
              let p = propsRef?.takeRetainedValue() as? [String: Any] else { return }
        info.cycleCount = p["CycleCount"] as? Int
        let design = p["DesignCapacity"] as? Int
        let maxCap = (p["AppleRawMaxCapacity"] as? Int) ?? (p["NominalChargeCapacity"] as? Int)
        if let design, let maxCap, design > 0 {
            info.healthPercent = min(1.5, Double(maxCap) / Double(design))
        }
        if let adapter = p["AdapterDetails"] as? [String: Any], let w = adapter["Watts"] as? Int, w > 0 {
            info.adapterWatts = w
        }
    }
}

// MARK: - Thermal / throttling

public enum ThermalSampler {
    public static func level() -> ThermalLevel {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return .nominal
        }
    }

    /// Percent of maximum CPU speed currently allowed by the OS (Intel Macs).
    public static func cpuSpeedLimit() -> Int? {
        var unmanaged: Unmanaged<CFDictionary>?
        guard IOPMCopyCPUPowerStatus(&unmanaged) == kIOReturnSuccess,
              let dict = unmanaged?.takeRetainedValue() as? [String: Any] else { return nil }
        return (dict[kIOPMCPUPowerLimitProcessorSpeedKey] as? NSNumber)?.intValue
    }
}
