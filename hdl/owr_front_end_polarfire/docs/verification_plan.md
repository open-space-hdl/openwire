# owr_front_end_polarfire: Verification Plan

## 1. Overview

The adapter is verified in QuestaSim with the PolarFire simulation library and the HDL that Libero generates for the
IOD components. The far end is the Data-Strobe far-end model of `tb/` on the LVDS pins. Tests observe the pins, the
sample-group ports and the ports of `owr_core`.

## 2. Test configuration

| Testbench | DUT and environment |
| --- | --- |
| `owr_front_end_polarfire_tb` | Adapter alone: sample-group source and checker in `LinkClk`, far-end model on the pins |
| `owr_front_end_polarfire_core_tb` | Adapter with `owr_core` (`TxSamples_g` = 8, `RxSamples_g` = 2, `LinkClkFreq_g` 150 MHz): AXI4-Lite and AXI4-Stream VVCs as in the core bench, far-end model on the pins |

The PolarFire library is compiled with `+delay_mode_zero` (functional simulation). The benches run locally; the
results go into the verification report with the date and the run line.

## 3. Test cases

| Test ID | Description | Requirements |
| --- | --- | --- |
| TC-FP-01 (`owr_front_end_polarfire_tb`) | Transmit groups with one edge at every sample position: the pin edge appears k transmit sample periods after the group start; far-end edges in both halves of a `LinkClk` cycle appear in receive sample 0 or 1; data and strobe '0' until `Stat_Ready` | FE-PF-01, FE-PF-04 |
| TC-FP-02 (`owr_front_end_polarfire_tb`) | Reset release: CCC lock, start of the transmit interface, `Stat_Ready`, groups in every cycle without gap for 20000 cycles; reset during traffic: outputs '0', restart, `Stat_Ready` again | FE-PF-02, FE-PF-03, FE-PF-06 |
| TC-FP-03 (`owr_front_end_polarfire_tb`) | Receive latency from the pins to `Smp_DIn` constant over 100 restarts; value recorded for `RxLatency_g` | FE-PF-05 |
| TC-FP-04 (`owr_front_end_polarfire_core_tb`) | With `owr_core`: link start at 10 Mb/s (initial bit period 100 ns +/- 10 % at the pins), Run at 300 Mb/s and 200 Mb/s transmit, the far end sending at the fastest specified receive rate, packets in both directions decoded by the far-end model; disconnect at the pins | FE-PF-01, FE-PF-05 |

## 4. Requirement coverage

| Requirement | Test cases |
| --- | --- |
| FE-PF-01 | TC-FP-01, TC-FP-04 |
| FE-PF-02 | TC-FP-02 |
| FE-PF-03 | TC-FP-02 |
| FE-PF-04 | TC-FP-01 |
| FE-PF-05 | TC-FP-03, TC-FP-04 |
| FE-PF-06 | TC-FP-02 |

## 5. Synthesis check

Libero synthesis, place and route and timing analysis of the adapter with `owr_core` for a PolarFire device (MPF300T):
timing met at `LinkClk` 150 MHz and at the high-speed I/O clock, transmit pins in one I/O lane. The resources and the
timing go into the verification report.
