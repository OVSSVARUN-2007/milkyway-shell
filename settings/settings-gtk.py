#!/usr/bin/env python3
"""settings-gtk.py — Cross-distro GTK3 / Tkinter fallback window for Milkyway Settings."""

from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

SETTINGS_DIR = Path(__file__).resolve().parent
BACKEND = SETTINGS_DIR / "settings-backend.py"


def backend_call(*args: str) -> dict:
    raw = subprocess.check_output([sys.executable, str(BACKEND), *args], text=True)
    return json.loads(raw)


def launch_gtk(initial_tab: str) -> bool:
    try:
        import gi

        gi.require_version("Gtk", "3.0")
        from gi.repository import Gdk, GdkPixbuf, Gtk
    except Exception:
        return False

    css = b"""
    window, .mw-bg { background-color: #111317; color: #edf1f7; }
    .mw-sidebar { background-color: #0b0d10; border-right: 1px solid rgba(255,255,255,0.10); }
    .mw-card { background-color: #181b21; border: 1px solid rgba(255,255,255,0.10); border-radius: 8px; padding: 10px; }
    .mw-active { border: 1px solid #2dd4bf; border-left: 3px solid #2dd4bf; background-color: rgba(45,212,191,0.14); }
    button { background: #181b21; color: #edf1f7; border: 1px solid rgba(255,255,255,0.12); border-radius: 4px; padding: 6px 12px; }
    button:hover { background: #22262f; border-color: #2dd4bf; }
    button.suggested-action { background: #2dd4bf; color: #091012; font-weight: bold; }
    label.mw-title { font-size: 15px; font-weight: bold; color: #edf1f7; }
    label.mw-sec { font-size: 10px; font-weight: bold; letter-spacing: 0.8px; color: #2dd4bf; }
    label.mw-muted { font-size: 11px; color: #758096; }
    """
    prov = Gtk.CssProvider()
    prov.load_from_data(css)
    Gtk.StyleContext.add_provider_for_screen(
        Gdk.Screen.get_default(), prov, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
    )

    state = {"data": backend_call("--dump")}
    win = Gtk.Window(title="Milkyway Settings")
    win.set_default_size(980, 660)
    win.connect("destroy", Gtk.main_quit)
    logo_svg = SETTINGS_DIR.parent / "assets" / "icons" / "milkyway-settings.svg"
    if logo_svg.is_file():
        try:
            win.set_icon_from_file(str(logo_svg))
        except Exception:
            pass

    root_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
    win.add(root_box)

    stack = Gtk.Stack()
    stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE)
    stack.set_transition_duration(140)

    sidebar = Gtk.StackSidebar()
    sidebar.get_style_context().add_class("mw-sidebar")
    sidebar.set_size_request(210, -1)
    sidebar.set_stack(stack)
    root_box.pack_start(sidebar, False, False, 0)
    root_box.pack_start(stack, True, True, 0)

    def clear_box(box: Gtk.Container) -> None:
        for child in list(box.get_children()):
            box.remove(child)

    def refresh_action(*args: str) -> None:
        state["data"] = backend_call(*args) if args else backend_call("--dump")
        rebuild_pages()

    def make_scroll_page() -> tuple[Gtk.ScrolledWindow, Gtk.Box]:
        sw = Gtk.ScrolledWindow()
        sw.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        box.set_margin_top(16)
        box.set_margin_bottom(20)
        box.set_margin_start(18)
        box.set_margin_end(18)
        sw.add(box)
        return sw, box

    def add_toggle(parent: Gtk.Box, label: str, active: bool, *cmd: str) -> None:
        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        row.get_style_context().add_class("mw-card")
        lbl = Gtk.Label(label=label, xalign=0)
        sw = Gtk.Switch()
        sw.set_active(bool(active))
        sw.connect("state-set", lambda _s, _v: (refresh_action(*cmd), False)[1])
        row.pack_start(lbl, True, True, 0)
        row.pack_end(sw, False, False, 0)
        parent.pack_start(row, False, False, 0)

    pages = {}
    for pid, title in (
        ("wallpapers", "Wallpapers"),
        ("appearance", "Appearance"),
        ("general", "General & HUD"),
        ("lock", "Lock & Idle"),
        ("privacy", "Privacy & Calls"),
        ("keybinds", "Keybinds"),
        ("system", "System"),
    ):
        sw, box = make_scroll_page()
        pages[pid] = box
        stack.add_titled(sw, pid, title)

    def rebuild_pages() -> None:
        d = state["data"]
        cfg = d.get("cfg", {})
        lk = d.get("lock", {})

        # Wallpapers
        wb = pages["wallpapers"]
        clear_box(wb)
        bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        cur_lbl = Gtk.Label(label=f"Current: {Path(d.get('wallpaper_path', '')).name}", xalign=0)
        cur_lbl.get_style_context().add_class("mw-title")
        btn_browse = Gtk.Button(label="Browse Image...")
        btn_browse.connect("clicked", lambda _b: refresh_action("--browse-wallpaper"))
        btn_accent = Gtk.Button(label=f"Auto-Accent: {'ON' if d.get('wallpaper_mode') else 'OFF'}")
        if d.get("wallpaper_mode"):
            btn_accent.get_style_context().add_class("suggested-action")
        btn_accent.connect("clicked", lambda _b: refresh_action("--toggle-wallpaper-mode"))
        bar.pack_start(cur_lbl, True, True, 0)
        bar.pack_end(btn_accent, False, False, 0)
        bar.pack_end(btn_browse, False, False, 0)
        wb.pack_start(bar, False, False, 0)

        flow = Gtk.FlowBox()
        flow.set_valign(Gtk.Align.START)
        flow.set_max_children_per_line(3)
        flow.set_min_children_per_line(2)
        flow.set_column_spacing(10)
        flow.set_row_spacing(10)
        flow.set_selection_mode(Gtk.SelectionMode.NONE)
        for wp in d.get("wallpapers", []):
            card = Gtk.Button()
            card.get_style_context().add_class("mw-card")
            if wp["path"] == d.get("wallpaper_path"):
                card.get_style_context().add_class("mw-active")
            vbox = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
            try:
                pb = GdkPixbuf.Pixbuf.new_from_file_at_scale(wp["path"], 240, 135, False)
                vbox.pack_start(Gtk.Image.new_from_pixbuf(pb), False, False, 0)
            except Exception:
                pass
            lbl = Gtk.Label(label=wp["label"], xalign=0)
            vbox.pack_start(lbl, False, False, 0)
            card.add(vbox)
            card.connect("clicked", lambda _b, p=wp["path"]: refresh_action("--apply-wallpaper", p))
            flow.add(card)
        wb.pack_start(flow, False, False, 0)

        # Appearance
        ab = pages["appearance"]
        clear_box(ab)
        l_hdr = Gtk.Label(label="BAR LAYOUT", xalign=0)
        l_hdr.get_style_context().add_class("mw-sec")
        ab.pack_start(l_hdr, False, False, 0)
        l_flow = Gtk.FlowBox(max_children_per_line=3, min_children_per_line=2, column_spacing=8, row_spacing=8)
        l_flow.set_selection_mode(Gtk.SelectionMode.NONE)
        for lay in d.get("layouts", []):
            b = Gtk.Button(label=lay["label"])
            if lay["id"] == d.get("theme"):
                b.get_style_context().add_class("suggested-action")
            b.connect("clicked", lambda _btn, i=lay["id"]: refresh_action("--set-layout", i))
            l_flow.add(b)
        ab.pack_start(l_flow, False, False, 0)

        p_hdr = Gtk.Label(label="COLOR PALETTE", xalign=0)
        p_hdr.get_style_context().add_class("mw-sec")
        ab.pack_start(p_hdr, False, False, 0)
        p_flow = Gtk.FlowBox(max_children_per_line=4, min_children_per_line=2, column_spacing=8, row_spacing=8)
        p_flow.set_selection_mode(Gtk.SelectionMode.NONE)
        for pal in d.get("palettes", []):
            b = Gtk.Button(label=pal["label"])
            if pal["id"] == d.get("palette") and not d.get("wallpaper_mode"):
                b.get_style_context().add_class("suggested-action")
            b.connect("clicked", lambda _btn, i=pal["id"]: refresh_action("--set-palette", i))
            p_flow.add(b)
        ab.pack_start(p_flow, False, False, 0)

        s_hdr = Gtk.Label(label="ACTIVE UI STYLE", xalign=0)
        s_hdr.get_style_context().add_class("mw-sec")
        ab.pack_start(s_hdr, False, False, 0)
        s_flow = Gtk.FlowBox(max_children_per_line=4, min_children_per_line=1, column_spacing=6, row_spacing=6)
        s_flow.set_selection_mode(Gtk.SelectionMode.NONE)
        for st_obj in (d.get("ui_styles") or [{"id": "minimal", "label": "Normal Minimal"}]):
            b = Gtk.Button(label=st_obj["label"])
            if d.get("popup_style") == st_obj["id"]:
                b.get_style_context().add_class("suggested-action")
            b.connect("clicked", lambda _btn, s=st_obj["id"]: refresh_action("--ui-style", s))
            s_flow.add(b)
        ab.pack_start(s_flow, False, False, 0)

        # General
        gb = pages["general"]
        clear_box(gb)
        add_toggle(gb, "24-Hour Clock Format", cfg.get("clock", {}).get("format_24h", False), "--toggle", "clock.format_24h")
        add_toggle(gb, "Fahrenheit Weather Unit", cfg.get("weather", {}).get("unit") == "fahrenheit", "--toggle-weather-unit")
        add_toggle(gb, "Pomodoro Auto-DND", cfg.get("pomodoro", {}).get("auto_dnd", False), "--toggle", "pomodoro.auto_dnd")
        add_toggle(gb, "Volume Change Island Toast", cfg.get("transients", {}).get("volume", True), "--toggle", "transients.volume")
        add_toggle(gb, "Brightness Change Island Toast", cfg.get("transients", {}).get("brightness", True), "--toggle", "transients.brightness")

        # Lock & Idle
        lb = pages["lock"]
        clear_box(lb)
        act_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        for lbl, args in (
            ("Preview Lock Screen", ("--lock-preview",)),
            ("Change Avatar (~/.face)", ("--lock-avatar",)),
            ("Reset Avatar", ("--lock-avatar-reset",)),
        ):
            b = Gtk.Button(label=lbl)
            b.connect("clicked", lambda _b, a=args: refresh_action(*a))
            act_row.pack_start(b, True, True, 0)
        lb.pack_start(act_row, False, False, 0)
        add_toggle(lb, "Show Greeting on Lockscreen", lk.get("show_greeting", True), "--lock-toggle", "show_greeting")
        add_toggle(lb, "Hide Notification Bodies on Lockscreen", lk.get("notif_privacy", False), "--lock-toggle", "notif_privacy")
        add_toggle(lb, "Auto-Mute Microphone on Lock", lk.get("mute_mic_on_lock", False), "--lock-toggle", "mute_mic_on_lock")
        add_toggle(lb, "Inhibit Idle on Fullscreen", cfg.get("idle", {}).get("inhibit_on_fullscreen", True), "--toggle", "idle.inhibit_on_fullscreen")
        add_toggle(lb, "Inhibit Idle on Media Playback", cfg.get("idle", {}).get("inhibit_on_media", True), "--toggle", "idle.inhibit_on_media")

        # Privacy
        pb_box = pages["privacy"]
        clear_box(pb_box)
        p_btn = Gtk.Button(label="Disable Meeting Privacy" if d.get("privacy_active") else "Enable Meeting & Screen-Share Privacy")
        if d.get("privacy_active"):
            p_btn.get_style_context().add_class("suggested-action")
        p_btn.connect("clicked", lambda _b: refresh_action("--privacy-toggle"))
        pb_box.pack_start(p_btn, False, False, 0)
        add_toggle(pb_box, "Auto-Enable Privacy on Screen Share", cfg.get("privacy", {}).get("auto_meeting_on_share", True), "--toggle", "privacy.auto_meeting_on_share")
        add_toggle(pb_box, "Shield Notification & Clipboard Previews", cfg.get("privacy", {}).get("shield_previews", True), "--toggle", "privacy.shield_previews")
        add_toggle(pb_box, "Redact Sensitive Apps", cfg.get("privacy", {}).get("redact_sensitive_apps", True), "--toggle", "privacy.redact_sensitive_apps")

        # Keybinds
        kb = pages["keybinds"]
        clear_box(kb)
        for item in d.get("keybinds", []):
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
            row.get_style_context().add_class("mw-card")
            k_lbl = Gtk.Label(label=item["keys"], xalign=0)
            k_lbl.set_size_request(150, -1)
            a_lbl = Gtk.Label(label=item["action"], xalign=0)
            row.pack_start(k_lbl, False, False, 0)
            row.pack_start(a_lbl, True, True, 0)
            kb.pack_start(row, False, False, 0)

        # System
        sb = pages["system"]
        clear_box(sb)
        info = Gtk.Label(label=f"Milkyway Shell v{d.get('version', '6.1.0')} · {d.get('distro', {}).get('pretty', 'Linux')}", xalign=0)
        info.get_style_context().add_class("mw-title")
        sb.pack_start(info, False, False, 0)
        s_btns = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        for lbl, args in (
            ("Export Snapshot", ("--export-snapshot",)),
            ("Restart Shell", ("--restart-shell",)),
            ("Update System", ("--run-update",)),
            ("Run Doctor", ("--run-doctor",)),
        ):
            b = Gtk.Button(label=lbl)
            b.connect("clicked", lambda _b, a=args: refresh_action(*a))
            s_btns.pack_start(b, True, True, 0)
        sb.pack_start(s_btns, False, False, 0)
        for svc in d.get("services", []):
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
            row.get_style_context().add_class("mw-card")
            row.pack_start(Gtk.Label(label=svc["name"], xalign=0), True, True, 0)
            row.pack_end(Gtk.Label(label=svc["state"], xalign=1), False, False, 0)
            sb.pack_start(row, False, False, 0)

        win.show_all()

    rebuild_pages()
    if initial_tab in pages:
        stack.set_visible_child_name(initial_tab)
    Gtk.main()
    return True


