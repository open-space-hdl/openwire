# ---------------------------------------------------------------------------------------------------
# Copyright (c) 2026 by Julian Schneider
# Authors: Julian Schneider
# ---------------------------------------------------------------------------------------------------
"""Runs the testbenches of owr_front_end_versal in the AMD Vivado simulator (xsim) with the unisim models.

Usage: python tools/run_xsim.py [testbench ...]

Compiles Open Logic into the library olo, the OpenWire core, the adapter and the selected testbenches into the
library openwire (in vivado_out/xsim), elaborates each testbench with the unisim library and runs it. A testbench
passes when its log contains "Simulation done: 0 failures" and no line with "FAIL" or an error. The Vivado
installation is taken from VIVADO_PATH (default D:/AMD/2025.2/Vivado).
"""

import os
import re
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "vivado_out" / "xsim"
VIVADO = Path(os.environ.get("VIVADO_PATH", "D:/AMD/2025.2/Vivado"))
MODULE = ROOT / "hdl" / "owr_front_end_versal"
TESTBENCHES = ("owr_front_end_versal_tb", "owr_front_end_versal_core_tb")
OLO_AREAS = ("base", "axi", "intf", "ft")


def tool(name):
    exe = VIVADO / "bin" / (name + (".bat" if os.name == "nt" else ""))
    if not exe.exists():
        raise SystemExit(f"{exe} not found (set VIVADO_PATH)")
    return str(exe)


def run(cmd, log):
    with open(OUT / log, "w", encoding="utf-8") as f:
        result = subprocess.run(cmd, cwd=OUT, stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL)
    if result.returncode != 0:
        text = (OUT / log).read_text(encoding="utf-8", errors="replace").splitlines()
        print("\n".join(text[-30:]), flush=True)
        raise SystemExit(f"{Path(cmd[0]).name} failed, see {OUT / log}")


def olo_files():
    files = []
    for line in (ROOT / "open-logic" / "compile_order.txt").read_text().splitlines():
        rel = line.strip()
        if rel and rel.split("/")[1] in OLO_AREAS:
            files.append(str(ROOT / "open-logic" / rel))
    return files


def openwire_files(benches):
    files = [str(ROOT / line.strip()) for line in (ROOT / "compile_order.txt").read_text().splitlines()
             if line.strip()]
    files += sorted(str(f) for f in (MODULE / "src").glob("*.vhd"))
    files += [str(MODULE / "tb" / f"{tb}.vhd") for tb in benches]
    return files


def simulate(tb):
    opts = ["--relax", "-L", "openwire", "-L", "olo", "-L", "unisim", "--snapshot", tb, f"openwire.{tb}"]
    (OUT / f"elaborate_{tb}.opt").write_text(" ".join(opts) + "\n", encoding="utf-8")
    run([tool("xelab"), "-f", f"elaborate_{tb}.opt"], f"elaborate_{tb}.log")
    start = time.time()
    subprocess.run([tool("xsim"), tb, "-R", "-log", f"simulate_{tb}.log"], cwd=OUT, stdout=subprocess.DEVNULL,
                   stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL)
    log = (OUT / f"simulate_{tb}.log").read_text(encoding="utf-8", errors="replace")
    for line in log.splitlines():
        if re.search(r"Note:|Warning:|Error:|Failure:|FAIL|Simulation done", line):
            print("  " + line.strip(), flush=True)
    failed = re.search(r"FAIL|Error:|Failure:|FATAL", log) is not None or "Simulation done: 0 failures" not in log
    print(f"{'fail' if failed else 'pass'} {tb} ({time.time() - start:.0f} s)", flush=True)
    return not failed


def main():
    benches = [a for a in sys.argv[1:] if not a.startswith("-")] or list(TESTBENCHES)
    for tb in benches:
        if tb not in TESTBENCHES:
            raise SystemExit(f"unknown testbench {tb}")
    OUT.mkdir(parents=True, exist_ok=True)
    run([tool("xvhdl"), "--2008", "--relax", "-work", "olo"] + olo_files(), "compile_olo.log")
    run([tool("xvhdl"), "--2008", "--relax", "-work", "openwire"] + openwire_files(benches), "compile_openwire.log")
    results = [simulate(tb) for tb in benches]
    print(f"{sum(results)} of {len(results)} passed", flush=True)
    sys.exit(0 if all(results) else 1)


if __name__ == "__main__":
    main()
