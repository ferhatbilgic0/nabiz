import Combine
import Foundation
import NabizCore

struct HistoryPoint: Identifiable {
    let date: Date
    let cpu: Double        // 0...1
    let gpu: Double        // 0...1, busiest GPU
    let memory: Double     // 0...1
    let power: Double?     // W, system total
    let cpuTemp: Double?   // °C
    var id: Date { date }
}

/// Owns the sampling loop. Sampling runs on a background queue; results are
/// published on the main thread.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var snapshot = Snapshot()
    @Published private(set) var history: [HistoryPoint] = []

    static let historyLimit = 1800 // 1 hour at 2 s

    let settings: AppSettings
    private let notifier = Notifier()
    private let queue = DispatchQueue(label: "app.nabiz.sampler", qos: .utility)
    private let collector = MetricsCollector() // only touched on `queue`
    private var timer: Timer?
    private var inFlight = false
    private var cancellables: Set<AnyCancellable> = []

    var smcAvailable: Bool { collector.smcAvailable }

    init(settings: AppSettings) {
        self.settings = settings
        settings.$interval.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.reschedule() }
        }.store(in: &cancellables)
        reschedule()
    }

    private func reschedule() {
        timer?.invalidate()
        let t = Timer(timeInterval: AppSettings.clampInterval(settings.interval), repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        t.tolerance = 0.2 // lets macOS coalesce wakeups to save energy
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
    }

    private func tick() {
        guard !inFlight else { return }
        inFlight = true
        // Per-process CPU needs access to other processes, which App Sandbox
        // (rightly) denies. The app keeps the sandbox; nabiz-cli has this feature.
        let procCount = 0
        let collector = self.collector
        queue.async { [weak self] in
            let s = collector.collect(topProcessCount: procCount)
            DispatchQueue.main.async { self?.apply(s) }
        }
    }

    private func apply(_ s: Snapshot) {
        inFlight = false
        snapshot = s
        let point = HistoryPoint(date: s.date, cpu: s.cpu.total,
                                 gpu: s.gpus.map(\.utilization).max() ?? 0,
                                 memory: s.memory?.fraction ?? 0,
                                 power: s.power(SensorCatalog.systemPower.id),
                                 cpuTemp: s.temperature(SensorCatalog.cpuTemp.id))
        history.append(point)
        if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
        if settings.alertsEnabled { notifier.evaluate(s, threshold: settings.alertTemp) }
    }

    /// CSV text of the recorded history. Contains only numeric sensor values.
    func historyCSV() -> String {
        let iso = ISO8601DateFormatter()
        var lines = ["timestamp,cpu_percent,gpu_percent,memory_percent,system_watts,cpu_temp_c"]
        for p in history {
            func f(_ v: Double?, _ scale: Double = 1) -> String { v.map { String(format: "%.2f", $0 * scale) } ?? "" }
            lines.append([iso.string(from: p.date), f(p.cpu, 100), f(p.gpu, 100), f(p.memory, 100), f(p.power), f(p.cpuTemp)].joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