def launch_tk() -> None:
    import tkinter as tk
    from tkinter import ttk

    st = backend_call("--dump")
    root = tk.Tk()
    root.title("Milkyway Settings")
    root.geometry("860x580")
    root.configure(bg="#0d101c")

    nb = ttk.Notebook(root)
    nb.pack(fill=tk.BOTH, expand=True, padx=10, pady=10)

    for tab_name in ("Wallpapers", "Appearance", "Lock & Idle", "System"):
        frm = tk.Frame(nb, bg="#121626")
        nb.add(frm, text=tab_name)
        if tab_name == "Wallpapers":
            for wp in st.get("wallpapers", []):
                tk.Button(
                    frm, text=wp["label"], bg="#181d30", fg="#f3f4ff",
                    command=lambda p=wp["path"]: backend_call("--apply-wallpaper", p)
                ).pack(fill=tk.X, padx=12, pady=3)
        elif tab_name == "Appearance":
            for lay in st.get("layouts", []):
                tk.Button(
                    frm, text=f"Layout: {lay['label']}", bg="#181d30", fg="#f3f4ff",
                    command=lambda i=lay["id"]: backend_call("--set-layout", i)
                ).pack(fill=tk.X, padx=12, pady=3)
        elif tab_name == "Lock & Idle":
            tk.Button(
                frm, text="Preview Lock Screen", bg="#8b7cff", fg="#0d101c",
                command=lambda: backend_call("--lock-preview")
            ).pack(fill=tk.X, padx=12, pady=8)
        else:
            tk.Label(
                frm,
                text=f"Milkyway Shell v{st.get('version', '6.1.0')} ({st.get('distro', {}).get('pretty', 'Linux')})",
                bg="#121626", fg="#f3f4ff",
            ).pack(pady=16)

    root.mainloop()


def main() -> None:
    tab = sys.argv[1] if len(sys.argv) > 1 else "wallpapers"
    if not launch_gtk(tab):
        launch_tk()


if __name__ == "__main__":
    main()
