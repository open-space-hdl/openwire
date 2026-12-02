# ---------------------------------------------------------------------------------------------------
# Copyright (c) 2026 by Julian Schneider
# Authors: Julian Schneider
# ---------------------------------------------------------------------------------------------------
"""Out-of-context synthesis and implementation of owr_core with AMD Vivado for resources and timing.

Usage: python tools/synth_vivado.py [--part PART] [--link-mhz F] [--vivado PATH] [--versal]
Writes vivado_out/synth.tcl, runs Vivado in batch mode and leaves the utilization and timing reports in
vivado_out/. LinkClk, UserClk and MgmtClk are independent clocks; the data and strobe inputs are asynchronous.
With --versal the top is owr_front_end_versal_top (owr_core on the Versal front-end adapter, LinkClk 125 MHz by
default) in a full implementation with LVDS15 on the data and strobe pins, which Vivado places. With --rtl only the
RTL elaboration runs (synth_design -rtl), which needs no synthesis licence.
"""

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "vivado_out"
OLO_AREAS = ("base", "axi", "intf", "ft")


def sources(versal=False):
    olo = []
    for line in (ROOT / "open-logic" / "compile_order.txt").read_text().splitlines():
        rel = line.strip()
        if rel and rel.split("/")[1] in OLO_AREAS:
            olo.append(ROOT / "open-logic" / rel)
    owr = [ROOT / line.strip() for line in (ROOT / "compile_order.txt").read_text().splitlines() if line.strip()]
    if versal:
        module = ROOT / "hdl" / "owr_front_end_versal"
        owr += sorted((module / "src").glob("*.vhd")) + sorted((module / "synth").glob("*.vhd"))
    return olo, owr


def tcl(part, link_mhz, versal=False, rtl=False):
    olo, owr = sources(versal)
    link_ns = 1000.0 / link_mhz
    lines = [f"read_vhdl -vhdl2008 -library olo {{{f.as_posix()}}}" for f in olo]
    lines += [f"read_vhdl -vhdl2008 -library openwire {{{f.as_posix()}}}" for f in owr]
    if rtl:
        top = "owr_front_end_versal_top" if versal else "owr_core"
        return "\n".join(lines + [f"synth_design -rtl -top {top} -part {part}", "exit"]) + "\n"
    if versal:
        lines += [f"synth_design -top owr_front_end_versal_top -part {part}"]
    else:
        lines += [f"synth_design -top owr_core -part {part} -mode out_of_context "
                  f"-generic LinkClkFreq_g={link_mhz * 1e6:.1f}"]
    lines += [
        f"create_clock -name LinkClk -period {link_ns:.3f} [get_ports LinkClk]",
        "create_clock -name UserClk -period 10.000 [get_ports UserClk]",
        "create_clock -name MgmtClk -period 10.000 [get_ports MgmtClk]",
    ]
    # Clock crossings: delay constraint with the period of the faster clock for each pair (Open Logic clock crossing
    # principles); asynchronous clock groups would override the constraints of the Open Logic crossings
    periods = {"LinkClk": link_ns, "UserClk": 10.0, "MgmtClk": 10.0}
    for src, src_ns in periods.items():
        for dst, dst_ns in periods.items():
            if src != dst:
                lines.append(f"set_max_delay -datapath_only -from [get_clocks {src}] -to [get_clocks {dst}] "
                             f"{min(src_ns, dst_ns):.3f}")
    if versal:
        lines += ["set_property IOSTANDARD LVDS15 [get_ports {Spw_DOutP Spw_DOutN Spw_SOutP Spw_SOutN Spw_DInP "
                  "Spw_DInN Spw_SInP Spw_SInN}]"]
    lines += [
        "set_false_path -from [get_ports {Spw_DIn* Spw_SIn* Rst}]",
        f"report_utilization -file {(OUT / 'utilization_synth.txt').as_posix()}",
        "opt_design",
        "place_design",
        "route_design",
        f"report_utilization -file {(OUT / 'utilization.txt').as_posix()}",
        f"report_utilization -hierarchical -hierarchical_depth 2 -file {(OUT / 'utilization_hier.txt').as_posix()}",
        f"report_timing_summary -file {(OUT / 'timing.txt').as_posix()}",
        "exit",
    ]
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--part", default="xcvc1902-vsva2197-2MP-e-S")
    parser.add_argument("--link-mhz", type=float, default=None)
    parser.add_argument("--versal", action="store_true", help="owr_core on the Versal front-end adapter")
    parser.add_argument("--rtl", action="store_true", help="RTL elaboration only (no synthesis licence needed)")
    parser.add_argument("--vivado", default=shutil.which("vivado") or r"D:\AMD\2025.2\Vivado\bin\vivado.bat")
    args = parser.parse_args()
    OUT.mkdir(exist_ok=True)
    script = OUT / "synth.tcl"
    link_mhz = args.link_mhz or (125.0 if args.versal else 200.0)
    script.write_text(tcl(args.part, link_mhz, args.versal, args.rtl), encoding="utf-8")
    cmd = [args.vivado, "-mode", "batch", "-nojournal", "-log", str(OUT / "vivado.log"), "-source", str(script)]
    res = subprocess.run(cmd, cwd=OUT, stdin=subprocess.DEVNULL, env=os.environ)
    sys.exit(res.returncode)


if __name__ == "__main__":
    main()
