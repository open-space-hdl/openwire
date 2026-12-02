# owr_front_end_versal: Verification Plan

## 1. Overview

The adapter is verified in the AMD Vivado simulator with the simulation sources that Vivado exports for the generated
wizard (XPHY and XPLL models). The far end is the Data-Strobe far-end model of `tb/` on the LVDS pins (differential
pairs driven and decoded in continuous time). Tests observe the pins, the sample-group ports and the ports of
`owr_core`.

## 2. Test configuration

| Testbench | DUT and environment |
| --- | --- |
| `owr_front_end_versal_tb` | Adapter alone: sample-group source and checker in `LinkClk`, far-end model on the pins |
| `owr_front_end_versal_core_tb` | Adapter with `owr_core` (`TxSamples_g` = `RxSamples_g` = 8, `LinkClkFreq_g` 150 MHz): AXI4-Lite and AXI4-Stream VVCs as in the core bench, far-end model on the pins |

Runner: `tools/run_xsim.py`. The benches run locally, not in the CI; the results go
into the verification report with the date and the run line.

## 3. Test cases

| Test ID | Description | Requirements |
| --- | --- | --- |
| TC-FV-01 (`owr_front_end_versal_tb`) | Transmit groups with one edge at every sample position: the pin edge appears k sample periods after the group start; far-end edges at every position of the sample grid appear in the expected receive sample; data and strobe '0' until `Stat_Ready` | FE-VE-01, FE-VE-04 |
| TC-FV-02 (`owr_front_end_versal_tb`) | Reset release: XPLL lock, interface ready, `Stat_Ready`, groups in every cycle without gap for 20000 cycles; reset during traffic: outputs '0', restart, `Stat_Ready` again | FE-VE-02, FE-VE-03, FE-VE-06 |
| TC-FV-03 (`owr_front_end_versal_tb`) | Receive latency from the pins to `Smp_DIn` constant over 100 restarts; value recorded for `RxLatency_g` | FE-VE-05 |
| TC-FV-04 (`owr_front_end_versal_core_tb`) | With `owr_core`: link start at 10 Mb/s (initial bit period 100 ns +/- 10 % at the pins), Run at 300 Mb/s and at 200 Mb/s, packets in both directions decoded by the far-end model, the far end sending at the fastest specified rate; disconnect at the pins: the transmitter of the core resets data and strobe between 727 ns and 1 us plus the reaction of the link state machine after the last far-end edge | FE-VE-01, FE-VE-05 |

## 4. Requirement coverage

| Requirement | Test cases |
| --- | --- |
| FE-VE-01 | TC-FV-01, TC-FV-04 |
| FE-VE-02 | TC-FV-02 |
| FE-VE-03 | TC-FV-02 |
| FE-VE-04 | TC-FV-01 |
| FE-VE-05 | TC-FV-03, TC-FV-04 |
| FE-VE-06 | TC-FV-02 |

## 5. Synthesis check

Vivado out-of-context synthesis and implementation of the adapter with `owr_core` for the VCK190 device: no critical
warning of the wizard, timing met at `LinkClk` 150 MHz, the four pins in one bank. The resources and the timing go into
the verification report.
