# owr_front_end: Verification Report

## 1. Test results

Run on 2026-12-02 with GHDL 6.0.0 (mcode), VUnit 5.0.0.dev7, UVVM 2026.03.20, Open Logic 4.8.0-ft.2: complete
regression `python run.py -p 3`, 283 of 283 tests passed.

| Testbench | Tests | Passed |
| --- | --- | --- |
| `owr_front_end_tb` | 44 (TC-FE-01 to TC-FE-04 in the 11 configurations `n2m2` to `n10m10`, `n8m2`, `n2m8`) | 44 |
| `lint/synth_check.py` (TC-FE-05) | 4 configurations that synthesise (2 and 2, 10 and 10, 8 and 2, 2 and 8 samples), 2 configurations outside the range (1 and 11) | 6 |

QuestaSim (Questa Pro Microchip Edition 2024.3), complete regression with code coverage
(`python run.py --questa --coverage -p 1`) at a time resolution of 1 fs on 2026-12-06 with Open Logic 4.8.0-ft.2
(release 0.2.0): all 44 tests of `owr_front_end_tb` pass with the latencies measured in GHDL.

The connection to `owr_core` passes TC-CORE-20 (`front_end_4_4`).

## 2. Summary

All test cases pass; every requirement of the specification is covered (see the verification plan). VSG reports no
errors and no warnings. `lint/synth_check.py` synthesises the front end with GHDL at the bounds of its generics without
errors and without inferred latches.

Measured latencies (constant after `Stat_Ready`, the same before and after a reset in TC-FE-04):

| Samples per cycle | Transmit latency: group sample to line, in transmit samples | Receive latency: line to group sample, in receive samples | Receive latency beyond a direct input, in `LinkClk` cycles (`frontEndRxLatency`) |
| --- | --- | --- | --- |
| 2 | 5 | 10 | 4 |
| 3 | 6 | 13 | 3 |
| 4 | 7 | 18 | 3 |
| 5 | 8 | 23 | 3 |
| 6 | 9 | 22 | 2 |
| 7 | 10 | 26 | 2 |
| 8 | 11 | 30 | 2 |
| 9 | 12 | 34 | 2 |
| 10 | 13 | 38 | 2 |

The transmit latency depends on N only (`n8m2` 11, `n2m8` 5), the receive latency on M only (`n8m2` 10, `n2m8` 30).
TC-FE-02 checks the last column against `owr_front_end_pkg.frontEndRxLatency` for every M.

Mutation check (2026-12-02), each deliberate defect of the committed RTL made its test fail: transmit sample order
reversed (TC-FE-01), receive sample order reversed (TC-FE-02), one transmit sample of a group replaced by its
neighbour (TC-FE-03), one receive sample of a group replaced by its neighbour (TC-FE-03), output register driving '1'
while no sample is valid (TC-FE-01, TC-FE-04). The last one first passed: the tests checked the line only after
`Stat_Ready`; every test now checks it from the end of the reset.

Findings: none in the design.
