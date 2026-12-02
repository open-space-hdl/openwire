# owr_front_end_versal: Verification Plan

## 1. Overview

The adapter is verified in the AMD Vivado simulator with the unisim models of IDDRE1, ODDRE1, IBUFDS and OBUFDS. The
far end is the Data-Strobe far-end model of `tb/` on the LVDS pins (differential pairs driven and decoded in
continuous time). Tests observe the pins, the sample-group ports and the ports of `owr_core`.

## 2. Test configuration

| Testbench | DUT and environment |
| --- | --- |
| `owr_front_end_versal_tb` | Adapter alone at `LinkClk` 125 MHz: sample-group source and checker, line driven and sampled by the bench |
| `owr_front_end_versal_core_tb` | Adapter with `owr_core` (`TxSamples_g` = `RxSamples_g` = 2, `LinkClkFreq_g` 125 MHz): AXI4-Lite register accesses and packet ports, far-end model on the pins |

Runner: `tools/run_xsim.py`. The benches run locally, not in the CI; the results go into the verification report with
the date and the run line.

## 3. Test cases

| Test ID | Description | Requirements |
| --- | --- | --- |
| TC-FV-01 (`owr_front_end_versal_tb`) | Transmit groups with a pseudo-random sample stream: the pins carry every sample in order, sample 0 in the first half of the cycle, with a constant latency; line samples in both halves of a cycle appear in receive sample 0 and 1 of one group with a constant latency (recorded for `RxLatency_g`); data and strobe '0' during a reset | FE-VE-01, FE-VE-02, FE-VE-03 |
| TC-FV-02 (`owr_front_end_versal_core_tb`) | With `owr_core`: link start at 10 Mb/s (initial bit period 100 ns at the pins), Run at 250 Mb/s (run divider 1) and at 125 Mb/s, packets in both directions decoded by the far-end model, the far end sending at the fastest specified rate (4.8 ns); disconnect at the pins | FE-VE-01, FE-VE-02 |

## 4. Requirement coverage

| Requirement | Test cases |
| --- | --- |
| FE-VE-01 | TC-FV-01, TC-FV-02 |
| FE-VE-02 | TC-FV-01, TC-FV-02 |
| FE-VE-03 | TC-FV-01 |

## 5. Synthesis check

Vivado out-of-context synthesis of the adapter with `owr_core` for the VCK190 device (xcvc1902-vsva2197-2MP-e-S):
the registers placed in the I/O logic, timing met at `LinkClk` 125 MHz. The resources and the timing go into the
verification report.
