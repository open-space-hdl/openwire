# ---------------------------------------------------------------------------------------------------
# Copyright (c) 2026 by Julian Schneider
# Authors: Julian Schneider
# ---------------------------------------------------------------------------------------------------
"""Synthesis, place and route and timing analysis of owr_core on owr_front_end_polarfire with Libero SoC.

Usage: python tools/synth_polarfire.py [--die DIE] [--package PKG] [--speed SPEED]
Creates a Libero SoC project in libero_out/, generates the IOD components (tcl/owr_iod.tcl), adds Open Logic and
the OpenWire sources with the top owr_front_end_polarfire_top, the clock constraints and the I/O standards and pins (LVDS25 in
GPIO bank 4 of MPF100T-FCG484), and runs synthesis, place and route and the timing verification.
The reports stay in libero_out/. Environment: LIBERO_PATH (default the Libero SoC 2025.2 installation).
"""

import argparse
import os
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "libero_out"
MODULE = ROOT / "hdl" / "owr_front_end_polarfire"
OLO_AREAS = ("base", "axi", "intf", "ft")
LIBERO_PATH = Path(os.environ.get("LIBERO_PATH", r"D:\Microchip\Libero_SoC_2025.2\Libero_SoC"))
TOP = "owr_front_end_polarfire_top"

# RefClk (20 ns) and the clocks of the PLL come from the derived constraints of the components
SDC = """\
create_clock -name {UserClk} -period 10 [get_ports {UserClk}]
create_clock -name {MgmtClk} -period 10 [get_ports {MgmtClk}]
"""

# RefClk is independent of the other clocks: its only path is the reset of the PLL and of its clock training,
# released before the PLL runs. LinkClk (output 1 of the PLL), UserClk and MgmtClk are independent clocks whose
# crossings are Open Logic entities: each pair gets the delay constraint of the Open Logic clock crossing principles,
# the period of the faster clock without the clock skew (-ignore_clock_latency, the SmartTime form of
# -datapath_only), and no hold requirement. Asynchronous clock groups would leave these crossings unconstrained.
LINK_CLK = "i_front_end/i_ccc/PF_CCC_0/pll_inst_0/OUT1"
CROSSING_CLOCKS = {LINK_CLK: 10.0, "UserClk": 10.0, "MgmtClk": 10.0}
GROUPS = "set_clock_groups -asynchronous -group [get_clocks {RefClk}] " \
         "-group [get_clocks {i_front_end/* UserClk MgmtClk}]\n" + "".join(
             f"set_max_delay -ignore_clock_latency {min(CROSSING_CLOCKS[a], CROSSING_CLOCKS[b]):.3f} "
             f"-from [get_clocks {{{a}}}] -to [get_clocks {{{b}}}]\n"
             f"set_min_delay -ignore_clock_latency 0.000 -from [get_clocks {{{a}}}] -to [get_clocks {{{b}}}]\n"
             for a in CROSSING_CLOCKS for b in CROSSING_CLOCKS if a != b)

# Pins of MPF100T-FCG484, GPIO bank 4 at 2.5 V: the transmit pairs in the lane of GPIO108 to GPIO113 (the transmit
# interface with its lane controller), the receive pairs and the reference clock (CCC_NW_CLKIN_W_6) in the next lane
PDC = """\
set_io -port_name {Spw_DOutP} -pin_name N2 -fixed true -io_std LVDS25 -DIRECTION OUTPUT
set_io -port_name {Spw_SOutP} -pin_name T5 -fixed true -io_std LVDS25 -DIRECTION OUTPUT
set_io -port_name {Spw_DInP} -pin_name N4 -fixed true -io_std LVDS25 -DIRECTION INPUT
set_io -port_name {Spw_SInP} -pin_name R5 -fixed true -io_std LVDS25 -DIRECTION INPUT
set_io -port_name {RefClk} -pin_name P4 -fixed true -io_std LVCMOS25 -DIRECTION INPUT
"""


