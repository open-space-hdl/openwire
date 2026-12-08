# Changelog

The notable changes of OpenWire. The versions follow semantic versioning: 0.y.z while the core is at TRL 3, a
major version for an incompatible change of ports, stream formats, generics or register map, a minor version for a
feature and a patch version for a fix.

## [0.2.0] - 2026-12-06

Minor release: sample groups and front ends raise the data signalling rate above one bit per `LinkClk` cycle. The
additions are compatible: the new generics keep one sample per cycle by default, the new ports have defaults, and the
register map gains the register FRONT_END. Verified by simulation (TRL 3) on Open Logic 4.8.0-ft.2 (1f4a6c3): 283 of
283 tests in GHDL and in QuestaSim with code coverage (`docs/coverage.md`), the PolarFire adapter in QuestaSim with
the PolarFire library (4 of 4 tests) and the Versal adapter in the AMD Vivado simulator (2 of 2 tests). `owr_core` on
the PolarFire adapter meets timing at `LinkClk` 100 MHz on a PolarFire MPF100T of speed grade STD (Libero SoC). The
core and the adapters have not been tested on hardware yet.

### Added

- Sample groups: the Encoding layer exchanges data and strobe as groups of `TxSamples_g` transmit and `RxSamples_g`
  receive samples per `LinkClk` cycle (1 to 10, default 1), so that DDR registers and the serialisers of the I/O raise
  the data signalling rate above one bit per clock cycle. The transmitter places every bit edge on a sample and sends
  at most two bits per cycle; the receiver decodes up to three bits per cycle. New ports `Smp_DOut`, `Smp_SOut`,
  `Smp_DIn`, `Smp_SIn` of `owr_core`; `Spw_DOut`, `Spw_SOut`, `Spw_DIn`, `Spw_SIn` keep their function with one
  sample per cycle. New generic `RxLatency_g` (0 to 15): the receive latency of the front end, which keeps the
  disconnect time at 727 ns to 1 us.
- Generic front end `owr_front_end`: serialiser and deserialiser in fabric flip-flops at phase-aligned multiples of
  `LinkClk`, with `owr_front_end_pkg.frontEndRxLatency` for `RxLatency_g`.
- Register FRONT_END (0x4C): the transmit and receive samples per cycle.
- Front-end adapter `owr_front_end_versal` for AMD Versal: two samples per cycle in each direction through ODDRE1 and
  IDDRE1 of the I/O logic with LVDS buffers; benches in the AMD Vivado simulator (`tools/run_xsim.py`, TC-FV-01,
  TC-FV-02); `tools/synth_vivado.py --versal` for the integration example `owr_front_end_versal_top`.
- Front-end adapter `owr_front_end_polarfire` for Microchip PolarFire and PolarFire SoC: eight transmit samples per
  cycle through the IOD transmit gearing (TX_DDRX_B, ratio 4) with the clock-trained transmit CCC that provides
  `LinkClk`, two receive samples through the DDR input registers; the Libero SoC components from `tcl/owr_iod.tcl`;
  benches in QuestaSim with the PolarFire library (`tools/run_polarfire.py`, TC-FP-01 to TC-FP-04);
  `tools/synth_polarfire.py` for the integration example `owr_front_end_polarfire_top`, with the constraints of the
  clock crossings in the form of Libero SoC (`set_max_delay -ignore_clock_latency`).
- Verification: the sample line model `owr_tb_line_model` and skew and jitter of the far-end model; tests of the
  sample groups (TC-EN-18 to TC-EN-26), of the Data Link layer at two bits per cycle (TC-DL-45), of the generic front
  end (TC-FE-01 to TC-FE-05), of FRONT_END (TC-MG-10) and of two cores with sample groups (TC-CORE-19, TC-CORE-20).

### Changed

- LINK_SPEED.RUN_DIV and LINK_SPEED.INIT_DIV count transmit sample periods (`LinkClk` cycles with one transmit sample,
  as before). RUN_DIV values below `ceil(TxSamples_g / 2)` are treated as `ceil(TxSamples_g / 2)`.
- More bit transitions in one receive group than the receiver decodes in a cycle (only with more than three receive
  samples) are a receive error, reported as a parity error.
- The transmitter computes its bit boundaries and the acknowledge of the presented character from its own registers
  and the bit count of the current character, without a path through the encoder: the timing paths from the Data Link
  layer to the bit timer and to the transmit FIFO are shorter. The behaviour is unchanged.
- Verification: QuestaSim runs at the time resolution of GHDL, 1 fs (`run.py` passes `-t fs`); at the 1 ps of VUnit,
  sample periods of a clock period divided by the samples per cycle were truncated.
- Documentation: the README presents the front ends and their rates; the user guide states the integration
  constraints of each device family (section 8); the roadmap names the hardware tests of the adapters with PolarFire
  and Versal boards as the next step and the native mode of the Versal adapter as an open item; the conventions
  describe the release branches and the QuestaSim run of a release.

### Fixed

- A reset of the core at a bit boundary with data and strobe at '1' could change both signals in the same clock edge.
  The transmitter now holds data during such a reset and resets strobe first (ECSS 5.4.4c).
- Verification: the read-after-write test of the management interface (TC-MG-09) issues each write only when the
  read of the previous value is complete. The AXI4-Lite read and write channels are independent, so a write queued
  behind a pending read could otherwise reach the register first.

## [0.1.1] - 2026-11-18

Patch release on Open Logic 4.8.0-ft.2 (1f4a6c3), based on Open Logic 4.8.0. No port, generic, stream format or
register of OpenWire changes, and the RTL is that of 0.1.0. Verified by simulation (TRL 3) on Open Logic 4.8.0-ft.2:
111 of 111 tests in GHDL and in QuestaSim without code coverage; the code coverage of 0.1.0 (`docs/coverage.md`)
applies unchanged.

### Changed

- Open Logic 4.8.0-ft.2 (1f4a6c3), the fault-tolerant fork based on Open Logic 4.8.0 (from 4.7.0-ft.6). The Open
  Logic VHDL sources that OpenWire uses are identical in both tags, so no port, generic or behaviour of OpenWire
  changes. Of the files of these entities only the scoped AMD Vivado constraint of `olo_base_ram_sdp` changes: it also
  finds the first read register of a LUTRAM (asynchronous FIFOs) after retiming and reports a critical warning when it
  finds none.
- Verification: the test end compares the alert counters of every level itself and ends the simulation with a
  failure, whatever the stop limits of the test.
- README and roadmap: the hardware test for TRL 4 is part of a reference system of the family.
- Documentation website: builds with Python-Markdown 3.11.3 (heading anchors hook takes the new optional argument;
  markdown pinned).

### Fixed

- Documentation website: the figures are shown again (selectolax 1.0.0 pinned for the build).

## [0.1.0] - 2026-10-18

First release. A SpaceWire port with a node interface according to ECSS-E-ST-50-12C Rev.1. Verified by simulation
(TRL 3) in GHDL and QuestaSim, on Open Logic 4.7.0-ft.6.
