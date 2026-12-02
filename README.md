# OpenWire

[![TRL 3](docs/img/trl-3.svg)](https://openspacehdl.org/trl/)

OpenWire is an open SpaceWire implementation that is based on the Open Logic VHDL Library.

It implements a SpaceWire port with a node interface according to
[ECSS-E-ST-50-12C Rev.1](https://ecss.nl/standard/ecss-e-st-50-12c-rev-1-spacewire-links-nodes-routers-and-networks-15-may-2019/)
(15 May 2019): Encoding layer (Data-Strobe encoding and decoding, parity, Null detection, disconnect, data signalling
rates), Data Link layer (flow control, sending priority, link state machine, link error recovery), the Network layer
of a node (packet service, time-codes, distributed interrupts) and the Management Information Base with an AXI4-Lite
register interface. The core contains no vendor code, and every FIFO, clock domain crossing and synchroniser uses the
fault-tolerant entities of [Open Logic](https://github.com/open-logic/open-logic) (SECDED ECC, TMR synchronisers).
With one sample per clock cycle the receiver samples data and strobe with the port clock. With sample groups a front
end serialises and deserialises data and strobe at a multiple of the port clock, so that the data signalling rate is
no longer bound to one bit per clock cycle: a technology-independent front end and front-end adapters for AMD Versal
and Microchip PolarFire devices are part of the release (see [Front ends](#front-ends)).

## Status

**Technology readiness level: TRL 3** (fully verified by simulation). The core and its front-end adapters have not
been tested on hardware yet and have no flight heritage; see [what the levels mean](https://openspacehdl.org/trl/) and
the next steps in the [roadmap](docs/roadmap.md#technology-readiness).

The core is complete and verified in simulation: 283 tests at unit, layer and core level in GHDL and QuestaSim, with
every statement, branch and state machine item covered or justified (see [docs/coverage.md](docs/coverage.md)). The
[compliance matrix](docs/compliance.md) traces every ECSS clause in scope to its requirements and test cases. Two cores
exchange packets at 97 % of the data character rate in both directions, recover from line cuts and receive errors,
and interoperate with an independent Data-Strobe model of the far end; with sample groups, also through the generic
front end, two cores start the link, exchange packets and recover from a line cut. The front-end adapters are
verified with the simulation models of their device families: the Versal adapter in the AMD Vivado simulator, the
PolarFire adapter in QuestaSim with the PolarFire library, each alone and with two cores exchanging packets over it.
`owr_core` on the PolarFire adapter meets timing at `LinkClk` 100 MHz on a PolarFire MPF100T of speed grade STD
(Libero SoC); there are no implementation figures for Versal in this release. A hardware test as part of a reference
system of the family is open; see [docs/roadmap.md](docs/roadmap.md).

## Front ends

`owr_core` exchanges data and strobe as groups of `TxSamples_g` transmit and `RxSamples_g` receive samples per
`LinkClk` cycle (1 to 10 each). The transmitter places every bit edge on a sample and sends at most two bits per
cycle; the receiver decodes up to three bits per cycle. A front end connects the groups to the pins:

| Front end | Devices | Samples (transmit, receive) | Example | Fastest transmit rate | Fastest receive rate |
| --- | --- | --- | --- | --- | --- |
| None: the core drives and samples the line | Any FPGA with LVDS I/O buffers | 1, 1 | `LinkClk` 100 MHz | 100 Mb/s | about 83 Mb/s |
| [`owr_front_end`](hdl/owr_front_end/README.md): fabric flip-flops | Any FPGA; sample clocks from a PLL | 2 to 10 | `LinkClk` 50 MHz, 2 and 2 samples | 100 Mb/s | about 83 Mb/s |
| [`owr_front_end_versal`](hdl/owr_front_end_versal/README.md): ODDRE1, IDDRE1 | AMD Versal (the primitives also exist in UltraScale and UltraScale+) | 2, 2 | `LinkClk` 125 MHz | 250 Mb/s | about 208 Mb/s |
| [`owr_front_end_polarfire`](hdl/owr_front_end_polarfire/README.md): IOD transmit gearing, DDR input registers | Microchip PolarFire, PolarFire SoC | 8, 2 | `LinkClk` 100 MHz | 200 Mb/s | about 166 Mb/s |

The receive rates assume bit transitions at least 1.2 receive sample periods apart; the skew and jitter of the far end
and the cable reduce them. The adapters are target modules outside `owr_core`; the
[user guide](docs/user_guide.md) lists the rates (section 3), the interfaces (section 4.5) and the integration
constraints of each device family (section 8).

## Documentation

The documents are also published as a website: [openspacehdl.org/openwire](https://openspacehdl.org/openwire/) (built
from this repository by `tools/docs/`).

| Document | Content |
| --- | --- |
| [docs/architecture.md](docs/architecture.md) | Architecture: layers, building blocks, owned ECSS clauses, Open Logic usage, verification |
| [docs/user_guide.md](docs/user_guide.md) | Integration: sources, generics, clocks, interfaces, line drivers and receivers, programming sequence |
| [docs/conventions.md](docs/conventions.md) | Coding, verification and repository conventions |
| [docs/roadmap.md](docs/roadmap.md) | Development plan and module status |
| [docs/compliance.md](docs/compliance.md) | ECSS compliance matrix: requirements and test cases of every clause (generated) |
| [docs/coverage.md](docs/coverage.md) | Code coverage of the regression with QuestaSim |
| [hdl/owr_mib/docs/register_map.md](hdl/owr_mib/docs/register_map.md) | Register map of the MIB (generated; C header `sw/owr_regs.h`) |
| `hdl/<module>/docs/` | Specification, architecture, verification plan and verification report of each module |

## Repository structure

```text
openwire/
|-- docs/             Top-level documentation
|-- hdl/<module>/     One folder per module: src/, tb/, docs/; the front-end adapters also synth/ (integration
|                     example) and, for PolarFire, tcl/ (Libero SoC components)
|-- tb/               Verification components shared by the testbenches (Data-Strobe far-end model, line model)
|-- lint/             VSG configuration (Open Logic rules), synthesizability check
|-- tools/            Compliance matrix and register map generators, vendor simulations of the front-end adapters
|   |                 (AMD Vivado simulator, QuestaSim with the PolarFire library), synthesis scripts for AMD Vivado
|   |                 and Libero SoC
|   `-- docs/         Documentation website (MkDocs)
|-- sw/               C header of the register map (generated)
|-- open-logic/       Git submodule: Open Logic (fault-tolerant entities branch)
|-- uvvm/             Git submodule: UVVM verification framework
|-- component_list.txt  Modules in dependency order
|-- compile_order.txt   Synthesis sources in compile order (python run.py --compile-order)
`-- run.py            VUnit regression runner
```

## Running the tests

Prerequisites: Python 3, [GHDL](https://github.com/ghdl/ghdl) on the `PATH` and the Python packages of
`requirements.txt`.

```shell
git submodule update --init
python -m pip install -r requirements.txt
python run.py -p 8              # full regression with GHDL, 8 parallel simulations
python run.py "*owr_encoding*"  # one module
python run.py --questa <test>   # QuestaSim
python run.py --questa --coverage -p 1  # code coverage, see docs/coverage.md
python tools/run_xsim.py        # owr_front_end_versal in the AMD Vivado simulator (unisim models)
python tools/run_polarfire.py -p 1  # owr_front_end_polarfire in QuestaSim with the PolarFire library
```

`run.py` compiles Open Logic into the VHDL library `olo`, the required UVVM components into their own libraries and
all OpenWire sources into the library `openwire`. `OWR_GHDL_SIM_FLAGS` passes extra flags to the GHDL simulation,
for example `--vcd=wave.vcd` for a waveform. QuestaSim runs at the time resolution of GHDL, 1 fs. The benches of the
front-end adapters need the simulation models of their vendors: AMD Vivado (`VIVADO_PATH`) and Libero SoC with its
QuestaSim (`LIBERO_PATH`); the READMEs of the adapters describe them.

Checks besides the regression:

```shell
python lint/lint.py                 # VSG, no errors and no warnings
python lint/synth_check.py          # GHDL synthesis of owr_core (after python run.py --compile)
python tools/compliance.py --check  # every ECSS clause and requirement traced to a test case
python tools/regmap.py --check      # generated register map files match hdl/owr_mib/regs/owr_regs.yml
python tools/synth_polarfire.py     # owr_core on owr_front_end_polarfire with Libero SoC: timing and resources
python tools/synth_vivado.py --part <part>  # owr_core with AMD Vivado (--versal: on owr_front_end_versal)
python -m mkdocs build -f tools/docs/mkdocs.yml  # documentation website, fails on broken links
```

## Licence

OpenWire is licensed under the [PSI HDL Library License, Version 1.0](License.txt), the licence of Open Logic
(LGPL 2.1 with an exception for binaries, see [LGPL2_1.txt](LGPL2_1.txt)).
