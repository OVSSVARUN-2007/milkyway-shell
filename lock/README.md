# Quickshell Lockscreen & Idle Management (`~/.config/lock/`)

Modular **Wayland `ext-session-lock-v1`** lockscreen powered by **Quickshell (`WlSessionLock` + `PamContext`)** and **`hypridle`** on Hyprland, supporting two complete visual themes (**`purple`** and **`blue`**) and responsive height-proportional scaling across 1080p, 1440p, 4K, and fractional DPI displays.

---

## Structure

```text
~/.config/lock/
├── shell.qml                   # Main Quickshell WlSessionLock + PamContext + --preview host
├── config                      # Active theme, background source, widget flags, idle timeouts
├── colors                      # Single shared color token file loaded by QML (no hardcoded UI colors)
├── lock.sh                     # Single entry point (supports --preview)
├── README.md                   # This documentation
├── components/
│   ├── Theme.qml               # Reactive config + colors loader & screen-height scaling helpers
│   ├── LockView.qml            # Shared fullscreen UI shared by real lock & --preview window
│   ├── Background.qml          # Pre-blurred wallpaper display & gradient/vignette layers
│   ├── Clock.qml               # Light tabular-digit clock + AM/PM + date (~0.30H)
│   ├── Avatar.qml              # Circular ~/.face avatar, 3px accent ring, glow, username (~0.52H)
│   ├── PasswordField.qml       # Animated dot reveal, checking pulse, shake, Caps Lock & fprint hints (~0.66H)
│   ├── StatusPills.qml         # Notifications count, cached Open-Meteo weather, battery + Wi-Fi pills
│   ├── MediaPill.qml           # MPRIS player pill via playerctl --follow, marquee, Blue cava bars
│   ├── SystemButtons.qml       # Quick-controls toggle, layout ("EN"), Sleep & 2-click Restart/Poweroff
│   ├── WifiPanel.qml           # Interactive Wi-Fi scan, passphrase prompt & connect/disconnect popup
│   ├── NotifPanel.qml          # Interactive top-left notification drawer, DND toggle & clear/dismiss
│   └── QuickControlsPanel.qml  # Volume, Brightness, Bluetooth & Do Not Disturb lockscreen controls
└── scripts/
    ├── lib.sh                  # Shared config reader, strict privacy & session helpers
    ├── sec-audit.py            # Intrusion monitor, nonce commit, post-unlock security dashboard
    ├── privacy-ctl             # Strict Privacy data-boundary toggle (Alt+P enable, PAM to disable)
    ├── auth-caps               # Concurrent Password, fprintd & FIDO2/U2F capability probe
    ├── prelock-warn.sh         # Pre-lock dim grace warning before hard lock engages
    ├── media                   # playerctl --follow JSON stream & playback controls
    ├── weather                 # Reads Waybar Open-Meteo cache (zero network calls)
    ├── battery                 # Reads sysfs BAT* percentage, AC status, charging icon
    ├── wifi                    # Reads active Wi-Fi SSID / Ethernet status via nmcli
    ├── wifi-ctl                # Lists nearby SSIDs, toggles Wi-Fi radio, connects & disconnects
    ├── quick-ctl               # Reads/sets PipeWire volume, brightnessctl, Bluetooth & swaync DND
    ├── notifs                  # Reads swaync notification count & DND state only (never content)
    ├── notifs-ctl              # Lists, dismisses, clears & toggles DND for NotifPanel.qml
    ├── blur-background         # Pre-blurs (~48px), darkens (~35%), tints, vignettes & grains once
    ├── caffeine                # Toggle/status idle inhibitor via systemd-inhibit
    ├── cava-bars               # Raw cava audio bar stream for Blue theme media pill
    ├── caps-check              # Checks Caps Lock LED / Hyprland keyboard devices state
    ├── sys-status              # Detects keyboard layout code and focused monitor name
    ├── fprint-check            # Detects enrolled fprintd fingerprints
    ├── suspend-guard.sh        # Idle suspend wrapper (skips if audio or fullscreen video is active)
    ├── wallpaper-hook.sh       # Regenerates blur cache when wallpaper changes
    └── apply-config.sh         # Refreshes blur cache and writes ~/.config/hypr/hypridle.conf
```

---

## Dependencies

Installed on this system:
- `quickshell` (`0.3.2` — `WlSessionLock`, `PamContext`, `Mpris`, `Io`)
- `qt6-declarative`, `qt6-wayland`, `qt6-5compat` (`QtQuick.Effects`)
- `hypridle` (`0.1.8`)
- `cava` (`1.0.0` — animated audio bars in Blue theme)
- `imagemagick` (`magick` — pre-blurred wallpaper caching)
- `playerctl`, `swaync`, `brightnessctl`, `networkmanager` (`nmcli`), `jq`
- Fonts: `inter-font` (`Inter`, `Inter Display`), `ttf-jetbrains-mono-nerd`

Optional (for fingerprint authentication):
- `fprintd`

---

## Backend Note (`quickshell` vs `hyprlock`)

- **Default (`backend = quickshell`)**: Uses `~/.local/bin/quickshell` (`0.3.2`, compiled against system `Qt 6.12.1` + `~/.local/lib/qt6/qml`) with `WlSessionLock` (`ext-session-lock-v1`), `PamContext`, smooth animations, hover/press scaling, 2-click power confirm, marquee scrolling, and live `playerctl` + `cava` integration.
- **Fallback (`backend = hyprlock`)**: Native `hyprlock` renderer (`render-hyprlock`) can be selected anytime in `~/.config/lock/config`.

