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


class TestHardenedLockscreen(unittest.TestCase):
    def test_no_ipc_unlock_and_no_plaintext_password_check(self):
        lock_dir = REPO_DIR / "lock"
        for qml in lock_dir.rglob("*.qml"):
            txt = qml.read_text(encoding="utf-8")
            self.assertNotIn("IpcHandler", txt, f"IPC handler forbidden in {qml}")
            if qml.name == "shell.qml":
                # Production PAM must never compare password literals (only LOCK_PREVIEW test mode allows 'test')
                self.assertIn("root.previewMode", txt)

    def test_nonce_commit_intrusion_audit_and_permissions(self):
        with tempfile.TemporaryDirectory() as td:
            td_p = pathlib.Path(td)
            cfg_h = td_p / "cfg"
            st_h = td_p / "state"
            rt_h = td_p / "rt"
            (cfg_h / "lock" / "scripts").mkdir(parents=True)
            (cfg_h / "lock" / "config").write_text("strict_privacy = false\npost_unlock_summary = false\n", encoding="utf-8")
            shutil_src = REPO_DIR / "lock" / "scripts" / "sec-audit.py"
            (cfg_h / "lock" / "scripts" / "sec-audit.py").write_text(shutil_src.read_text(encoding="utf-8"), encoding="utf-8")
            shutil_caps = REPO_DIR / "lock" / "scripts" / "auth-caps"
            (cfg_h / "lock" / "scripts" / "auth-caps").write_text(shutil_caps.read_text(encoding="utf-8"), encoding="utf-8")

            env = os.environ.copy()
            env["XDG_CONFIG_HOME"] = str(cfg_h)
            env["XDG_STATE_HOME"] = str(st_h)
            env["XDG_RUNTIME_DIR"] = str(rt_h)

            audit_py = str(cfg_h / "lock" / "scripts" / "sec-audit.py")
            # Record failed attempts with synthetic method/reason (never passwords)
            subprocess.check_call([sys.executable, audit_py, "--record-fail", "password", "bad_credentials"], env=env, stdout=subprocess.DEVNULL)
            subprocess.check_call([sys.executable, audit_py, "--record-fail", "fingerprint", "fprint_mismatch"], env=env, stdout=subprocess.DEVNULL)

            summary = json.loads(subprocess.check_output([sys.executable, audit_py, "--lockscreen-summary"], env=env, text=True))
            self.assertEqual(summary["failsSinceUnlock"], 2)
            self.assertEqual(summary["warningText"], "2 unsuccessful unlock attempts")

            # Check restrictive permissions: 0700 state dir, 0600 audit & state files
            sdir = st_h / "milkyway-lock"
            self.assertEqual(sdir.stat().st_mode & 0o777, 0o700)
            self.assertEqual((sdir / "auth-audit.jsonl").stat().st_mode & 0o777, 0o600)
            self.assertEqual((sdir / "auth-state.json").stat().st_mode & 0o777, 0o600)

            # Reject forged nonce
            real_nonce = subprocess.check_output([sys.executable, audit_py, "--init-nonce"], env=env, text=True).strip()
            forged = subprocess.run([sys.executable, audit_py, "--commit-unlock", "password", "forged000"], env=env, capture_output=True, text=True)
            self.assertNotEqual(forged.returncode, 0)

            # Accept genuine nonce from PAM success & reset failsSinceUnlock -> 0
            ok = subprocess.run([sys.executable, audit_py, "--commit-unlock", "password", real_nonce], env=env, capture_output=True, text=True)
            self.assertEqual(ok.returncode, 0)
            after = json.loads(subprocess.check_output([sys.executable, audit_py, "--lockscreen-summary"], env=env, text=True))
            self.assertEqual(after["failsSinceUnlock"], 0)
            self.assertEqual(after["warningText"], "")

    def test_strict_privacy_data_provider_boundary(self):
        with tempfile.TemporaryDirectory() as td:
            td_p = pathlib.Path(td)
            cfg_h = td_p / "cfg"
            cac_h = td_p / "cache"
            st_h = td_p / "state"
            rt_h = td_p / "rt"
            import shutil
            shutil.copytree(REPO_DIR / "lock", cfg_h / "lock")
            (cac_h / "waybar-shell").mkdir(parents=True)
            (cac_h / "waybar-shell" / "weather.json").write_text(json.dumps({"temp": "27°C", "city": "SecretCity", "desc": "Clear"}), encoding="utf-8")
            (cac_h / "waybar-shell" / "cal-events-cache.json").write_text(json.dumps({"next_ts": 9999999999}), encoding="utf-8")

            env = os.environ.copy()
            env["XDG_CONFIG_HOME"] = str(cfg_h)
            env["XDG_CACHE_HOME"] = str(cac_h)
            env["XDG_STATE_HOME"] = str(st_h)
            env["XDG_RUNTIME_DIR"] = str(rt_h)

            subprocess.check_call([str(cfg_h / "lock" / "scripts" / "privacy-ctl"), "--enable"], env=env, stdout=subprocess.DEVNULL)

            sys_j = json.loads(subprocess.check_output([str(cfg_h / "lock" / "scripts" / "sys-status")], env=env, text=True))
            self.assertTrue(sys_j["strictPrivacy"])
            self.assertEqual(sys_j["displayName"], "Locked Session")

            notifs_j = json.loads(subprocess.check_output([str(cfg_h / "lock" / "scripts" / "notifs-ctl"), "--list"], env=env, text=True))
            self.assertTrue(notifs_j["strict"])
            self.assertEqual(notifs_j["items"], [])

            w_j = json.loads(subprocess.check_output([str(cfg_h / "lock" / "scripts" / "weather")], env=env, text=True))
            self.assertEqual(w_j["city"], "")
            self.assertTrue(w_j["strict"])

            wc_j = json.loads(subprocess.check_output([str(cfg_h / "lock" / "scripts" / "wifi-ctl"), "--list"], env=env, text=True))
            self.assertEqual(wc_j["networks"], [])
            self.assertEqual(wc_j["activeSsid"], "")
            self.assertTrue(wc_j["restricted"])

            ev_j = json.loads(subprocess.check_output([str(cfg_h / "lock" / "scripts" / "next-event")], env=env, text=True))
            self.assertFalse(ev_j["active"])

    def test_crash_recovery_falls_back_to_hyprlock_and_blocks_duplicates(self):
        with tempfile.TemporaryDirectory() as td:
            td_p = pathlib.Path(td)
            cfg_h = td_p / "cfg"
            cac_h = td_p / "cache"
            st_h = td_p / "state"
            rt_h = td_p / "rt"
            bin_d = td_p / "bin"
            import shutil, signal, time
            shutil.copytree(REPO_DIR / "lock", cfg_h / "lock")
            (cfg_h / "lock" / "config").write_text("backend = quickshell\ntheme = waybar\nstrict_privacy = false\n", encoding="utf-8")
            (cac_h / "lock").mkdir(parents=True)
            (cac_h / "lock" / "bg-waybar.png").write_bytes(b"png")
            bin_d.mkdir()
            (bin_d / "qs_started").unlink(missing_ok=True)

            # Fake quickshell waits until killed (SIGKILL); fake hyprlock records invocation & exits 0
            qs_fake = bin_d / "quickshell"
            qs_fake.write_text(f"#!/usr/bin/env bash\ntouch '{bin_d}/qs_started'\nsleep 30\n", encoding="utf-8")
            qs_fake.chmod(0o755)
            hl_fake = bin_d / "hyprlock"
            hl_fake.write_text(f"#!/usr/bin/env bash\necho \"hyprlock $@\" >> '{bin_d}/hl_called'\nexit 0\n", encoding="utf-8")
            hl_fake.chmod(0o755)

            env = os.environ.copy()
            env["HOME"] = str(td_p)
            env["XDG_CONFIG_HOME"] = str(cfg_h)
            env["XDG_CACHE_HOME"] = str(cac_h)
            env["XDG_STATE_HOME"] = str(st_h)
            env["XDG_RUNTIME_DIR"] = str(rt_h)
            env["PATH"] = f"{bin_d}:{env.get('PATH', '')}"

            proc = subprocess.Popen(
                ["bash", str(cfg_h / "lock" / "lock.sh")],
                env=env,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            try:
                for _ in range(120):
                    if (bin_d / "qs_started").exists():
                        break
                    time.sleep(0.05)
                self.assertTrue((bin_d / "qs_started").exists(), "Mock quickshell should launch")

                # Duplicate launch must exit immediately via flock without creating a 2nd session
                dup = subprocess.run(["bash", str(cfg_h / "lock" / "lock.sh")], env=env, timeout=2)
                self.assertEqual(dup.returncode, 0)

                # Kill ONLY the child quickshell process cleanly via PID lookup
                qs_pids = subprocess.check_output(["pgrep", "-f", f"quickshell -p {cfg_h}/lock/shell.qml"], text=True).split()
                for pid_s in qs_pids:
                    os.kill(int(pid_s), signal.SIGKILL)

                rc = proc.wait(timeout=5)
                self.assertEqual(rc, 0)
                self.assertTrue((bin_d / "hl_called").exists(), "Crash recovery must launch hyprlock fallback!")
                audit_txt = (st_h / "milkyway-lock" / "auth-audit.jsonl").read_text(encoding="utf-8")
                self.assertIn("crash_recovery", audit_txt)
            finally:
                if proc.poll() is None:
                    proc.kill()
                    proc.wait(timeout=2)

    def test_hypridle_prelock_grace_and_confirm_before_sleep(self):
        with tempfile.TemporaryDirectory() as td:
            td_p = pathlib.Path(td)
            cfg_h = td_p / "cfg"
            cac_h = td_p / "cache"
            import shutil
            shutil.copytree(REPO_DIR / "lock", cfg_h / "lock")
            (cfg_h / "lock" / "config").write_text("dim_timeout = 150\nlock_timeout = 300\ndpms_timeout = 330\nsuspend_timeout = 900\ngrace_warning_seconds = 12\n", encoding="utf-8")
            (cac_h / "lock").mkdir(parents=True)
            (cac_h / "lock" / "bg-waybar.png").write_bytes(b"png")

            env = os.environ.copy()
            env["HOME"] = str(td_p)
            env["XDG_CONFIG_HOME"] = str(cfg_h)
            env["XDG_CACHE_HOME"] = str(cac_h)
            subprocess.check_call(["bash", str(cfg_h / "lock" / "scripts" / "apply-config.sh")], env=env)
            conf = (cfg_h / "hypr" / "hypridle.conf").read_text(encoding="utf-8")
            self.assertIn("timeout = 288", conf)
            self.assertIn("prelock-warn.sh --warn 12", conf)
            self.assertIn("before_sleep_cmd =", conf)
            self.assertIn("--confirm-locked", conf)


if __name__ == "__main__":
    unittest.main(verbosity=2)
