Name:           milkyway-shell
Version:        8.0.5
Release:        1%{?dist}
Summary:        Modular, event-driven Hyprland desktop shell (Meridian + 12 palettes)

License:        MIT
URL:            https://github.com/OVSSVARUN-2007/waybar-arch-V
Source0:        %{url}/archive/refs/tags/v%{version}.tar.gz
BuildArch:      noarch

Requires:       hyprland
Requires:       waybar
Requires:       hyprlock
Requires:       hypridle
Requires:       rofi
Requires:       jq
Requires:       python3
Requires:       python3-dbus
Requires:       python3-gobject
Requires:       socat
Requires:       curl
Requires:       pamixer
Requires:       playerctl
Requires:       inotify-tools

Recommends:     eww
Recommends:     quickshell
Recommends:     swaync
Recommends:     wlogout
Recommends:     brightnessctl
Recommends:     grim
Recommends:     slurp
Recommends:     wl-clipboard
Recommends:     tesseract

%description
Milkyway Shell is a modular, event-driven Hyprland desktop shell unifying
Waybar, Eww popups, Quickshell Launcher/Settings/Lockscreen, SwayNC, Rofi,
Wlogout, and hardware telemetry with Minimal Flat + Normal Minimal styling.

%prep
%autosetup -n waybar-arch-V-%{version}

%install
mkdir -p %{buildroot}%{_datadir}/%{name}
cp -a assets config core eww extensions hypr launcher lock rofi scripts settings styles swaync systemd ui waybar wlogout \
  config.example.json install.sh install-deps.sh README.md CHANGELOG.md LICENSE VERSION \
  %{buildroot}%{_datadir}/%{name}/

mkdir -p %{buildroot}%{_bindir}
cat > %{buildroot}%{_bindir}/milkyway <<'EOF'
#!/usr/bin/env bash
exec /usr/share/milkyway-shell/scripts/milkyway "$@"
EOF
chmod 0755 %{buildroot}%{_bindir}/milkyway

install -Dm644 assets/desktop/milkyway-settings.desktop \
  %{buildroot}%{_datadir}/applications/milkyway-settings.desktop

%files
%license LICENSE
%doc README.md CHANGELOG.md
%{_bindir}/milkyway
%{_datadir}/%{name}
%{_datadir}/applications/milkyway-settings.desktop

%changelog
* Sun Dec 20 2026 OVSSVARUN-2007 <orugantivarun.2007@gmail.com> - 7.0.0-1
- Release Milkyway Shell v7.0.0 with unified milkywayd bus, schema v700, 28 UI styles, Theme Studio, and modular multi-distro packaging
