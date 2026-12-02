# owr_front_end_versal: Verification Plan

## 1. Overview

The adapter is verified in the AMD Vivado simulator with the unisim models of IDDRE1, ODDRE1, IBUFDS and OBUFDS. The
benches are self-checking VHDL without VUnit and UVVM, which the simulator does not run: every check that fails
reports "FAIL", and a run passes when it ends with "Simulation done: 0 failures". Tests observe the pins, the
sample-group ports and the ports of `owr_core`.

## 2. Test configuration

| Testbench | DUT and environment |
| --- | --- |
| `owr_front_end_versal_tb` | Adapter alone at `LinkClk` 125 MHz: pseudo-random sample streams in both directions, transmit pins sampled in the middle of every sample period, receive pins driven a quarter period around each sampling edge |
| `owr_front_end_versal_core_tb` | Core A: `owr_core` (`TxSamples_g` = `RxSamples_g` = 2, `LinkClkFreq_g` 125 MHz, `RxLatency_g` 1) on the adapter; core B: `owr_core` with one sample per cycle at 400 MHz; AXI4-Lite accesses and packet sources and checkers in the bench; a line with 25 ns delay and a cut |

Runner: `tools/run_xsim.py`. The benches run locally, not in the CI; the results go into the verification report with
the date and the run line.

## 3. Test cases

| Test ID | Description | Requirements |
| --- | --- | --- |
| TC-FV-01 (`owr_front_end_versal_tb`) | Pseudo-random streams for 5000 cycles: the pins carry every transmit sample in order with a constant latency, LVDS outputs complementary; the groups carry every line sample in order, the receive latency gives `RxLatency_g` = 1; data and strobe '0' during the reset at start and 1 ns after a reset in traffic; the same latencies after the restart | FE-VE-01, FE-VE-02, FE-VE-03 |
| TC-FV-02 (`owr_front_end_versal_core_tb`) | With `owr_core`: link start, initial bit period at the pins 90 to 110 ns; 12 packets of 1 to 200 bytes in each direction with A at 250 Mb/s (run divider 1) and B at 200 Mb/s (5 ns bits, the fastest rate that the two receive samples of A decode), again with A at 125 Mb/s; no error; line cut: disconnect error at A, link start again, 12 packets in each direction | FE-VE-01, FE-VE-02 |

## 4. Requirement coverage

| Requirement | Test cases |
| --- | --- |
| FE-VE-01 | TC-FV-01, TC-FV-02 |
| FE-VE-02 | TC-FV-01, TC-FV-02 |
| FE-VE-03 | TC-FV-01 |

## 5. Synthesis check

`python tools/synth_vivado.py --versal` implements `synth/owr_front_end_versal_top.vhd` for the VCK190 device
(xcvc1902-vsva2197-2MP-e-S) with LVDS15 on the data and strobe pins: the registers placed in the I/O logic, timing at
`LinkClk` 125 MHz. `--rtl` runs the RTL elaboration only, which needs no synthesis licence. The results go into the
verification report.
