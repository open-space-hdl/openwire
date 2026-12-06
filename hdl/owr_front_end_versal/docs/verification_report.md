# owr_front_end_versal: Verification Report

## 1. Test results

Run on 2026-12-02 with the AMD Vivado 2025.2 simulator and the unisim library: `python tools/run_xsim.py`.

| Testbench | Result |
| --- | --- |
| `owr_front_end_versal_tb` (TC-FV-01) | Simulation done: 0 failures |
| `owr_front_end_versal_core_tb` (TC-FV-02) | Simulation done: 0 failures |

Release 0.2.0: the run of 2026-12-02 on the sources of the release passes both tests with the measured values below.

## 2. Summary

Both test cases pass; every requirement of the specification is covered (see the verification plan). VSG reports no
errors and no warnings.

Measured values:

| Item | Value |
| --- | --- |
| Transmit latency: rising edge presenting a group to the first sample at the pins | 8 ns (one `LinkClk` cycle at 125 MHz) |
| Receive latency: sampling edge to the group | 4 receive samples; `RxLatency_g` = 1 |
| Initial bit period of core A at the pins | 100 ns |
| Link start to Run | 22.5 us after the release of the reset |
| Packets | 12 in each direction at 250 Mb/s (A) and 200 Mb/s (B), at 125 Mb/s (A), and after the line cut |

Synthesis: RTL elaboration of `owr_front_end_versal_top` with AMD Vivado 2025.2 for xcvc1902-vsva2197-2MP-e-S
(`python tools/synth_vivado.py --versal --rtl`) without errors and without critical warnings. Resources and timing
after implementation are not part of this report.

Findings: none in the design.
