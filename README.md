<div align="center">

<img src="assets/icons/icon.svg" width="56" height="56" alt="Roku Remote icon">

# Roku Remote

**A fast, tactile home for every Roku TV on your Wi-Fi.**<br>
Native macOS app and pocket-ready phone remote — no accounts, no cloud, no clutter.

[**Download / Set it up**](docs/SETUP.md) &nbsp;·&nbsp; [See the features](#a-look-around) &nbsp;·&nbsp; [Keyboard shortcuts](#keyboard-shortcuts) &nbsp;·&nbsp; [How it fits together](#how-it-fits-together)

![macOS 12+ Universal](https://img.shields.io/badge/macOS-12%2B%20Universal-1a0b2e?style=flat)
![Swift + AppKit](https://img.shields.io/badge/native-Swift%20%2B%20AppKit-5b21b6?style=flat)
![Zero dependencies](https://img.shields.io/badge/dependencies-none-312e81?style=flat)
![Local Wi-Fi only](https://img.shields.io/badge/network-local%20Wi--Fi%20only-14532d?style=flat)

<br>

<img src="docs/images/showcase/hero.webp" width="100%" alt="Roku Remote on desktop and phone showing the purple cross D-pad, live playback, apps grid, and pinned shortcuts">

</div>

## A look around

Everything runs directly over Roku's local External Control Protocol — fast responses in milliseconds, zero logins, and a layout tuned to feel like a physical remote in your hand.

- **Tactile controls:** seamless purple cross D-pad with directional tilt, press animations, and hold-to-repeat on navigation and volume
- **One-tap shortcuts:** star any app to pin it directly onto the bottom of the remote face
- **Live playback & power:** 3-second status polling with power state, progress bar, active input, model, and Roku OS version
- **Built-in utility row:** quick access to Search, Find Remote, smart Keyboard, Sleep Timer, and Inspector

### Light or dark

Both themes are designed by hand — midnight plum for late-night viewing, crisp lavender for daytime — and follow your system appearance automatically.

<img src="docs/images/showcase/light-and-dark.webp" width="100%" alt="Roku Remote split diagonally between light theme on the left and dark theme on the right">

### Live TV, apps & inputs

Browse every installed channel and HDMI input, search in real time, and pin favorite antenna channels right alongside streaming apps. When watching Live TV, the status card shows the channel number, callsign, active program description, and broadcast signal quality.

<img src="docs/images/showcase/live-tv.webp" width="100%" alt="Roku Remote in light mode showing active Live TV broadcast info, signal quality, and pinned antenna channels">

### Built-in Inspector

Pull out the dockable **Inspector** drawer from the right edge to watch every key press, app launch, and text event with millisecond latency. Filter by type, inspect errors, include background polls, or export the session log as JSON.

<img src="docs/images/showcase/inspector.webp" width="100%" alt="Roku Remote with the Inspector sidebar docked open showing the command log with HTTP status badges and millisecond latency">

### Right where you expect it

<table>
<tr>
<td width="50%"><img src="docs/images/showcase/switch-tv.webp" width="100%" alt="Switch TV modal showing discovered Roku devices with live ON and STANDBY badges"><br><b>Switch TVs in a click</b><br><sub>SSDP auto-discovery finds every Roku on your Wi-Fi with live power state — and opens automatically on first launch.</sub></td>
<td width="50%"><img src="docs/images/showcase/keyboard.webp" width="100%" alt="Smart keyboard modal detecting an active text field on the TV"><br><b>Type from a real keyboard</b><br><sub>Detects active search and login fields before sending text straight to the TV.</sub></td>
</tr>
<tr>
<td width="50%"><img src="docs/images/showcase/sleep-timer.webp" width="100%" alt="Sleep timer dialog with 30 minutes selected and a countdown badge in the header"><br><b>Set a sleep timer</b><br><sub>Pick 15, 30, 60, or 90 minutes and let the app power your TV down automatically.</sub></td>
<td width="50%"><img src="docs/images/showcase/device-info.webp" width="100%" alt="Inspector device info tab showing command stats, Roku metadata, and local Wi-Fi share link"><br><b>Device info &amp; Wi-Fi share link</b><br><sub>Check latency, OS version, uptime, and copy a link for any phone on your network.</sub></td>
</tr>
</table>

### In your pocket

Open the share link from your phone for the full mobile experience — tuned for one-handed use with gesture-safe scrolling, clean **Remote / Apps / Status** tabs, device details, and a Now Playing dock. Add it to your Home Screen as a standalone web app.

<img src="docs/images/showcase/phones.webp" width="100%" alt="Four phones showing the mobile remote, apps grid, Live TV status and device details, and TV switcher">

### And also

- **Zero dependencies:** the Mac app is a standalone universal binary (`arm64` + `x86_64`) and the optional server uses only Python's standard library
- **Self-contained assets:** Inter and JetBrains Mono are bundled locally — zero external font or CDN requests
- **Share effortlessly:** hand someone the `http://<mac-ip>:8765` link on the same Wi-Fi, or AirDrop `Roku Remote.app`
- **Multi-TV presets:** drop an optional gitignored `config.local.json` with your room names and IPs to bundle them right into the app

<sub>Screens show sample TVs, apps, and broadcast metadata captured directly from the live app.</sub>

## Set it up

<img src="docs/images/setup/mac-quickstart.webp" width="100%" alt="Three-step quick start: download and open Roku Remote.app, allow Local Network access, and pick your TV">

**Easiest way (no Xcode, Git, or Terminal needed):**

1. Download **`Roku-Remote-macOS.zip`** from [**Releases**](https://github.com/JLeshnick/roku-remote/releases) *(built automatically by GitHub Actions as a universal app for Apple Silicon & Intel Macs)*.
2. Unzip and open **`Roku Remote.app`**. *(First time only: right-click → **Open** because it is ad-hoc signed.)*
3. Allow **Local Network** access and click your TV — the picker opens automatically on first launch.

Prefer running from source? Double-click **`Start Roku Remote.command`** (uses built-in Python, zero installs) or build locally with **`./build.sh`**.

### [→ Follow the full setup guide](docs/SETUP.md)

## How it fits together

Roku Remote runs a tiny local proxy inside the native macOS app (or `server.py`) so browsers avoid CORS restrictions and SSDP multicast discovery works reliably on your LAN.

```mermaid
flowchart LR
    subgraph Mac["Your Mac"]
        App["Roku Remote.app<br/>(or server.py :8765)"]
        UI["Single-file web UI<br/>index.html + local fonts"]
        App <--> UI
    end
    Phone["Phone / another Mac<br/>same Wi-Fi"] --> App
    App -- "SSDP :1900" --> TV["Roku TVs<br/>Living Room · Bedroom · Patio"]
    App -- "ECP :8060" --> TV
```

## Keyboard shortcuts

| Key | Action |
| --- | --- |
| Arrow keys | Navigate D-pad |
| `Enter` | OK / Select |
| `Esc` / `Backspace` | Back |
| `Space` | Play / Pause |
| `-` / `=` | Volume down / up |
| `M` | Mute |
| `H` | Home |
| `I` | Info / Options (`*`) |
| `R` | Instant replay |
| `⌘R` | Reload window *(macOS app)* |

## Security & privacy

Roku Remote is built for a trusted home network.

- **Local-only proxy:** requests under `/roku/` only forward to valid private, loopback, or link-local IPv4 addresses (`10.x`, `172.16–31.x`, `192.168.x`, `127.x`, `169.254.x`).
- **No cloud, no telemetry:** command history, pinned apps, pinned channels, and saved TVs live strictly in local browser storage on your device.
- **No login on port `8765`:** the local server binds to `0.0.0.0:8765` so phones on your Wi-Fi can connect with zero setup. **Don't forward port `8765` to the internet.**

<details>
<summary><b>Project layout</b></summary>

```text
roku-remote/
├── index.html                  # Complete responsive UI (remote, apps, Live TV, Inspector, themes)
├── server.py                   # Optional zero-dependency Python stdlib proxy + SSDP server
├── Start Roku Remote.command   # Double-click launcher (runs server.py --open)
├── build.sh                    # Builds Roku Remote.app (--universal for arm64 + x86_64)
├── macos/
│   ├── RokuRemote.swift        # Native AppKit/WKWebView shell + embedded HTTP/SSDP server
│   ├── Info.plist              # Bundle metadata & Local Network usage description
│   └── AppIcon.icns            # macOS app icon
├── assets/
│   ├── fonts/                  # Bundled Inter & JetBrains Mono woff2 fonts
│   └── icons/                  # SVG & PNG web app icons
├── manifest.webmanifest        # Standalone mobile PWA manifest
├── config.example.json         # Optional preset TV template (copy to config.local.json)
├── .github/workflows/
│   └── release.yml             # Automated universal macOS app build & GitHub Release workflow
└── docs/
    ├── SETUP.md                # Full illustrated setup & troubleshooting guide
    └── images/                 # Showcase & setup graphics
```

</details>