## Launch, Keybinds & Idle Service

- **Lock immediately:**
  ```bash
  ~/.config/lock/lock.sh
  ```
- **Safe visual preview (non-locking overlay window, fake password `test`, press `Esc` to close):**
  ```bash
  ~/.config/lock/lock.sh --preview
  ```
- **Keybind (`Super + L`):** Configured in `~/.config/hypr/hyprland.lua` -> `~/.config/lock/lock.sh`.
- **Waybar Power Menu / Spotlight / wlogout:** All Lock actions invoke `~/.config/lock/lock.sh`.
- **Enable and start `hypridle` service (`systemd --user`):**
  ```bash
  systemctl --user daemon-reload
  systemctl --user enable --now hypridle.service
  ```
- **Apply timeout/config updates immediately:**
  ```bash
  ~/.config/lock/scripts/apply-config.sh
  systemctl --user restart hypridle.service
  ```
- **Caffeine toggle (prevent idle/sleep temporarily):**
  ```bash
  ~/.config/lock/scripts/caffeine toggle   # toggle | on | off | status
  ```

---

## Switching Theme & Background

Edit `~/.config/lock/config`:

```ini
# Theme: waybar (recommended — syncs automatically with active palette & minimal UI style) | purple | blue
theme = waybar

# Background: wallpaper (auto-detected) | /absolute/path/to/image.jpg | screenshot
background = wallpaper
```

Theme changes take effect immediately on the next lock (`~/.config/lock/lock.sh`) or `--preview` run. To force-refresh the blurred background cache manually:

```bash
~/.config/lock/scripts/blur-background --force
```

---

## Fingerprint Authentication Setup (`fprintd`)

No fingerprint reader hardware was detected during setup, so nothing was enrolled automatically. If you connect a supported reader later:

```bash
sudo pacman -S fprintd
fprintd-enroll
fprintd-verify
```

Once at least one finger is enrolled and `fingerprint = true` is set in `~/.config/lock/config`, the lockscreen automatically listens for fingerprint touches alongside password entry via PAM and shows `"Touch the sensor or enter password"` beneath the input field.

---

## Config Options (`~/.config/lock/config`)

| Option | Default | Description |
| --- | --- | --- |
| `theme` | `purple` | Active visual design (`purple` or `blue`) |
| `background` | `wallpaper` | `wallpaper` (swww/hyprpaper/waybar cache) or `/path/to/image.jpg` |
| `dim_timeout` | `150` | Seconds before dimming display backlight (2.5 min) |
| `lock_timeout` | `300` | Seconds before locking session (5 min) |
| `dpms_timeout` | `330` | Seconds before turning screen off via DPMS (5.5 min) |
| `suspend_timeout` | `900` | Seconds before suspend (15 min; skipped while audio/fullscreen video plays) |
| `fingerprint` | `false` | Enable concurrent fingerprint PAM when approved & enrolled |
| `fido2` | `true` | Detect hardware FIDO2/U2F tokens when approved in PAM |
| `strict_privacy` | `false` | Conceal avatar, SSID, notifications, weather city & media at data-provider boundary (`Alt+P` enables anytime; unlocking required to disable) |
| `grace_warning_seconds` | `12` | Pre-lock dim warning before hard lock (manual `Super+L` has zero grace) |
| `auto_clear_seconds` | `15` | Auto-clear partial password input after idle timeout |
| `post_unlock_summary` | `true` | Show discreet security summary after unlock (`milkyway lock --audit`) |
| `audit_retention_days` | `30` | Retention window for sanitized local attempt audit (`0600` inside `0700`) |
| `show_media` | `true` | Show bottom-center media player pill when MPRIS player is active |
| `show_weather` | `true` | Show top-right cached Open-Meteo weather pill |
| `show_notifications` | `true` | Show top-left `swaync` count pill |

## Hardened Security Architecture
- **Process Isolation & Crash Recovery:** `lock.sh` holds an atomic `flock` session lock (preventing duplicate auth windows), issues a single-use cryptographic unlock nonce only released by `PamResult.Success`, has **zero `IpcHandler` unlock vectors**, and immediately engages `hyprlock --immediate-render` if the Quickshell locker crashes or is killed.
- **Concurrent PAM & Proposed Companion Files:** Password input stays active while `fprintd` or `pam_u2f` waits. Review and approve optional PAM companion templates under `lock/pam/` (`hyprlock-fprint.example`, `hyprlock-u2f.example`) before copying into `/etc/pam.d/`.
- **Strict Privacy (`Alt+P`):** Enforced inside data providers (`sys-status`, `notifs`, `notifs-ctl`, `weather`, `next-event`, `wifi`, `wifi-ctl`, `media`, `quick-ctl`) rather than QML blur alone; disabling while locked requires PAM authentication.

---

## Emergency Recovery from TTY (`Ctrl+Alt+F3`)

If a locker hangs or crashes while locked:

```bash
pkill -9 hyprlock   # or: pkill -9 -f "quickshell.*/.config/lock/shell.qml"
loginctl unlock-session
```

Then switch back to your Wayland session (`Ctrl+Alt+F1` or `Ctrl+Alt+F2`).
