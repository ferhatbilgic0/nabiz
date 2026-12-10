import Foundation
import NabizCore
import UserNotifications

/// Local notifications for high temperature and throttling. Nothing leaves the Mac.
@MainActor
final class Notifier {
    private var lastTempAlert: Date = .distantPast
    private var wasThrottling = false
    private var authorized = false
    private var requested = false
    private let cooldown: TimeInterval = 10 * 60

    func evaluate(_ s: Snapshot, threshold: Double) {
        requestAuthorizationIfNeeded()
        guard authorized else { return }

        if let t = s.temperature(SensorCatalog.cpuTemp.id), t >= threshold,
           Date().timeIntervalSince(lastTempAlert) > cooldown {
            lastTempAlert = Date()
            post(L.t("CPU çok ısındı", "CPU is running hot"),
                 String(format: L.t("CPU sıcaklığı %.0f °C. Yoğun işleri azaltmayı düşünebilirsin.",
                                    "CPU temperature is %.0f °C. Consider easing the load."), t))
        }

        if s.isThrottling && !wasThrottling {
            let limit = s.cpuSpeedLimit.map { " (\($0)%)" } ?? ""
            post(L.t("Performans kısılıyor", "Performance is being throttled"),
                 L.t("macOS ısı nedeniyle işlemci hızını düşürdü", "macOS has lowered CPU speed due to heat") + limit)
        }
        wasThrottling = s.isThrottling
    }

    private func requestAuthorizationIfNeeded() {
        guard !requested else { return }
        requested = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            Task { @MainActor in self.authorized = granted }
        }
    }

    private func post(_ title: String, _ body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
}
