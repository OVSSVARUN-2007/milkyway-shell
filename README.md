# waybar-arch-V (v4)

Liquid water-glass **Waybar + eww** desktop shell (v4) for Arch Linux + Hyprland, sharing one modular backend of event-driven scripts, Google Calendar `.ics` integration, productivity tools, and systemd user services.

## Bar Styles

Switch between 7 distinct Waybar + eww bar styles from **Quick Settings (`󰒓`) → `Styles` tab** or via CLI (`~/.config/waybar/switch-theme.sh <style>`):
- **`glassmorphism`**: Translucent frosted pills, soft blur, and thin light borders (`Catppuccin` / `Tokyo Night`).
- **`liquid-glass`**: Apple-style Liquid Glass with specular top-edge highlight, soft inner glow, and rounded capsule pills (`Rosé Pine` / `Dracula`).
- **`floating-islands`** (default): Separate grouped floating pills on a completely transparent bar (`Dynamic Island` center, grouped sys & status islands).
- **`neumorphism`**: Soft inner and outer tactile bevel shadows on a same-color `Nord` surface.
- **`cyberpunk-neon`**: Dark sharp-edged bar with neon cyan-magenta borders and HUD glow (`Dracula` / `Tokyo Night`).
- **`minimal-flat`**: Thin `32px` full-width flat bar with crisp text and icons only — no pill boxes (`Gruvbox` / `Nord`).
- **`dock-center`**: Compact centered dock pill with essential modules grouped tight (`Catppuccin`).

Backward-compatible aliases (`floating-purple` -> `floating-islands`, `flat-blue` -> `minimal-flat`) are preserved in `switch-theme.sh`.

---

## Dependencies

Run `./install-deps.sh` or install manually:

### Official Repositories (`pacman`)
```bash
sudo pacman -S --needed \
  waybar swaync rofi cava playerctl brightnessctl grim slurp wf-recorder \
  hyprsunset networkmanager bluez bluez-utils power-profiles-daemon \
  matugen python-pillow imagemagick jq socat curl bc pamixer libpulse \
  pipewire-pulse wireplumber inotify-tools wl-clipboard inter-font \
  ttf-jetbrains-mono-nerd khal
```

### AUR (`yay` or `paru`)
```bash
yay -S --needed eww wlogout
```

> **Optional calendar sources:** `khal` (official repo) or `gcalcli` (AUR). If neither is configured, the upcoming-events list in the Calendar popup is hidden automatically.

---

## Setup & Launch (Hyprland + systemd)

All Waybar, eww, and watcher services are scoped with `ConditionEnvironment=HYPRLAND_INSTANCE_SIGNATURE` so they **only** run inside Hyprland (leaving other desktop environments such as COSMIC untouched).

### 1. Symlinks (already configured by setup)
- `~/.config/waybar` -> `~/Desktop/Projects/waybar-arch/waybar`
- `~/.config/eww` -> `~/Desktop/Projects/waybar-arch/eww`
- `~/.config/hypr/waybar-eww.conf` -> `~/Desktop/Projects/waybar-arch/hypr/waybar-eww.conf`
- `~/.config/systemd/user/*.service` and `waybar-shell.target`

### 2. Enable systemd user services
```bash
systemctl --user daemon-reload
systemctl --user enable waybar-shell.target eww-daemon.service waybar-shell.service \
  waybar-media.service waybar-clock.service waybar-notif-watcher.service waybar-hypr-ipc.service
```

### 3. Hyprland configuration (`~/.config/hypr/hyprland.conf`)
Ensure `~/.config/hypr/hyprland.conf` sources `waybar-eww.conf` (and does **not** autostart `mako` or a duplicate bare `waybar`):
```ini
source = ~/.config/hypr/waybar-eww.conf
```
Inside `waybar-eww.conf`:
- Propagates `WAYLAND_DISPLAY`, `XDG_CURRENT_DESKTOP`, and `HYPRLAND_INSTANCE_SIGNATURE` to systemd.
- Starts `swaync` and `~/.config/waybar/scripts/start-shell.sh`.
- Applies Hyprland layer rules (`blur`, `ignore_alpha 0.2`, `no_anim` on backdrop).
- Binds non-consuming `Escape` (`bindn = , Escape, exec, ~/.config/eww/scripts/popup-toggle.sh --escape`) to close popups or collapse the island without stealing focus.

---

## Usage

