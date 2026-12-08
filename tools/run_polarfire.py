# ---------------------------------------------------------------------------------------------------
# Copyright (c) 2026 by Julian Schneider
# Authors: Julian Schneider
# ---------------------------------------------------------------------------------------------------
"""Runs the testbenches of owr_front_end_polarfire in QuestaSim with the PolarFire simulation library.

Generates the IOD components with Libero SoC (hdl/owr_front_end_polarfire/tcl/owr_iod.tcl) into
vunit_out_polarfire/libero when the script is newer than the generated files, then compiles Open Logic, UVVM, the
OpenWire core, the shared verification components, the adapter and the generated Verilog files and runs the tests
with VUnit. Arguments are passed to VUnit; without a test pattern the tests of the adapter run.

Usage: python tools/run_polarfire.py [VUnit arguments]
Environment: LIBERO_PATH (Libero SoC installation, the directory that holds Designer and QuestaSim_Pro),
VUNIT_MODELSIM_PATH (QuestaSim, default the QuestaSim of Libero SoC). The QuestaSim licence of Libero SoC allows one
simulation at a time, so the tests run with -p 1.
"""

import importlib.util
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MODULE = ROOT / "hdl" / "owr_front_end_polarfire"
OUT = ROOT / "vunit_out_polarfire"
LIBERO_DIR = OUT / "libero"
COMPONENTS = ("OWR_PF_TX_CCC", "OWR_PF_TX", "OWR_PF_RX")

LIBERO_PATH = Path(os.environ.get("LIBERO_PATH", r"D:\Microchip\Libero_SoC_2025.2\Libero_SoC"))
PF_LIBRARY = LIBERO_PATH / "Designer" / "lib" / "questasim" / "precompiled" / "vlog" / "polarfire"

os.environ["VUNIT_SIMULATOR"] = "modelsim"
os.environ.setdefault("VUNIT_MODELSIM_PATH", str(LIBERO_PATH / "QuestaSim_Pro" / "win64"))


def load_run():
    """The library functions of run.py (Open Logic, UVVM, the module list)."""
    spec = importlib.util.spec_from_file_location("owr_run", ROOT / "run.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def manifest_files(component):
    """HDL files of a generated component, in the order of its manifest."""
    manifest = LIBERO_DIR / "owr_pf" / "component" / "work" / component / f"{component}_manifest.txt"
    files = []
    section = False
    for line in manifest.read_text(encoding="utf-8", errors="replace").splitlines():
        if line.startswith("HDL source files"):
            section = True
        elif section and line.strip():
            files.append(Path(line.strip()))
        elif section:
            break
    return files


def generate_components():
    """Generates the IOD components with Libero SoC when the Tcl script is newer than the generated files."""
    tcl = MODULE / "tcl" / "owr_iod.tcl"
    stamp = LIBERO_DIR / "generated.stamp"
    if stamp.exists() and stamp.stat().st_mtime > tcl.stat().st_mtime:
        return
    LIBERO_DIR.mkdir(parents=True, exist_ok=True)
    project = LIBERO_DIR / "owr_pf"
    if project.exists():
        import shutil
        shutil.rmtree(project)
    script = LIBERO_DIR / "generate.tcl"
    script.write_text(
        f"new_project -location {{{project.as_posix()}}} -name {{owr_pf}} -hdl {{VHDL}} -family {{PolarFire}} "
        "-die {MPF300TS} -package {FCG1152} -speed {-1} -die_voltage {1.0} -part_range {IND}\n"
        f"source {{{tcl.as_posix()}}}\n"
        "close_project -save 1\n", encoding="utf-8")
    libero = LIBERO_PATH / "Designer" / "bin" / "libero.exe"
    log = LIBERO_DIR / "generate.log"
    subprocess.run([str(libero), f"SCRIPT:{script.as_posix()}", f"LOGFILE:{log.as_posix()}"], cwd=LIBERO_DIR,
                   check=True)
    for component in COMPONENTS:
        if not manifest_files(component):
            sys.exit(f"run_polarfire.py: component {component} not generated, see {log}")
    stamp.write_text("generated\n", encoding="utf-8")


def main():
    generate_components()
    if not any(not arg.startswith("-") for arg in sys.argv[1:]):
        sys.argv.append("*polarfire*")
    if "--output-path" not in sys.argv and "-o" not in sys.argv:
        sys.argv += ["--output-path", str(OUT / "vunit")]
    run = load_run()
    from vunit import VUnit

    vu = VUnit.from_argv()
    vu.add_vhdl_builtins()
    run.add_open_logic(vu)
    run.add_uvvm(vu)
    vu.add_external_library("polarfire", PF_LIBRARY)

    lib = vu.add_library("openwire")
    lib.add_source_files(sorted((ROOT / "tb").glob("*.vhd")))
    for module in run.read_component_list():
        lib.add_source_files(sorted((ROOT / module / "src").glob("*.vhd")))
    # The far end of the core test is a node of the core testbench
    for name in ("owr_core_tb_pkg.vhd", "owr_core_tb_node.vhd"):
        lib.add_source_file(ROOT / "hdl" / "owr_core" / "tb" / name)
    # Every generated component, also the sub-components (clock training of the transmit clock conditioning circuit)
    for manifest in sorted((LIBERO_DIR / "owr_pf" / "component" / "work").glob("*/*_manifest.txt")):
        for path in manifest_files(manifest.parent.name):
            lib.add_source_file(path)
    lib.add_source_files(sorted((MODULE / "src").glob("*.vhd")))
    lib.add_source_files(sorted((MODULE / "tb").glob("*.vhd")))

    vu.add_compile_option("modelsim.vcom_flags", ["-suppress", "1346,1236,1090"])
    # The PolarFire models have a time precision of 1 fs; the flag after the -t ps of VUnit takes effect
    vu.set_sim_option("modelsim.vsim_flags", ["-t", "fs", "-L", "polarfire", "-suppress", "3009,3473,8684,8683"])
    cfg = MODULE / "tb" / "vunit_config.py"
    if cfg.exists():
        spec = importlib.util.spec_from_file_location("vunit_config_polarfire", cfg)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        mod.configure(lib)
    vu.main()


if __name__ == "__main__":
    main()
