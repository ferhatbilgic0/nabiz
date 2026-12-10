# Security Policy

## Design

Nabız is built to have as little attack surface as possible:

| Property | How |
|---|---|
| **No network access** | App Sandbox is on and the network entitlements are *not* granted, so macOS itself blocks any connection. There is no telemetry, no update checker, no analytics. |
| **No root / no helper** | No privileged helper tool, no `sudo`, no `SMJobBless`, no launch daemons. Launch-at-login uses Apple's `SMAppService`. |
| **Read-only hardware access** | The SMC client only sends *read* commands. There is no code path that writes SMC keys (e.g. fan control). |
| **Minimal file access** | Only the single file the user picks in the "Save as CSV" dialog (`files.user-selected.read-write`). |
| **Hardened Runtime** | Enabled on every build. |
| **No third-party dependencies** | Only Apple system frameworks; nothing to be hijacked in the supply chain. |
| **Validated inputs** | Kernel buffers are bounds-checked; stored preferences are clamped to safe ranges. |
| **Reproducible CI builds** | Release binaries are built by GitHub Actions from the tagged source, with SHA-256 checksums. Actions are pinned to commit SHAs. |

The entitlements are in [`Resources/Nabiz.entitlements`](Resources/Nabiz.entitlements) — you can verify a downloaded build with:

```bash
codesign -d --entitlements - /Applications/Nabiz.app
```

## Supported versions

Only the latest release receives security fixes.

## Reporting a vulnerability

Please **do not open a public issue** for security problems. Use GitHub's
[private vulnerability reporting](../../security/advisories/new) instead
("Security" tab → "Report a vulnerability"). You should get a reply within 7 days.
