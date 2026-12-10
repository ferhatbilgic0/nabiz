import Darwin
import Foundation

/// Finds the processes using the most CPU since the previous sample.
/// Uses read-only libproc calls. Processes owned by other users (e.g. root)
/// may be unreadable without privileges; they are silently skipped.
public final class ProcessSampler {
    private var previous: [Int32: UInt64] = [:] // pid -> cpu time (ns)
    private var previousDate = Date()
    private let timebase: (numer: UInt64, denom: UInt64)

    public init() {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        timebase = (UInt64(max(tb.numer, 1)), UInt64(max(tb.denom, 1)))
        _ = sample(limit: 0)
    }

    public func sample(limit: Int) -> [ProcessUsage] {
        let now = Date()
        let elapsedNs = now.timeIntervalSince(previousDate) * 1_000_000_000
        var current: [Int32: UInt64] = [:]
        var usages: [ProcessUsage] = []

        for pid in ProcessSampler.allPIDs() where pid > 0 {
            var info = rusage_info_v2()
            let rc = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
                }
            }
            guard rc == 0 else { continue }
            let ticks = info.ri_user_time &+ info.ri_system_time
            let ns = ticks.multipliedReportingOverflow(by: timebase.numer).partialValue / timebase.denom
            current[pid] = ns
            if let old = previous[pid], ns >= old, elapsedNs > 0 {
                let cpu = Double(ns - old) / elapsedNs
                if cpu > 0.001 { usages.append(ProcessUsage(pid: pid, name: ProcessSampler.name(pid), cpu: cpu)) }
            }
        }
        previous = current
        previousDate = now
        return Array(usages.sorted { $0.cpu > $1.cpu }.prefix(limit))
    }

    static func allPIDs() -> [Int32] {
        let needed = proc_listallpids(nil, 0)
        guard needed > 0 else { return [] }
        let capacity = Int(needed) + 64 // processes may appear between the two calls
        var pids = [Int32](repeating: 0, count: capacity)
        let got = pids.withUnsafeMutableBytes {
            proc_listallpids($0.baseAddress, Int32($0.count))
        }
        guard got > 0 else { return [] }
        return Array(pids.prefix(min(Int(got), capacity)))
    }

    static func name(_ pid: Int32) -> String {
        var buf = [CChar](repeating: 0, count: 2 * Int(MAXCOMLEN) + 1)
        let len = proc_name(pid, &buf, UInt32(buf.count))
        guard len > 0 else { return "pid \(pid)" }
        let bytes = buf.prefix(Int(len)).map { UInt8(bitPattern: $0) }
        // Strip control characters so a hostile process name cannot mess with the UI.
        return String(decoding: bytes, as: UTF8.self).filter { ch in ch.asciiValue.map { !$0.isControlChar } ?? true }
    }
}

private extension UInt8 {
    var isControlChar: Bool { self < 0x20 || self == 0x7f }
}