### Style Switching
```bash
# 7 Built-in Bar Styles
~/.config/waybar/switch-theme.sh glassmorphism --fixed
~/.config/waybar/switch-theme.sh liquid-glass --fixed
~/.config/waybar/switch-theme.sh floating-islands --fixed
~/.config/waybar/switch-theme.sh neumorphism --fixed
~/.config/waybar/switch-theme.sh cyberpunk-neon --fixed
~/.config/waybar/switch-theme.sh minimal-flat --fixed
~/.config/waybar/switch-theme.sh dock-center --fixed
```
You can also switch styles and toggle **Wallpaper Color Mode** directly from **Quick Settings → `Styles` tab**!

### Wallpaper Color Mode
```bash
# Enable dynamic colors from current hyprpaper/cached wallpaper (uses matugen -> pywal -> ImageMagick/Pillow)
~/.config/waybar/switch-theme.sh glassmorphism --wallpaper

# Or specify a wallpaper path explicitly
~/.config/waybar/switch-theme.sh liquid-glass --wallpaper /path/to/wallpaper.jpg
```
To auto-update colors whenever your wallpaper setter changes the wallpaper, call:
```bash
~/.config/waybar/scripts/wallpaper-hook.sh /path/to/new-wallpaper.jpg
```

### Live CSS/SCSS Hot-Reload
```bash
# Single hot-reload
~/.config/waybar/scripts/reload.sh

# Auto-reload whenever CSS/SCSS/Yuck files change
~/.config/waybar/scripts/reload.sh --watch
```

---

## Configuration

### Shell Config (`~/.config/waybar-shell/config.json`)
Created automatically on first run with these defaults:
```json
{
  "weather": {
    "lat": null,
    "lon": null,
    "city": "",
    "unit": "celsius"
  },
  "pomodoro": {
    "focus_min": 25,
    "short_break_min": 5,
    "long_break_min": 15,
    "cycles_before_long": 4
  },
  "clock": {
    "format_24h": false
  },
  "calendar": {
    "source": "auto",
    "open_cmd": ""
  },
  "transients": {
    "volume": true,
    "brightness": true,
    "charger": true,
    "low_battery": true,
    "notification": true
  }
}
```
- **Weather location**: Set `weather.lat` and `weather.lon` (and optional `weather.city`) to override automatic IP geolocation. Cached for 30 minutes.
- **Calendar & Google Calendar Integration**:
  - **Built-in Google Calendar (`.ics`)**: Open **Calendar → `Google Agenda` tab**, paste your Google Calendar *Secret address in iCal format* (`.ics` URL), and click **Save** (or add it to `calendar.ics_urls` in `~/.config/waybar-shell/config.json`). Events for the next 7 days sync automatically and show dot indicators on calendar dates.
  - **Local CLI fallback (`khal` / `gcalcli`)**: Supported automatically if configured.
- **Productivity Hub (Quick Settings → `Focus` tab & `Controls` tab)**:
  - **Focus Mode**: 1-click toggle that enables DND + starts Pomodoro Focus + turns on Caffeine.
  - **Quick Tasks**: Persistent inline checklist (`Add`, toggle done, `Clear Done`).
  - **Clipboard History**: Background `wl-paste` watcher (`waybar-clipboard.service`) + `rofi` clipboard picker.
  - **Caffeine & Color Picker**: Idle inhibitor (`systemd-inhibit`) and `hyprpicker` hex color copy.
- **Transient events**: Toggle `volume`, `brightness`, `charger`, `low_battery`, or `notification` to `false` to disable individual island pop-ins.
- **Pomodoro lengths**: Edit `focus_min`, `short_break_min`, `long_break_min`, and `cycles_before_long`.

---

## Structure
```
~/.config/waybar/
  config.jsonc                 # Shared Waybar module definitions
  colors.css                   # Generated shared CSS variables
  switch-theme.sh              # Theme & wallpaper-palette switcher
  themes/                      # 7 Bar Styles (glassmorphism, liquid-glass, floating-islands, neumorphism, cyberpunk-neon, minimal-flat, dock-center)
  scripts/                     # generate-colors, extract-accent, launcher, power-menu, reload, hypr-ipc-watcher, start-shell, wallpaper-hook

~/.config/eww/
  eww.yuck / eww.scss          # Variables, listeners, popup_frame, shared glass styles
  colors.scss                  # Generated shared SCSS variables
  colors-art.scss              # Dynamic dominant album-art tint
  windows/                     # One .yuck file per popup/island
  scripts/                     # Modular event-driven scripts (media, cava, lyrics, clock, audio, brightness, network, bluetooth, battery, weather, sysperf, calendar, notifications, quicksettings, transient, popup-toggle)

~/.config/systemd/user/        # eww-daemon, waybar-shell, waybar-media, waybar-clock, waybar-notif-watcher, waybar-hypr-ipc, waybar-shell.target
```
