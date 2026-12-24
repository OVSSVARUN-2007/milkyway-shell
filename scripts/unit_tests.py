#!/usr/bin/env python3
"""Unit tests for Milkyway Shell v7.0.0 core architecture, style engine, snapshots, and AI safety."""

import importlib.util
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
REPO_DIR = pathlib.Path(__file__).resolve().parent.parent


def load_module(name: str, path: pathlib.Path):
    spec = importlib.util.spec_from_file_location(name, str(path))
    assert spec and spec.loader
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class TestStyleEngine(unittest.TestCase):
    def setUp(self):
        self.engine = load_module("style_engine", REPO_DIR / "scripts" / "style-engine.py")
        self.registry = self.engine.load_registry()
        self.smap = self.engine.get_style_map(self.registry)

    def test_registry_has_28_unique_styles(self):
        self.assertEqual(len(self.smap), 28)
        expected_core = {"glass", "liquid", "minimal", "neumorphic", "cyberpunk", "oled", "material", "tui"}
        self.assertTrue(expected_core.issubset(self.smap.keys()))

    def test_every_style_resolves_required_tokens(self):
        required = {
            "id", "surface_opacity", "border_width_px", "radius_px", "blur_mode",
            "glow_intensity", "shadow_mode", "gradient_mode", "card_bg_css",
            "surface_bg", "border_color", "accent", "text_primary",
        }
        for style_id in self.smap:
            tokens = self.engine.build_tokens(style_id=style_id)
            self.assertTrue(tokens["valid_request"], f"{style_id} should validate")
            for key in required:
                self.assertIn(key, tokens, f"{style_id} missing {key}")

    def test_invalid_style_falls_back_to_glass(self):
        resolved, valid = self.engine.resolve_style("nonexistent-style-xyz", self.registry)
        self.assertFalse(valid)
        self.assertEqual(resolved["id"], "glass")


class TestShellConfigMigration(unittest.TestCase):
    def test_v601_migration_and_rollback(self):
        with tempfile.TemporaryDirectory() as td:
            cfg_dir = pathlib.Path(td) / "waybar-shell"
            cfg_dir.mkdir(parents=True, exist_ok=True)
            v6_path = cfg_dir / "config.json"
            v6_data = {
                "schema_version": 601,
                "appearance": {"theme": "liquid-glass", "palette": "nord", "popup_style": "glass", "surface_alpha": 0.9},
                "privacy": {"auto_dnd_on_call": True},
            }
            v6_path.write_text(json.dumps(v6_data), encoding="utf-8")

            env = os.environ.copy()
            env["XDG_CONFIG_HOME"] = td
            env["XDG_CACHE_HOME"] = str(pathlib.Path(td) / "cache")

            subprocess.check_call(
                [sys.executable, str(REPO_DIR / "eww" / "scripts" / "shell-config.py"), "--validate"],
                env=env,
                stdout=subprocess.DEVNULL,
            )

            migrated = json.loads(v6_path.read_text(encoding="utf-8"))
            self.assertEqual(migrated["schema_version"], 700)
            self.assertEqual(migrated["appearance"]["theme"], "liquid-glass")
            self.assertEqual(migrated["appearance"]["palette"], "nord")
            self.assertEqual(migrated["appearance"]["ui_style"], "glass")

            backups = list((cfg_dir / "backups").rglob("config.json"))
            self.assertTrue(len(backups) >= 1, "Pre-migration backup must exist")

            subprocess.check_call(
                [sys.executable, str(REPO_DIR / "eww" / "scripts" / "shell-config.py"), "--rollback"],
                env=env,
                stdout=subprocess.DEVNULL,
            )
            restored = json.loads(v6_path.read_text(encoding="utf-8"))
            self.assertEqual(restored["schema_version"], 601)


class TestAiSafetyClassifier(unittest.TestCase):
    def setUp(self):
        self.ai = load_module("ai_assist", REPO_DIR / "scripts" / "ai-assist.py")

    def test_high_risk_commands_flagged(self):
        for cmd in ["rm -rf /tmp/test", "sudo dd if=/dev/zero of=/dev/sda", "mkfs.ext4 /dev/sdb1"]:
            res = self.ai.classify_command(cmd)
            self.assertEqual(res["risk"], "HIGH", f"Expected HIGH for {cmd}")
            self.assertEqual(res["confirm_word"], "CONFIRM")

    def test_medium_and_low_risk_commands(self):
        self.assertEqual(self.ai.classify_command("sudo pacman -Syu")["risk"], "MEDIUM")
        self.assertEqual(self.ai.classify_command("systemctl restart bluetooth")["risk"], "MEDIUM")
        self.assertEqual(self.ai.classify_command("hyprctl monitors -j")["risk"], "LOW")


class TestBusClientAndDaemonState(unittest.TestCase):
    def test_missing_socket_fails_gracefully(self):
        with tempfile.TemporaryDirectory() as td:
            bus = load_module("bus_client", REPO_DIR / "scripts" / "bus_client.py")
            sock = pathlib.Path(td) / "nonexistent.sock"
            self.assertIsNone(bus.ping(sock_path=sock))
            self.assertIsNone(bus.get_state(sock_path=sock))


class TestWaybarThemesAndHelpers(unittest.TestCase):
    def test_all_waybar_themes_parse_and_include_tray_drawer(self):
        import re
        token_re = re.compile(r'("(?:\\.|[^"\\])*")|//[^\n]*|/\*.*?\*/', re.DOTALL)
        themes = sorted((REPO_DIR / "waybar" / "themes").glob("*/config.jsonc"))
        self.assertGreaterEqual(len(themes), 9)
        for p in themes:
            raw = p.read_text(encoding="utf-8")
            cleaned = re.sub(r",(\s*[}\]])", r"\1", token_re.sub(lambda m: m.group(1) or "", raw))
            data = json.loads(cleaned)
            flat = json.dumps(data)
            self.assertIn("group/tray-drawer", flat, f"{p} missing group/tray-drawer")

    def test_clock_bar_date_and_distro_logo_v72(self):
        out_date = subprocess.check_output(
            [str(REPO_DIR / "eww" / "scripts" / "clock-bar.sh"), "--date"], text=True
        )
        d = json.loads(out_date)
        self.assertEqual(d["class"], "date")
        self.assertTrue(len(d["text"]) > 4)

        out_logo = subprocess.check_output(
            [str(REPO_DIR / "waybar" / "scripts" / "distro-logo.sh"), "--bar"], text=True
        )
        logo = json.loads(out_logo)
        self.assertIn("Milkyway v7.2.0", logo["tooltip"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
