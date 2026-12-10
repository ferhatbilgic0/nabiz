import AppKit
import NabizCore
import SwiftUI

@main
struct NabizApp: App {
    @StateObject private var settings: AppSettings
    @StateObject private var model: AppModel

    init() {
        // `--self-test`: take one reading inside the sandbox, print a summary, exit.
        // Used to verify sensor access in the signed, sandboxed build.
        if CommandLine.arguments.contains("--self-test") {
            let c = MetricsCollector()
            Thread.sleep(forTimeInterval: 1)
            let snap = c.collect()
            print("smc=\(c.smcAvailable) cpu=\(Int(snap.cpu.total * 100))% temps=\(snap.temperatures.count) powers=\(snap.powers.count) fans=\(snap.fans.count) gpus=\(snap.gpus.count) mem=\(snap.memory != nil) battery=\(snap.battery != nil) speedLimit=\(snap.cpuSpeedLimit.map(String.init) ?? "-") procs=\(snap.topProcesses.count)")
            exit(0)
        }
        let s = AppSettings()
        _settings = StateObject(wrappedValue: s)
        _model = StateObject(wrappedValue: AppModel(settings: s))
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView(model: model, settings: settings)
        } label: {
            MenuBarLabel(snapshot: model.snapshot, settings: settings)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuBarLabel: View {
    let snapshot: Snapshot
    @ObservedObject var settings: AppSettings

    var body: some View {
        Text(text).monospacedDigit()
    }

    private var text: String {
        var parts: [String] = []
        if settings.showCPUInBar { parts.append(String(format: "%.0f%%", snapshot.cpu.total * 100)) }
        if settings.showTempInBar, let t = snapshot.temperature(SensorCatalog.cpuTemp.id) {
            parts.append(String(format: "%.0f°", t))
        }
        if settings.showPowerInBar, let w = snapshot.power(SensorCatalog.systemPower.id) {
            parts.append(String(format: "%.0fW", w))
        }
        let prefix = snapshot.isThrottling ? "🔥 " : "♥︎ "
        return prefix + (parts.isEmpty ? "Nabız" : parts.joined(separator: " · "))
    }
}
