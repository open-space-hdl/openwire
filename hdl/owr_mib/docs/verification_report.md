# owr_mib: Verification Report

## 1. Test results

Run on 2026-12-02 with GHDL 6.0.0 (mcode), VUnit 5.0.0.dev7, UVVM 2026.03.20, Open Logic 4.8.0-ft.2: complete
regression `python run.py -p 3`, 283 of 283 tests passed.

| Testbench | Tests | Passed |
| --- | --- | --- |
| `owr_mib_tb` | 13 (8 tests, TC-MG-09 in three configurations, TC-MG-10 in `samples_1_1` and `samples_8_2`) | 13 |

QuestaSim (Questa Pro Microchip Edition 2024.3), complete regression with code coverage
(`python run.py --questa --coverage -p 1`) at a time resolution of 1 fs on 2026-12-06 with Open Logic 4.8.0-ft.2
(release 0.2.0): all 13 tests of `owr_mib_tb` pass, TC-MG-10 included. The 11 tests of release
0.1.1 passed in QuestaSim without code coverage on 2026-11-18.

## 2. Summary

All test cases pass; every requirement of the specification is covered (see the verification plan). VSG reports no
errors and no warnings; `python tools/regmap.py --check` confirms that the VHDL package, the register map and the C
header match the description.

Findings:

| Finding | Fix |
| --- | --- |
| The write data and byte enables of the AXI4-Lite slave are undefined before the first write; a first read carried them into the request FIFO and the ECC decoder propagated the undefined bits into the double error flag in simulation | Read requests carry zeros in the data fields |
| A read of ECC_COUNT in the cycle after a clear returned the value before the clear (read latency of the EDAC monitor) | The register file selects the read data one cycle after `Rb_Rd` |

Observation: the UVVM AXI4-Lite VVC issues a read in parallel with a preceding write (AXI4-Lite has no ordering
between the read and write channels); software that needs the value of a write waits for the write response, as
TC-MG-09 does.
