# waybar-arch-V (v3)

Minimalist black-glass **Waybar + eww** desktop shell (v3) for Arch Linux + Hyprland, sharing one modular backend of event-driven scripts, live-updating popups, and systemd user services.

## Themes

- **`floating-purple`** (primary): Floating pill black-glass bar (`rgba(8, 8, 14, 0.70)`) with subtle purple glow (`#8b5cf6`), workspaces 1–5 with active pill + bottom dot, date/clock pills, integrated **Dynamic Island** media pill (clicks open the expanded card with seekbar, synced LRCLIB lyrics, live cava bars, and album-art color tinting), notification bell, CPU/RAM, volume, brightness, Bluetooth, Wi-Fi, battery, Open-Meteo weather, tray, **Themes switcher icon (`󰏘`)**, quick settings, and red-ring power button.
- **`flat-blue`**: Full-width gradient dark-glass bar (`#4f6bff` -> `#7c5cff`), workspaces 1–5, active window with app icon, centered `Date | Time` pill, right-aligned media pill (circular album art, track title, green bars) opening the **Media Popup**, CPU icon opening live **System Performance**, and all shared popups restyled via theme variables.
- Additional built-in palettes: **`floating-blue`**, **`flat-purple`**, **`emerald-glass`**, and **`crimson-glass`**.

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

### Theme Switching
```bash
# Built-in themes (floating black-glass & flat full-width variants)
~/.config/waybar/switch-theme.sh floating-purple --fixed
~/.config/waybar/switch-theme.sh flat-blue --fixed
~/.config/waybar/switch-theme.sh floating-blue --fixed
~/.config/waybar/switch-theme.sh flat-purple --fixed
~/.config/waybar/switch-theme.sh emerald-glass --fixed
~/.config/waybar/switch-theme.sh crimson-glass --fixed
```
You can also switch themes and toggle **Wallpaper Color Mode** directly from the **Quick Settings** popup!

### Wallpaper Color Mode
```bash
# Enable dynamic colors from current hyprpaper/cached wallpaper (uses matugen -> pywal -> ImageMagick/Pillow)
~/.config/waybar/switch-theme.sh floating-purple --wallpaper

# Or specify a wallpaper path explicitly
~/.config/waybar/switch-theme.sh flat-blue --wallpaper /path/to/wallpaper.jpg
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
- **Calendar source**:
  - **khal**: Run `khal configure` (using `vdirsyncer` for CalDAV/Google Calendar) — upcoming 7 days appear automatically below the month grid.
  - **gcalcli**: Run `gcalcli list` to authenticate Google Calendar — upcoming 7 days appear automatically.
- **Transient events**: Toggle `volume`, `brightness`, `charger`, `low_battery`, or `notification` to `false` to disable individual island pop-ins.
- **Pomodoro lengths**: Edit `focus_min`, `short_break_min`, `long_break_min`, and `cycles_before_long`.

---

## Structure
```
~/.config/waybar/
  config.jsonc                 # Shared Waybar module definitions
  colors.css                   # Generated shared CSS variables
  switch-theme.sh              # Theme & wallpaper-palette switcher
  themes/
    floating-purple/           # Theme A config.jsonc + style.css
    flat-blue/                 # Theme B config.jsonc + style.css
  scripts/                     # generate-colors, extract-accent, launcher, power-menu, reload, hypr-ipc-watcher, start-shell, wallpaper-hook

~/.config/eww/
  eww.yuck / eww.scss          # Variables, listeners, popup_frame, shared glass styles
  colors.scss                  # Generated shared SCSS variables
  colors-art.scss              # Dynamic dominant album-art tint
  windows/                     # One .yuck file per popup/island
  scripts/                     # Modular event-driven scripts (media, cava, lyrics, clock, audio, brightness, network, bluetooth, battery, weather, sysperf, calendar, notifications, quicksettings, transient, popup-toggle)

~/.config/systemd/user/        # eww-daemon, waybar-shell, waybar-media, waybar-clock, waybar-notif-watcher, waybar-hypr-ipc, waybar-shell.target
```
