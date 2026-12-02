# OpenWire Roadmap

The development follows the plan of the [architecture](architecture.md) (section 11). This page tracks the state of
every module; a module is done when its verification report is written and its regression is green.

## Technology readiness

The core is at **TRL 3**: fully verified by simulation, not yet tested on hardware, no flight heritage. The
[TRL page](https://openspacehdl.org/trl/) explains what the levels mean for an IP core.

| Next level | What is needed | State |
| --- | --- | --- |
| TRL 4 | Synthesis and timing closure on a target FPGA; hardware test in the laboratory as part of a reference system of the family, two ports in loopback and against independent SpaceWire equipment at all data signalling rates, with one sample per cycle and on the PolarFire and Versal front-end adapters; hardware test plan and test report | Open: timing closure of `owr_core` on the PolarFire adapter done (Libero SoC, MPF100T STD, `LinkClk` 100 MHz); the hardware tests with a PolarFire board and a Versal board are next (see the open items) |
| TRL 5 | Single-event effects test (beam test) on a radiation-tolerant FPGA with the core in operation that confirms the single-event mitigation and quantifies the error rates; operation over the temperature range | Open |

## Modules

| Module | Blocks (architecture section 7) | Status |
| --- | --- | --- |
| `owr_pkg` | Common constants and types, register package, `owr_cc_pulse` | Done |
| `tb` (shared) | Verification helpers, Data-Strobe far-end model, AXI4-Stream and AXI4-Lite VVC wrappers | Done |
| `owr_encoding` | EN-1 transmitter, EN-2 receiver, EN-3 port loopback | Done |
| `owr_data_link` | DL-1 to DL-7 (Data Link layer) | Done |
| `owr_network` | NI-2 to NI-4 (Network layer of a node; NI-1 in `owr_core`) | Done |
| `owr_mib` | MG-1 to MG-3 (register file, register bridge, EDAC monitor) | Done |
| `owr_core` | Core top level, NI-1, MG-4 | Done |
| `owr_front_end` | FE-1: generic front end in fabric flip-flops (sample groups of 2 to 10 samples) | Done |
| `owr_front_end_versal` | FE-2: AMD Versal front-end adapter, ODDRE1 and IDDRE1, two samples per cycle in each direction | Done (AMD Vivado simulator) |
| `owr_front_end_polarfire` | FE-3: Microchip PolarFire front-end adapter, IOD transmit gearing (eight samples) and DDR input registers (two samples) | Done (QuestaSim with the PolarFire library, Libero SoC timing) |

## Open items

| Item | State |
| --- | --- |
| Sample groups and front ends: data signalling rates above one bit per `LinkClk` cycle | Done in release 0.2.0: `owr_front_end`, `owr_front_end_versal`, `owr_front_end_polarfire` ([user guide](user_guide.md), section 4.5) |
| Synthesis on a target device: resources and timing closure of `LinkClk` | PolarFire done: `owr_core` with eight transmit and two receive samples on `owr_front_end_polarfire` meets timing at `LinkClk` 100 MHz on a MPF100T of speed grade STD, minimum period 8.30 ns ([verification report](../hdl/owr_front_end_polarfire/docs/verification_report.md)). Versal open: there are no implementation figures for Versal in this release; the RTL elaboration of the integration example passes; `tools/synth_vivado.py --versal` runs the implementation |
| Hardware test of the front-end adapters with a PolarFire board and a Versal board (VCK190) as part of a reference system of the family, against SpaceWire equipment (LVDS I/O buffers of the target, cable) | Next |
| Native mode of the Versal adapter: the serialisers and deserialisers of the XPHY, accessible only through the AMD Advanced IO Wizard, for eight samples per cycle in each direction | Open: enters a release when it works without a feature that AMD marks as Beta (the asynchronous mode of the wizard) |
| Code coverage with QuestaSim | Done: [coverage.md](coverage.md) |
