# Nabız

**A tiny, private, sandboxed system monitor for the macOS menu bar.**
*macOS menü çubuğu için küçük, gizlilik odaklı, sandbox'lı bir sistem monitörü.* — [Türkçe ↓](#türkçe)

Nabız ("pulse" in Turkish) shows what your Mac is doing right now: real-time power draw in watts, CPU and GPU load, memory pressure, temperatures, fan speeds, battery health — and warns you when macOS starts throttling your CPU because of heat.

## Features

- **Power draw** – total system watts, CPU package, integrated & discrete GPU, adapter input, with a live graph
- **CPU** – total and per-core usage, user/system split
- **GPU** – utilization for every GPU (e.g. Intel UHD + AMD Radeon)
- **Memory** – used / total, pressure level, wired, compressed, swap
- **Temperatures** – CPU, GPU, memory, SSD, battery, palm rest
- **Fans** – RPM per fan
- **Battery** – charge, health %, cycle count, adapter wattage
- **Throttling detection** – banner and 🔥 in the menu bar when macOS limits CPU speed
- **Alerts** – optional notification above a CPU temperature you choose
- **CSV export** – save the last hour of readings
- English and Turkish UI, light & dark mode, ~35 MB RAM, ~0% CPU when idle

## Privacy & security

Nabız **never connects to the internet** and needs **no admin password**. This is enforced by macOS, not just promised:

- App Sandbox is on and *no* network entitlement is granted
- Read-only sensor access: Nabız cannot change fan speeds or any hardware setting
- No helper tools, no root, no third-party dependencies
- Every CI build checks that the entitlements have not changed

Details: [SECURITY.md](SECURITY.md).

## Install

### Download
1. Get `Nabiz-vX.Y.Z.zip` from [Releases](../../releases) and check the SHA-256 (`shasum -a 256 Nabiz-*.zip`).
2. Unzip and move `Nabiz.app` to `/Applications`.
3. The app is not notarized by Apple (that requires a paid developer account), so on first launch macOS will warn you. Open **System Settings → Privacy & Security** and click **Open Anyway**.

### Build from source (recommended if you want to verify everything yourself)
Requires Xcode 15+ / Swift 5.10+.

```bash
git clone https://github.com/ferhatbilgic0/nabiz.git && cd nabiz
swift test
scripts/build-app.sh
open dist/Nabiz.app
```

There is also a command-line tool for diagnostics: `swift run nabiz-cli` (or `--dump-smc` to list every sensor key).

## Compatibility

| | Status |
|---|---|
| Intel Macs | Tested on MacBook Pro 15" 2018 (MacBookPro15,1) |
| Apple Silicon | Builds and runs (universal binary). CPU/GPU/memory/battery work; temperature & power sensor keys are best-effort — reports welcome! |
| macOS | 13 Ventura or newer |

Sensor keys differ between Mac models. If a value is missing on your Mac, please open an issue with the output of `swift run nabiz-cli --dump-smc`.

## Contributing

Issues and pull requests are welcome. Please keep the core promise intact: no network, no root, no new entitlements without discussion.

## License

[MIT](LICENSE). See [NOTICE.md](NOTICE.md) for acknowledgements.

---

## Türkçe

Nabız, Mac'inin o anki durumunu menü çubuğunda gösterir: watt cinsinden anlık güç tüketimi, CPU ve GPU yükü, bellek basıncı, sıcaklıklar, fan hızları ve pil sağlığı. macOS işlemciyi ısı yüzünden yavaşlatmaya (throttling) başladığında da seni uyarır.

**Gizlilik:** Nabız internete hiç bağlanmaz ve yönetici parolası istemez. Bunu macOS'in kendisi zorunlu kılar: App Sandbox açıktır ve ağ izni verilmemiştir. Sensörlere sadece okuma amaçlı erişir; fan hızını veya donanım ayarlarını değiştiremez.

**Kurulum:** [Releases](../../releases) sayfasından zip dosyasını indir, `Nabiz.app`'i Uygulamalar klasörüne taşı. Uygulama Apple tarafından noter onaylı olmadığı için ilk açılışta macOS uyarı verir. **Sistem Ayarları → Gizlilik ve Güvenlik → Yine de Aç** ile açabilirsin. Dilersen yukarıdaki komutlarla kaynak koddan kendin de derleyebilirsin.

Arayüz, sistem dilin Türkçe ise otomatik olarak Türkçe açılır.
