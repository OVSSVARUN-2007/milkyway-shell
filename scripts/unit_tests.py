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
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


class TestStyleEngine(unittest.TestCase):
    def setUp(self):
        self.engine = load_module("style_engine", REPO_DIR / "scripts" / "style-engine.py")
        self.registry = self.engine.load_registry()
        self.smap = self.engine.get_style_map(self.registry)

    def test_registry_has_active_minimal_style(self):
        self.assertGreaterEqual(len(self.smap), 1)
        self.assertIn("minimal", self.smap)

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

    def test_invalid_style_falls_back_to_minimal(self):
        resolved, valid = self.engine.resolve_style("nonexistent-style-xyz", self.registry)
        self.assertFalse(valid)
        self.assertEqual(resolved["id"], "minimal")


class TestShellConfigMigration(unittest.TestCase):
    def test_v601_migration_and_rollback(self):
        with tempfile.TemporaryDirectory() as td:
            cfg_dir = pathlib.Path(td) / "waybar-shell"
            cfg_dir.mkdir(parents=True, exist_ok=True)
            v6_path = cfg_dir / "config.json"
            v6_data = {
                "schema_version": 601,
                "appearance": {"theme": "minimal-flat", "palette": "nord", "popup_style": "minimal", "surface_alpha": 0.9},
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
            self.assertEqual(migrated["appearance"]["theme"], "minimal-flat")
            self.assertEqual(migrated["appearance"]["palette"], "nord")
            self.assertEqual(migrated["appearance"]["ui_style"], "minimal")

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
        self.assertGreaterEqual(len(themes), 1)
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


class TestMathEngineAndLauncher(unittest.TestCase):
    def setUp(self):
        self.me = load_module("math_engine", REPO_DIR / "scripts" / "math_engine.py")
        self.launcher = load_module("search_engine", REPO_DIR / "launcher" / "search-engine.py")

    def test_calculus_integrals_derivatives_limits_odes(self):
        self.assertEqual(self.me.eval_math_str("what is integral of x^2"), "x^3/3 + C")
        self.assertEqual(self.me.eval_math_str("integrate x * e^(x^2)"), "e^(x^2)/2 + C")
        self.assertEqual(self.me.eval_math_str("definite integral of x^2 from 0 to 3"), "9")
        # Numeric fallback for non-elementary Gaussian/Fresnel integrals
        res_num = float(self.me.eval_math_str("integrate sin(x^2) from 0 to 1"))
        self.assertAlmostEqual(res_num, 0.3102683017, places=6)

        self.assertEqual(self.me.eval_math_str("2nd derivative of x^4 - 3x^2 + 5"), "12*x^2 - 6")
        self.assertEqual(self.me.eval_math_str("limit (1 - cos(x))/x^2 as x->0"), "1/2")
        self.assertEqual(self.me.eval_math_str("limit (x - sin(x))/x^3 as x->0"), "1/6")
        self.assertEqual(self.me.eval_math_str("limit (1 + 2/x)^(3x) as x->inf"), "e^6")
        self.assertEqual(self.me.eval_math_str("solve y'' + 4y = 0"), "y(x) = (C1*cos(2*x) + C2*sin(2*x))")
        self.assertEqual(self.me.eval_math_str("taylor sin(x) around 0 order 5"), "x^5/120 - x^3/6 + x")

    def test_linear_algebra_matrices_and_vectors(self):
        self.assertEqual(self.me.eval_math_str("det([[1,2,3],[0,1,4],[5,6,0]])"), "1")
        self.assertEqual(self.me.eval_math_str("inv([[1,2],[3,4]])"), "[[-2, 1], [3/2, -1/2]]")
        self.assertEqual(self.me.eval_math_str("rref([[1,2,3],[4,5,6]])"), "[[1, 0, -1], [0, 1, 2]]")
        self.assertEqual(self.me.eval_math_str("eigenvalues([[4,1],[2,3]])"), "5, 2")
        self.assertEqual(self.me.eval_math_str("dot([1,2,3], [4,5,6])"), "32")
        self.assertEqual(self.me.eval_math_str("cross([1,2,3], [4,5,6])"), "[-3, 6, -3]")
        self.assertEqual(self.me.eval_math_str("solve 2x + y = 5, x - y = 1"), "x = 2, y = 1")

    def test_classical_and_coordinate_geometry(self):
        self.assertEqual(self.me.eval_math_str("distance (0,0) to (3,4)"), "5")
        self.assertEqual(self.me.eval_math_str("line through (1,2) and (3,8)"), "y = 3x - 1")
        self.assertEqual(self.me.eval_math_str("line intersect x + y = 5 and 2x - y = 1"), "(2, 3)")
        self.assertEqual(self.me.eval_math_str("distance from (1,2) to line 3x + 4y - 5 = 0"), "1.2")
        self.assertEqual(self.me.eval_math_str("circle (0,0), (4,0), (0,3)"), "Center (2, 1.5), r = 2.5")
        self.assertEqual(self.me.eval_math_str("circle x^2 + y^2 - 4x + 6y - 12 = 0"), "Center (2, -3), r = 5")
        self.assertEqual(self.me.eval_math_str("parabola y^2 = 12x"), "Focus (3, 0), Vertex (0, 0)")
        self.assertEqual(self.me.eval_math_str("ellipse a=5 b=3"), "e = 0.8, foci (±4, 0)")
        self.assertEqual(self.me.eval_math_str("triangle sides 5, 12, 13"), "Area = 30")
        tri = self.me.evaluate_math_query("triangle (0,0), (4,0), (0,3)")
        self.assertIsNotNone(tri)
        self.assertEqual(tri["answer"], "Area = 6")
        self.assertTrue(len(tri["sub_items"]) == 4)

    def test_algebra_complex_and_launcher_integration(self):
        self.assertEqual(self.me.eval_math_str("expand (x+1)^4"), "x^4 + 4*x^3 + 6*x^2 + 4*x + 1")
        self.assertEqual(self.me.eval_math_str("solve x^2 - 5x + 6 = 0"), "x = 3, 2")
        self.assertEqual(self.me.eval_math_str("x^2 - 5x + 6 = 0"), "x = 3, 2")
        self.assertEqual(self.me.eval_math_str("e^(i*pi) + 1"), "0")

        res = self.launcher.query_search("all", "what is integral of x^2")
        self.assertIsNotNone(res["hero"])
        self.assertEqual(res["hero"]["title"], "x^3/3 + C")
        self.assertEqual(res["hero"]["badge"], "Integral")

        batch = self.launcher.query_search(
            "all",
            "what is integral of x^2, find derivative of sin(x^2)*e^x, = det([[1,2],[3,4]]), calc eigenvalues([[4,1],[2,3]])",
        )
        self.assertIsNotNone(batch["hero"])
        self.assertEqual(batch["hero"]["badge"], "Batch (4)")
        self.assertIn("x^3/3 + C", batch["hero"]["title"])
        self.assertIn("-2", batch["hero"]["title"])
        self.assertEqual(self.launcher.query_search("all", "calc = det([[1,2],[3,4]])")["hero"]["title"], "-2")
        self.assertEqual(self.launcher.query_search("all", "integral of x^2 =")["hero"]["title"], "x^3/3 + C")


if __name__ == "__main__":
    unittest.main(verbosity=2)
