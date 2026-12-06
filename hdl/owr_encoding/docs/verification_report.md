# owr_encoding: Verification Report

## 1. Test results

Run on 2026-12-02 with GHDL 6.0.0 (mcode), VUnit 5.0.0.dev7, UVVM 2026.03.20, Open Logic 4.8.0-ft.2: complete
regression `python run.py -p 3`, 283 of 283 tests passed.

| Testbench | Tests | Passed |
| --- | --- | --- |
| `owr_encoding_tb` | 150: the 28 tests with one sample per cycle (4 transmit tests, TC-EN-01 and TC-EN-02 in the configuration `n1m1`; 8 receive tests in `sync_2`, `sync_3` and `sync_4`) and 122 tests of the sample groups in the configurations of the verification plan (1 to 10 samples per cycle) | 150 |

QuestaSim (Questa Pro Microchip Edition 2024.3), complete regression with code coverage
(`python run.py --questa --coverage -p 1`) at a time resolution of 1 fs on 2026-12-06 with Open Logic 4.8.0-ft.2
(release 0.2.0): all 150 tests of `owr_encoding_tb` pass, the tests of the sample groups included.
The 28 tests of release 0.1.1 passed in QuestaSim without code coverage on 2026-11-18.

## 2. Summary

All 150 test cases pass, the receive tests with 2, 3 and 4 synchroniser stages and the tests of the sample groups with
every value of `TxSamples_g` and `RxSamples_g`; every requirement of the specification is covered (see the verification
plan). VSG reports no errors and no warnings.

Mutation check of the sample-group logic (2026-12-02): eleven deliberate defects of the committed RTL, each run against
the tests that check it, and each made a test fail: the previous sample of a group taken from the group instead of the
register (TC-EN-20, TC-EN-23), the overrun check removed (TC-EN-22), one bit decoded per cycle (TC-EN-20), the second
bit boundary of a group ignored in the sample fill (TC-EN-18), the minimum run divider removed (TC-EN-18), the data hold
of the reset removed (TC-EN-27), the initial divider computed from the clock instead of the transmit sample rate
(TC-EN-19), `RxLatency_g` left out of the disconnect time (TC-EN-24), the loopback sample index changed (TC-EN-25),
and the transmit and the receive sample order of `owr_front_end` reversed (TC-FE-01, TC-FE-02; the other mutations of
the front end are listed in its report). In the first run three defects passed; TC-EN-22 then gained 16 sequences
with different bit periods and TC-EN-25 a second run divider, and one defect (every edge one sample later) was
replaced because a constant latency of one sample cannot be told from a longer line.

The transmitter computes its bit boundaries and the character acknowledge from its registers and the bit count of the
current character (architecture, section 3.1). After this change (2026-12-02) the complete GHDL regression passed
again, 283 of 283 tests, and the mutation check of the transmitter was repeated: the second bit boundary ignored in
the fill, the minimum run divider removed, the data hold of the reset removed, the acknowledge of a character other
than a Null as the first character (TC-EN-01), the acknowledge one bit early (TC-EN-02) and the start of the
transmitter one bit period late (TC-EN-04) each made a test fail.

Findings:

| Finding | Resolution |
| --- | --- |
| The transmitter took the presented character as its first character after Transmit Enable; ECSS 5.4.5 requires a Null | EN-1 sends a Null as the first character and takes the presented character only if it is a Null (EN-TX-06) |
| The reset input set data and strobe to '0' in the same cycle, a simultaneous transition when both were '1' (ECSS 5.4.4c) | Strobe is reset in the first and data in the second cycle of the reset (EN-TX-07) |
| A reset asserted in the cycle of a bit boundary with data and strobe at '1' could still change both in one clock edge: the bit step of that cycle set data while the reset cleared strobe (found by TC-EN-27, present since the fix above) | During a reset with data and strobe at '1' the transmitter holds data at '1' and resets strobe; data follows in the next reset cycle (EN-TX-07) |
| Transmit Enable asserted again before the end of the controlled reset left data or strobe at '1' and the transmitter inactive until Transmit Enable was de-asserted again (found by the condition coverage) | The controlled reset continues while the transmitter is inactive; the restart follows at a bit boundary (EN-TX-07). In the core the link state machine keeps Transmit Enable low for at least 19.2 us, so the core was not affected |
| A first Null followed by a data character is not detected by a receiver (its last parity bit is '1') | Correct behaviour of ECSS 5.4.6 (Figure 5-18); the tests send a control character after the first Null, as the Started state does |

Observations:

- The receiver decodes a far-end bit period of 12 ns with a 100 MHz clock (1.2 clock periods); the model has no
  jitter, so the margin for skew and jitter on a real line is the difference to one clock period.
- After a simultaneous transition the receiver reported a parity or ESC error within 4 us in all 20 cases.
- Data and strobe pass the triplicated synchroniser `olo_intf_sync` (three chains and a majority voter). Its latency
  equals that of one chain, so the disconnect time and the receive timing are the same as with a single chain; all 12
  test cases pass unchanged.
