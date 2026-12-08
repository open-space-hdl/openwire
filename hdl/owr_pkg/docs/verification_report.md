# owr_pkg: Verification Report

## 1. Test results

Run on 2026-10-12 with GHDL 6.0.0 (mcode), VUnit 5.0.0.dev7, UVVM 2026.03.20:
`python run.py "*owr_pkg*" "*owr_cc_pulse*"`.

Run on 2026-12-02 with GHDL 6.0.0 (mcode), VUnit 5.0.0.dev7, UVVM 2026.03.20, Open Logic 4.8.0-ft.2: complete
regression `python run.py -p 3`, 283 of 283 tests passed. The tests of this module are unchanged and pass.

| Testbench | Tests | Passed |
| --- | --- | --- |
| `owr_pkg_tb` | 3 | 3 |
| `owr_cc_pulse_tb` | 12 (4 tests in 3 configurations) | 12 |

QuestaSim (Questa Pro Microchip Edition 2024.3), complete regression with code coverage
(`python run.py --questa --coverage -p 1`) at a time resolution of 1 fs on 2026-12-06 with Open Logic 4.8.0-ft.2
(release 0.2.0): all 3 tests of `owr_pkg_tb` and all 12 tests of `owr_cc_pulse_tb` pass. They
passed in QuestaSim without code coverage on 2026-11-18 (release 0.1.1).

## 2. Summary

All test cases pass; every requirement of the specification is covered (see the verification plan). VSG reports no
errors and no warnings.

Findings in the far-end model during its self test, all fixed:

| Finding | Fix |
| --- | --- |
| The receiver of the model consumed the first real edge as initialisation when the lines were already '0' at time zero | Previous values start as 'U'; the lines are taken as initialised when they are '0' or '1' |
| Waiting on a function of a shared variable never resumes | `tbWaitTxEmpty` polls the transmit queue |
