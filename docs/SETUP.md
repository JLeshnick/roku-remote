# Setup guide

From zero to controlling every Roku TV in your house — on your Mac and your phone — in about two minutes.

| Step | Pre-built Mac app | Source / Python | Phone (PWA) |
| --- | :---: | :---: | :---: |
| [1. Enable control on your Roku TV](#1-enable-control-on-your-roku-tv) | ✓ | ✓ | ✓ |
| [2. Open Roku Remote on your Mac](#2-open-roku-remote-on-your-mac) | ✓ | ✓ | |
| [3. Preset multiple TVs (optional)](#3-preset-multiple-tvs-optional) | | ✓ | |
| [4. Add to your phone](#4-add-to-your-phone) | | | ✓ |
| [5. Share with another Mac (optional)](#5-share-with-another-mac-optional) | ✓ | ✓ | |

Stuck? Jump to [Troubleshooting](#troubleshooting).

---

## 1. Enable control on your Roku TV

Your Roku TV needs to allow local Wi-Fi apps to send commands. On each TV:

1. Open **Settings → System → Advanced system settings → Control by mobile apps → Network access**.
2. Set it to **Default** or **Permissive**.

<img src="images/setup/roku-network-access.webp" width="100%" alt="Roku TV settings path highlighting Control by mobile apps and Network access set to Default or Permissive">

> [!NOTE]
> Roku Remote communicates exclusively over your local Wi-Fi via Roku's External Control Protocol (port `8060`) and SSDP discovery (port `1900`). Make sure your TV, Mac, and phone are on the same network (not a guest Wi-Fi).

---

## 2. Open Roku Remote on your Mac

<img src="images/setup/mac-quickstart.webp" width="100%" alt="Three-step Mac quick start: download and open Roku Remote.app, allow Local Network access, and pick your TV">

### Option A — Download the pre-built app *(easiest — nothing to install)*

1. Open [**Releases**](https://github.com/JLeshnick/roku-remote/releases) and download **`Roku-Remote-macOS.zip`** *(universal app for both Apple Silicon and Intel Macs, macOS 12+)*.
2. Unzip it and drag **`Roku Remote.app`** into **Applications** (or keep it anywhere).
3. On first launch, **right-click → Open** (since the app is ad-hoc signed rather than notarized with a paid Apple Developer ID), then click **Allow** when macOS asks for **Local Network** access.
4. The **Switch TV** picker opens automatically — click your TV and you're done.

> [!TIP]
> If macOS still refuses to open the downloaded copy, run `xattr -cr "/Applications/Roku Remote.app"` once in Terminal.

### Option B — Double-click Python launcher *(no Xcode needed)*

If you downloaded or cloned the repo and don't want to compile anything:

1. Double-click **`Start Roku Remote.command`** *(uses Python 3's standard library — zero `pip install` needed)*.
2. Your default browser opens to `http://localhost:8765` and automatically scans for your TVs.

You can also run it straight from Terminal:

```bash
python3 server.py --open
```

Optional environment variables:

| Variable | Default | Purpose |
| --- | --- | --- |
| `ROKU_REMOTE_PORT` | `8765` | Port for the local web UI and proxy |
| `ROKU_REMOTE_HOST` | `0.0.0.0` | Bind interface (`127.0.0.1` to restrict to this machine only) |
| `ROKU_DEFAULT_IP` | *(none)* | Fallback TV IP when no `config.local.json` is present |

### Option C — Build the native Mac app yourself *(developers)*

Requires Xcode Command Line Tools (`xcode-select --install`).

```bash
./build.sh
open "Roku Remote.app"
```

Pass `--universal` (`./build.sh --universal`) to compile a fat `arm64` + `x86_64` binary. Keeping `Roku Remote.app` beside `build.sh` lets it pick up edits to `index.html` instantly on `⌘R`.

---

## 3. Preset multiple TVs (optional)

SSDP auto-discovery works on most home routers. If multicast is blocked on your Wi-Fi — or you want named rooms bundled right inside your app — copy `config.example.json` to `config.local.json` (gitignored):

```bash
cp config.example.json config.local.json
```

```json
{
  "defaultIp": "192.168.1.100",
  "tvs": [
    { "name": "Living Room TV", "ip": "192.168.1.100" },
    { "name": "Bedroom TV", "ip": "192.168.1.101" }
  ]
}
```

Re-run **`./build.sh`** so `Roku Remote.app` bundles your updated `config.local.json`. (For `server.py`, just refresh the page.)

> [!TIP]
> Reserve a static DHCP lease for each Roku TV in your router settings so their local IPs don't change after a reboot.

---

## 4. Add to your phone

While **`Roku Remote.app`** (or `server.py`) is running on your Mac:

1. Open the **Inspector** sidebar on your Mac and select the **Device info** tab.
2. Copy the Wi-Fi link at the bottom — for example, `http://192.168.1.50:8765`.
3. Open that URL in **Safari** (iPhone) or **Chrome** (Android) while on the same Wi-Fi.
4. *(Optional)* Tap **Share → Add to Home Screen** (iOS) or **Install app** (Android) for a full-screen home-screen icon with no browser chrome.

---

## 5. Share with another Mac (optional)

- **Same Wi-Fi, zero install:** share the `http://<your-mac-ip>:8765` link from **Inspector → Device info**.
- **Standalone copy:** AirDrop **`Roku Remote.app`** directly to another Mac. The recipient may need to right-click → **Open** on first launch.

---

## Troubleshooting

| Problem | What to try |
| --- | --- |
| **No TVs found when scanning** | Confirm your Mac and TV are on the same Wi-Fi network (not Guest/isolated Wi-Fi). If multicast is blocked, enter the TV IP directly in the top bar or add it to `config.local.json`. |
| **Local Network access blocked** | Open **System Settings → Privacy & Security → Local Network** and enable **Roku Remote**, then restart the app. |
| **TV appears, buttons do nothing** | Check **Settings → System → Advanced system settings → Control by mobile apps → Network access** on the TV and set it to **Default** or **Permissive**. |
| **macOS warns the app can't be opened** | Right-click `Roku Remote.app` → **Open** (first time only), or run `xattr -cr "Roku Remote.app"`. |
| **Phone can't load the share link** | Keep `Roku Remote.app` or `server.py` running on your Mac. Check that macOS Firewall isn't blocking incoming connections on port `8765`. |
| **Port 8765 is already in use** | Roku Remote is likely already running — visit `http://localhost:8765`, or launch on another port with `ROKU_REMOTE_PORT=8766 python3 server.py --open`. |
| **Missing Xcode tools on `./build.sh`** | Download the pre-built zip from Releases, double-click `Start Roku Remote.command`, or run `xcode-select --install`. |
| **Want a clean slate** | Open **Inspector → Shortcuts → Reset local data** to clear saved command logs, pinned apps, and pinned channels. |
| **Live TV tab is empty** | Channels only appear for TVs with an antenna/tuner configured. Streaming-only Roku players won't report antenna channels. |

---

## Creating a release *(maintainers)*

Push a version tag (or run **Actions → Release macOS App → Run workflow**):

```bash
git tag v2.2.0
git push origin v2.2.0
```

GitHub Actions compiles a universal `Roku Remote.app`, packages `Roku-Remote-macOS.zip` with a SHA-256 checksum, and publishes the release automatically.

---

## Security reminder

This server has no login so any phone on your Wi-Fi can open it effortlessly. Keep it strictly on your trusted home network and **never forward port `8765` to the internet**. For remote control away from home, use a private VPN such as [Tailscale](https://tailscale.com/).
