# Roku Remote

A sleek native macOS remote and local web app for Roku TVs with SSDP auto-discovery, multi-TV switching, keyboard shortcuts, and app pinning.

## Quick start (Mac app)

1. Build the standalone macOS app (requires Xcode Command Line Tools):
   ```bash
   ./build.sh
   ```
2. Double-click **`Roku Remote.app`**. It opens directly in its own dark native window — no Terminal window, no browser tabs, and no Python required.
3. On first launch, allow **Local Network** access when macOS prompts.
4. Click **Find TV** to auto-discover Roku TVs on your Wi-Fi (or add preset TVs via `config.local.json`).

To share with someone else on a Mac:
- **Same Wi-Fi, zero setup:** While the app is open, expand **Device info** and share the `http://<your-mac-ip>:8765` link.
- **Standalone copy:** AirDrop the built **`Roku Remote.app`** to their Mac.

## Local config (optional)

Copy `config.example.json` to `config.local.json` (gitignored) to pre-configure default or multiple TVs:

```json
{
  "defaultIp": "192.168.1.100",
  "tvs": [
    { "name": "Living Room TV", "ip": "192.168.1.100" },
    { "name": "Bedroom TV", "ip": "192.168.1.101" }
  ]
}
```

Re-run `./build.sh` so `Roku Remote.app` bundles your updated `config.local.json`.

## Run from Terminal (optional)

```bash
python3 server.py --open
```

## Roku TV setup

Ensure **Settings > System > Advanced system settings > Control by mobile apps > Network access** is set to **Default** or **Permissive** on your Roku TV.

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
