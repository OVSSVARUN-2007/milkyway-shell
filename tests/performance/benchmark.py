#!/usr/bin/env python3
"""Performance & memory benchmark harness for Milkyway Shell v8.0.0."""

from __future__ import annotations

import json
import os
import pathlib
import subprocess
import sys
import tempfile
import time

REPO_DIR = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_DIR / "scripts"))


def main() -> None:
    import bus_client
    import code_engine
    import math_engine

    t0 = time.perf_counter()
    res_code = code_engine.lookup_code("what is the code for dutch national flag in java")
    code_ms = (time.perf_counter() - t0) * 1000.0

    t1 = time.perf_counter()
    res_math = math_engine.evaluate_math_query("det([[4,1],[2,3]])")
    math_ms = (time.perf_counter() - t1) * 1000.0

    rust_bin = REPO_DIR / "core" / "target" / "release" / "milkywayd"
    ipc_ms = None
    daemon_rss_kb = None
    if rust_bin.is_file():
        with tempfile.TemporaryDirectory() as td:
            sock = pathlib.Path(td) / "bench.sock"
            env = os.environ.copy()
            env["HOME"] = td
            env["XDG_CONFIG_HOME"] = f"{td}/cfg"
            env["XDG_CACHE_HOME"] = f"{td}/cache"
            env["MILKYWAY_BUS_SOCK"] = str(sock)
            proc = subprocess.Popen([str(rust_bin), "--serve"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            try:
                for _ in range(50):
                    if sock.exists():
                        break
                    time.sleep(0.02)
                # Warm ping
                bus_client.ping(sock_path=sock)
                start = time.perf_counter()
                for _ in range(50):
                    bus_client.ping(sock_path=sock)
                ipc_ms = ((time.perf_counter() - start) / 50.0) * 1000.0
                statm = pathlib.Path(f"/proc/{proc.pid}/status").read_text(encoding="utf-8", errors="ignore")
                for ln in statm.splitlines():
                    if ln.startswith("VmRSS:"):
                        daemon_rss_kb = int(ln.split()[1])
                        break
            finally:
                proc.terminate()
                proc.wait(timeout=2)

    report = {
        "code_engine_lookup_ms": round(code_ms, 2),
        "code_matched": res_code["matches"][0]["id"] if res_code else None,
        "math_eval_ms": round(math_ms, 2),
        "math_answer": res_math["answer"] if res_math else None,
        "rust_milkywayd_ipc_avg_ms": round(ipc_ms, 3) if ipc_ms is not None else None,
        "rust_milkywayd_rss_kb": daemon_rss_kb,
    }
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
