import Foundation
import ServiceManagement

/// User preferences, stored in the app's own UserDefaults. Every value read
/// back from disk is validated and clamped, so a tampered plist cannot put the
/// app in a bad state (e.g. a 0-second refresh loop).
final class AppSettings: ObservableObject {
    private let defaults = UserDefaults.standard

    static let intervalChoices: [Double] = [1, 2, 3, 5, 10]

    @Published var interval: Double { didSet { save(Self.clampInterval(interval), "interval") } }
    @Published var showTempInBar: Bool { didSet { save(showTempInBar, "showTempInBar") } }
    @Published var showPowerInBar: Bool { didSet { save(showPowerInBar, "showPowerInBar") } }
    @Published var showCPUInBar: Bool { didSet { save(showCPUInBar, "showCPUInBar") } }
    @Published var alertsEnabled: Bool { didSet { save(alertsEnabled, "alertsEnabled") } }
    @Published var alertTemp: Double { didSet { save(Self.clampTemp(alertTemp), "alertTemp") } }

    init() {
        defaults.register(defaults: [
            "interval": 2.0, "showTempInBar": true, "showPowerInBar": true, "showCPUInBar": false,
            "alertsEnabled": false, "alertTemp": 95.0,
        ])
        interval = Self.clampInterval(defaults.double(forKey: "interval"))
        showTempInBar = defaults.bool(forKey: "showTempInBar")
        showPowerInBar = defaults.bool(forKey: "showPowerInBar")
        showCPUInBar = defaults.bool(forKey: "showCPUInBar")
        alertsEnabled = defaults.bool(forKey: "alertsEnabled")
        alertTemp = Self.clampTemp(defaults.double(forKey: "alertTemp"))
    }

    static func clampInterval(_ v: Double) -> Double {
        guard v.isFinite else { return 2 }
        return min(10, max(1, v))
    }

    static func clampTemp(_ v: Double) -> Double {
        guard v.isFinite else { return 95 }
        return min(105, max(60, v))
    }

    private func save(_ value: Any, _ key: String) { defaults.set(value, forKey: key) }

    // Launch at login uses the system's SMAppService; no helper tool or launch agent file.
    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Nabiz: launch-at-login change failed: %@", error.localizedDescription)
            }
        }
    }
}
