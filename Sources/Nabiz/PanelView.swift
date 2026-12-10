import AppKit
import NabizCore
import SwiftUI
import UniformTypeIdentifiers

struct PanelView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: AppSettings
    @State private var showingSettings = false

    private var s: Snapshot { model.snapshot }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(spacing: 8) {
                    if showingSettings {
                        SettingsView(settings: settings, export: exportCSV)
                    } else {
                        if !model.smcAvailable { smcWarning }
                        if s.isThrottling { throttleBanner }
                        powerCard
                        cpuCard
                        gpuCard
                        memoryCard
                        temperatureCard
                        if !s.fans.isEmpty { fanCard }
                        if let b = s.battery { batteryCard(b) }
                    }
                }
                .padding(10)
            }
            .frame(maxHeight: 620)
        }
        .frame(width: 340)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            Text("Nabız").font(.system(size: 14, weight: .bold))
            thermalBadge
            Spacer()
            Button { showingSettings.toggle() } label: {
                Image(systemName: showingSettings ? "xmark.circle" : "gearshape")
            }
            .buttonStyle(.borderless)
            .help(L.t("Ayarlar", "Settings"))
            Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                .buttonStyle(.borderless)
                .help(L.t("Çıkış", "Quit"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var thermalBadge: some View {
        let (text, color): (String, Color) = {
            switch s.thermal {
            case .nominal: return (L.t("Serin", "Cool"), .green)
            case .fair: return (L.t("Ilık", "Warm"), .yellow)
            case .serious: return (L.t("Sıcak", "Hot"), .orange)
            case .critical: return (L.t("Kritik", "Critical"), .red)
            }
        }()
        return Text(text)
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.2)))
            .foregroundStyle(color)
    }

    private var throttleBanner: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "flame.fill").foregroundStyle(.red)
            VStack(alignment: .leading, spacing: 2) {
                Text(L.t("Performans kısılıyor", "Performance is throttled")).font(.system(size: 12, weight: .semibold))
                Text(s.cpuSpeedLimit.map { L.t("CPU azami hızın %\($0)'ünde sınırlı.", "CPU is limited to \($0)% of max speed.") }
                     ?? L.t("macOS ısı nedeniyle performansı düşürüyor.", "macOS is reducing performance due to heat."))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.red.opacity(0.12)))
    }

    private var smcWarning: some View {
        Text(L.t("Sensörlere erişilemedi; sıcaklık ve güç değerleri gösterilemiyor.",
                 "Sensors are unavailable; temperature and power cannot be shown."))
            .font(.system(size: 11)).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.yellow.opacity(0.15)))
    }

    // MARK: Cards

    private var powerCard: some View {
        let total = s.power(SensorCatalog.systemPower.id)
        return Card(title: L.t("Güç tüketimi", "Power draw"), systemImage: "bolt.fill",
                    trailing: total.map { String(format: "%.1f W", $0) } ?? "–") {
            Sparkline(points: model.history.compactMap { p in p.power.map { (p.date, $0) } }, color: .yellow)
            ForEach(s.powers.filter { $0.id != SensorCatalog.systemPower.id }, id: \.id) { p in
                KeyValueRow(key: p.name, value: String(format: "%.1f W", p.watts))
            }
        }
    }

    private var cpuCard: some View {
        Card(title: "CPU", systemImage: "cpu", trailing: String(format: "%.0f%%", s.cpu.total * 100)) {
            Sparkline(points: model.history.map { ($0.date, $0.cpu * 100) }, color: .blue, yMax: 100)
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(Array(s.cpu.perCore.enumerated()), id: \.offset) { _, v in
                    GeometryReader { geo in
                        VStack { Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 2).fill(Color.forLoad(v))
                                .frame(height: max(2, geo.size.height * v))
                        }
                    }
                }
            }
            .frame(height: 28)
            .help(L.t("Çekirdek başına kullanım", "Per-core usage"))
            KeyValueRow(key: L.t("Kullanıcı / Sistem", "User / System"),
                        value: String(format: "%.0f%% / %.0f%%", s.cpu.user * 100, s.cpu.system * 100))
        }
    }

    private var gpuCard: some View {
        Card(title: "GPU", systemImage: "square.3.layers.3d",
             trailing: s.gpus.isEmpty ? "–" : String(format: "%.0f%%", (s.gpus.map(\.utilization).max() ?? 0) * 100)) {
            if s.gpus.isEmpty {
                Text(L.t("GPU verisi yok", "No GPU data")).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            ForEach(Array(s.gpus.enumerated()), id: \.offset) { _, g in
                VStack(alignment: .leading, spacing: 4) {
                    KeyValueRow(key: g.name, value: String(format: "%.0f%%", g.utilization * 100))
                    UsageBar(value: g.utilization)
                }
            }
        }
    }

    @ViewBuilder private var memoryCard: some View {
        if let m = s.memory {
            Card(title: L.t("Bellek", "Memory"), systemImage: "memorychip",
                 trailing: "\(formatBytes(m.used)) / \(formatBytes(m.total))") {
                UsageBar(value: m.fraction, height: 8)
                KeyValueRow(key: L.t("Basınç", "Pressure"), value: pressureText(m.pressure), color: pressureColor(m.pressure))
                KeyValueRow(key: L.t("Uygulama", "App"), value: formatBytes(m.app))
                KeyValueRow(key: L.t("Sabit (wired)", "Wired"), value: formatBytes(m.wired))
                KeyValueRow(key: L.t("Sıkıştırılmış", "Compressed"), value: formatBytes(m.compressed))
                KeyValueRow(key: "Swap", value: formatBytes(m.swapUsed))
            }
        }
    }

    private var temperatureCard: some View {
        Card(title: L.t("Sıcaklıklar", "Temperatures"), systemImage: "thermometer.medium",
             trailing: s.temperature(SensorCatalog.cpuTemp.id).map { String(format: "%.0f °C", $0) } ?? "–") {
            Sparkline(points: model.history.compactMap { p in p.cpuTemp.map { (p.date, $0) } }, color: .red, yMax: 105)
            ForEach(s.temperatures, id: \.id) { t in
                KeyValueRow(key: t.name, value: String(format: "%.1f °C", t.celsius), color: .forTemp(t.celsius))
            }
        }
    }

    private var fanCard: some View {
        Card(title: L.t("Fanlar", "Fans"), systemImage: "fan") {
            ForEach(s.fans, id: \.index) { f in
                VStack(alignment: .leading, spacing: 4) {
                    KeyValueRow(key: L.t("Fan \(f.index + 1)", "Fan \(f.index + 1)"), value: String(format: "%.0f rpm", f.rpm))
                    UsageBar(value: f.fraction)
                }
            }
        }
    }

    private func batteryCard(_ b: BatteryInfo) -> some View {
        Card(title: L.t("Pil", "Battery"), systemImage: b.isCharging ? "battery.100.bolt" : "battery.75",
             trailing: String(format: "%.0f%%", b.percent * 100)) {
            KeyValueRow(key: L.t("Durum", "Status"), value: b.isCharging ? L.t("Şarj oluyor", "Charging")
                        : (b.onAC ? L.t("Adaptörde", "On adapter") : L.t("Pilde", "On battery")))
            if let m = b.minutesRemaining {
                KeyValueRow(key: b.isCharging ? L.t("Dolmasına", "Until full") : L.t("Kalan", "Remaining"),
                            value: String(format: "%d:%02d", m / 60, m % 60))
            }
            if let h = b.healthPercent {
                KeyValueRow(key: L.t("Sağlık", "Health"), value: String(format: "%.0f%%", h * 100),
                            color: h < 0.8 ? .orange : .primary)
            }
            if let c = b.cycleCount { KeyValueRow(key: L.t("Döngü sayısı", "Cycle count"), value: "\(c)") }
            if let w = b.adapterWatts { KeyValueRow(key: L.t("Adaptör", "Adapter"), value: "\(w) W") }
        }
    }

    // MARK: Helpers

    private func pressureText(_ p: MemoryUsage.Pressure) -> String {
        switch p {
        case .normal: return L.t("Normal", "Normal")
        case .warning: return L.t("Uyarı", "Warning")
        case .critical: return L.t("Kritik", "Critical")
        case .unknown: return "–"
        }
    }

    private func pressureColor(_ p: MemoryUsage.Pressure) -> Color {
        switch p {
        case .normal, .unknown: return .green
        case .warning: return .orange
        case .critical: return .red
        }
    }

    private func exportCSV() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "nabiz-history.csv"
        panel.canCreateDirectories = true
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try model.historyCSV().write(to: url, atomically: true, encoding: .utf8)
        } catch {
            NSLog("Nabiz: CSV export failed: %@", error.localizedDescription)
        }
    }
}

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    let export: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Card(title: L.t("Menü çubuğu", "Menu bar"), systemImage: "menubar.rectangle") {
                Toggle(L.t("CPU sıcaklığı", "CPU temperature"), isOn: $settings.showTempInBar)
                Toggle(L.t("Sistem gücü (W)", "System power (W)"), isOn: $settings.showPowerInBar)
                Toggle(L.t("CPU kullanımı", "CPU usage"), isOn: $settings.showCPUInBar)
            }
            Card(title: L.t("Genel", "General"), systemImage: "slider.horizontal.3") {
                Picker(L.t("Yenileme", "Refresh"), selection: $settings.interval) {
                    ForEach(AppSettings.intervalChoices, id: \.self) { Text("\(Int($0)) s").tag($0) }
                }
                Toggle(L.t("Girişte başlat", "Launch at login"), isOn: Binding(
                    get: { settings.launchAtLogin }, set: { settings.launchAtLogin = $0 }))
            }
            Card(title: L.t("Uyarılar", "Alerts"), systemImage: "bell") {
                Toggle(L.t("Isı ve kısılma bildirimleri", "Heat & throttling notifications"), isOn: $settings.alertsEnabled)
                HStack {
                    Text(L.t("CPU eşiği", "CPU threshold"))
                    Slider(value: $settings.alertTemp, in: 60...105, step: 1)
                    Text(String(format: "%.0f °C", settings.alertTemp)).monospacedDigit().frame(width: 48)
                }
                .disabled(!settings.alertsEnabled)
            }
            Card(title: L.t("Veri", "Data"), systemImage: "square.and.arrow.down") {
                Button(L.t("Son 1 saati CSV olarak kaydet…", "Save last hour as CSV…"), action: export)
                Text(L.t("Nabız internete bağlanmaz; tüm veriler bu Mac'te kalır.",
                         "Nabız never connects to the internet; all data stays on this Mac."))
                    .font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 12))
        .toggleStyle(.switch)
        .controlSize(.small)
    }
}
