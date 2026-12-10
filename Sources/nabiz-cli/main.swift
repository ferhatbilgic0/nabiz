import Foundation
import NabizCore

// Small diagnostic tool. Prints readings to stdout only; it never writes files
// and never touches the network.

let args = CommandLine.arguments.dropFirst()

if args.contains("--dump-smc") {
    do {
        let smc = try SMC()
        for key in smc.allKeys() {
            guard let v = smc.read(key) else { continue }
            let num = v.doubleValue.map { String(format: "%.2f", $0) } ?? "-"
            print("\(key)  [\(v.type)]  \(num)")
        }
    } catch {
        FileHandle.standardError.write(Data("SMC error: \(error)\n".utf8))
        exit(1)
    }
    exit(0)
}

let collector = MetricsCollector()
Thread.sleep(forTimeInterval: 1.0) // CPU and process usage need two samples
let s = collector.collect()

func pct(_ v: Double) -> String { String(format: "%.0f%%", v * 100) }
func gb(_ v: UInt64) -> String { String(format: "%.1f GB", Double(v) / 1_073_741_824) }

print("SMC: \(collector.smcAvailable ? "ok" : "unavailable")")
print("CPU: \(pct(s.cpu.total))  (user \(pct(s.cpu.user)), system \(pct(s.cpu.system)), \(s.cpu.perCore.count) cores)")
if let m = s.memory {
    print("RAM: \(gb(m.used)) / \(gb(m.total))  pressure=\(m.pressure.rawValue)  swap=\(gb(m.swapUsed))")
}
for g in s.gpus { print("GPU: \(g.name)  \(pct(g.utilization))") }
for t in s.temperatures { print(String(format: "Temp %@: %.1f °C", t.name, t.celsius)) }
for p in s.powers { print(String(format: "Power %@: %.2f W", p.name, p.watts)) }
for f in s.fans { print(String(format: "Fan %d: %.0f rpm (%.0f-%.0f)", f.index, f.rpm, f.minRPM, f.maxRPM)) }
if let b = s.battery {
    print("Battery: \(pct(b.percent)) charging=\(b.isCharging) ac=\(b.onAC) cycles=\(b.cycleCount.map(String.init) ?? "-") health=\(b.healthPercent.map(pct) ?? "-") adapter=\(b.adapterWatts.map { "\($0) W" } ?? "-")")
}
print("Thermal: \(s.thermal.rawValue)  CPU speed limit: \(s.cpuSpeedLimit.map { "\($0)%" } ?? "-")  throttling=\(s.isThrottling)")
for p in s.topProcesses { print(String(format: "Proc %@ (%d): %.0f%%", p.name, p.pid, p.cpu * 100)) }
