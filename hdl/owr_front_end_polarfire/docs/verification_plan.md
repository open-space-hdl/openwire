# owr_front_end_polarfire: Verification Plan

## 1. Overview

The adapter is verified in QuestaSim with the PolarFire simulation library (precompiled with Libero SoC) and the HDL
that Libero SoC generates for the IOD components (`tools/run_polarfire.py`, VUnit and UVVM, 1 fs resolution). Tests
observe the pins, the sample-group ports and the ports of `owr_core`.

## 2. Test configuration

| Testbench | DUT and environment |
| --- | --- |
| `owr_front_end_polarfire_tb` | Adapter alone with a 50 MHz reference clock: pseudo-random streams in both directions, the transmit pins sampled in the middle of every transmit sample period after the marker, the receive pins driven a quarter period around each sampling edge |
| `owr_front_end_polarfire_core_tb` | Core A: `owr_core` (`TxSamples_g` = 8, `RxSamples_g` = 2, `LinkClkFreq_g` 100 MHz, `RxLatency_g` 1) on the adapter; core B: `owr_core` with one sample per cycle at 400 MHz (node of the core bench); AXI4-Lite and AXI4-Stream VVCs; a line with 25 ns delay and a cut |

The benches run locally; the results go into the verification report with the date and the run line.

## 3. Test cases

| Test ID | Description | Requirements |
| --- | --- | --- |
| TC-FP-01 (`owr_front_end_polarfire_tb`, `test_order`) | 2000 cycles of pseudo-random streams: the pins carry every transmit sample in order (sample 0 first) with a constant latency, LVDS outputs complementary; the groups carry every line sample in order (`QR` sample 0); the receive latency gives `RxLatency_g` = 1; data and strobe '0' from the reset to `Stat_Ready` | FE-PF-01, FE-PF-04 |
| TC-FP-02 (`owr_front_end_polarfire_tb`, `test_start_restart`) | Reset release: lock, clock training, `Stat_Ready`; streams without gap for 20000 cycles; reset during traffic: `Stat_Ready` cleared, outputs '0' during the reset; restart with the same latencies | FE-PF-02, FE-PF-03, FE-PF-04, FE-PF-06 |
| TC-FP-03 (`owr_front_end_polarfire_tb`, `test_latency_restarts`) | Ten restarts after resets of different lengths: transmit and receive latency the same after every start | FE-PF-05, FE-PF-06 |
| TC-FP-04 (`owr_front_end_polarfire_core_tb`, `test_core_link`) | With `owr_core`: FRONT_END of A; link start, initial bit period at the pins of A 90 to 110 ns; 20 packets in each direction with A at 200 Mb/s (run divider 4) and B at 133 Mb/s (7.5 ns, the fastest rate of B that the two receive samples of A decode), 10 more with A at 100 Mb/s; no error, one link start; line cut: disconnect error at A, link start again, 5 packets in each direction | FE-PF-01, FE-PF-03, FE-PF-05 |

## 4. Requirement coverage

| Requirement | Test cases |
| --- | --- |
| FE-PF-01 | TC-FP-01, TC-FP-04 |
| FE-PF-02 | TC-FP-02 |
| FE-PF-03 | TC-FP-02, TC-FP-04 |
| FE-PF-04 | TC-FP-01, TC-FP-02 |
| FE-PF-05 | TC-FP-03, TC-FP-04 |
| FE-PF-06 | TC-FP-02, TC-FP-03 |

## 5. Synthesis check

`python tools/synth_polarfire.py`: Libero SoC synthesis, place and route and timing analysis of
`synth/owr_front_end_polarfire_top.vhd` for MPF100T-FCG484 (STD) with the transmit pins in one lane of GPIO bank 4
(LVDS25): timing at `LinkClk` 100 MHz and at the high-speed I/O clock. The resources and the timing go into the
verification report.