def sources():
    olo = []
    for line in (ROOT / "open-logic" / "compile_order.txt").read_text().splitlines():
        rel = line.strip()
        if rel and rel.split("/")[1] in OLO_AREAS:
            olo.append(ROOT / "open-logic" / rel)
    owr = [ROOT / line.strip() for line in (ROOT / "compile_order.txt").read_text().splitlines() if line.strip()]
    owr += sorted((MODULE / "src").glob("*.vhd")) + sorted((MODULE / "synth").glob("*.vhd"))
    return olo, owr


def script(die, package, speed):
    olo, owr = sources()
    proj = OUT / "proj"
    sdc = OUT / "owr_pf.sdc"
    pdc = OUT / "owr_pf_io.pdc"
    groups = OUT / "owr_pf_groups.sdc"
    sdc.write_text(SDC, encoding="utf-8")
    groups.write_text(GROUPS, encoding="utf-8")
    pdc.write_text(PDC, encoding="utf-8")
    lines = [
        f"new_project -location {{{proj.as_posix()}}} -name {{owr_pf_synth}} -hdl {{VHDL}} -family {{PolarFire}} "
        f"-die {{{die}}} -package {{{package}}} -speed {{{speed}}} -die_voltage {{1.0}} -part_range {{IND}} "
        "-adv_options {IO_DEFT_STD:LVCMOS 1.8V}",
        f"source {{{(MODULE / 'tcl' / 'owr_iod.tcl').as_posix()}}}",
        "create_links -convert_EDN_to_HDL 0 -library {olo} " + " ".join(f"-hdl_source {{{f.as_posix()}}}" for f in olo),
        "create_links -convert_EDN_to_HDL 0 " + " ".join(f"-hdl_source {{{f.as_posix()}}}" for f in owr),
        "build_design_hierarchy",
        f"set_root -module {{{TOP}::work}}",
        f"create_links -convert_EDN_to_HDL 0 -sdc {{{sdc.as_posix()}}} -io_pdc {{{pdc.as_posix()}}}",
        "derive_constraints_sdc",
        f"create_links -convert_EDN_to_HDL 0 -sdc {{{groups.as_posix()}}}",
        f"set derived [lindex [glob {{{proj.as_posix()}/constraint/*derived_constraints.sdc}}] 0]",
        f"organize_tool_files -tool {{SYNTHESIZE}} -file $derived -file {{{sdc.as_posix()}}} "
        f"-file {{{groups.as_posix()}}} "
        f"-module {{{TOP}::work}} -input_type {{constraint}}",
        f"organize_tool_files -tool {{PLACEROUTE}} -file {{{pdc.as_posix()}}} -file $derived "
        f"-file {{{sdc.as_posix()}}} -file {{{groups.as_posix()}}} -module {{{TOP}::work}} "
        "-input_type {constraint}",
        f"organize_tool_files -tool {{VERIFYTIMING}} -file $derived -file {{{sdc.as_posix()}}} "
        f"-file {{{groups.as_posix()}}} "
        f"-module {{{TOP}::work}} -input_type {{constraint}}",
        "save_project",
        "run_tool -name {SYNTHESIZE}",
        "run_tool -name {PLACEROUTE}",
        "run_tool -name {VERIFYTIMING}",
        "save_project",
        "close_project",
    ]
    path = OUT / "synth.tcl"
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return path


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--die", default="MPF100T")
    parser.add_argument("--package", default="FCG484")
    parser.add_argument("--speed", default="STD")
    args = parser.parse_args()
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir()
    tcl = script(args.die, args.package, args.speed)
    libero = LIBERO_PATH / "Designer" / "bin" / "libero.exe"
    log = OUT / "libero.log"
    rc = subprocess.run([str(libero), f"SCRIPT:{tcl.as_posix()}", f"LOGFILE:{log.as_posix()}"], cwd=OUT).returncode
    print(f"Libero SoC finished with {rc}, log {log}")


if __name__ == "__main__":
    main()
