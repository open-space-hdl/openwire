# owr_encoding: Verification Plan

## 1. Overview

The Encoding layer is verified against the Data-Strobe far-end model, which encodes and decodes characters in
continuous time with its own implementation of the standard. The transmitter is checked through the characters and
edges the model decodes, the receiver through the characters and events it passes; the far-end model also injects
parity errors, illegal ESC sequences, simultaneous transitions, bit sequences around the first Null, pauses, skew
between data and strobe and edge jitter. With several samples per cycle the sample line model of `tb/` sits between
the port and the far end: it samples the continuous-time line signals of the far end into receive groups (sample k at
a configurable phase plus k receive sample periods) and turns the transmit groups into continuous-time line signals
(sample k at k transmit sample periods). It is written independently of `owr_front_end`. Tests observe ports only.

## 2. Test configuration

| Testbench | Harness | DUT and environment |
| --- | --- | --- |
| `owr_encoding_tb` | `owr_encoding_th` | `owr_encoding` at 100 MHz (initial divider 10 for one sample per cycle), sample line model with `TxSamples_g` and `RxSamples_g` of the configuration, far-end model instance 0 on the line, character source of the transmitter from queue 1, log of the receiver in log 1 |

Simulator: GHDL and QuestaSim. The receive tests (TC-EN-10 to TC-EN-17) run with 2, 3 and 4 synchroniser stages (VUnit
configurations `sync_2`, `sync_3` and `sync_4` of `hdl/owr_encoding/tb/vunit_config.py`) with one sample per cycle.
The character sequences are deterministic and mix all kinds (data, FCT, EOP, EEP, Null and broadcast codes).

Sample-group configurations (N transmit, M receive samples per cycle):

| Configuration | N | M | Tests |
| --- | --- | --- | --- |
| default, `sync_2` to `sync_4`, `n1m1` | 1 | 1 | all; TC-EN-03 and TC-EN-04 check timing in clock cycles and run with one sample only |
| `n2m2`, `n8m8`, `n10m10` | as named | as named | TC-EN-01, TC-EN-02, TC-EN-10 to TC-EN-21, TC-EN-23 to TC-EN-26 |
| `n3m3` to `n7m7`, `n9m9` | as named | as named | TC-EN-02, TC-EN-11, TC-EN-18, TC-EN-20 (every value of the generics) |
| `n8m2` | 8 | 2 | TC-EN-01, TC-EN-02, TC-EN-11, TC-EN-16, TC-EN-17, TC-EN-18, TC-EN-20, TC-EN-25, TC-EN-26 |
| `n10m2`, `n8m1` | as named | as named | TC-EN-02, TC-EN-11, TC-EN-20, TC-EN-25 |
| `n1m8` | 1 | 8 | TC-EN-02, TC-EN-11, TC-EN-17, TC-EN-20, TC-EN-22, TC-EN-25 |
| `n2m2` to `n10m10` | as named | as named | TC-EN-19 |
| `n4m4`, `n8m8`, `n10m10` | as named | as named | TC-EN-22 (more than three receive samples) |
| `n8m8_delay14`, `n1m1_delay14` | as named | as named | TC-EN-24 with a receive latency of 15 cycles (`RxLatency_g` 15) |

The sample line model adds one cycle of receive latency (`RxLatency_g` = 1 in the configurations with several receive
samples).

## 3. Test cases

| Test ID | Description | Requirements |
| --- | --- | --- |
| `test_first_null` (TC-EN-01) | Data and strobe '0' after reset; first transition on the strobe line, first character a Null with a zero parity bit, initial bit period 100 ns; after a restart the first Null is sent before the presented character, which is then taken once | EN-TX-06, EN-TX-08, EN-IF-01, EN-IF-03, EN-IF-04 |
| `test_tx_characters` (TC-EN-02) | 2000 characters of all kinds are decoded by the far end in order and without parity error | EN-TX-01 to EN-TX-05, EN-IF-01, EN-IF-05 |
| `test_tx_rates` (TC-EN-03) | Run dividers 1, 2, 7 and 255: every edge one bit period after the previous one and the sequence decoded; initial rate outside Run; rate changes every 1.7 us only at bit boundaries | EN-TX-08, EN-TX-09 |
| `test_tx_reset` (TC-EN-04) | Transmit Enable de-asserted at 16 points: strobe reset at the next bit boundary, data 100 ns later, no simultaneous transition; restart with a first Null; Transmit Enable low for one cycle with data and strobe at "01", "10" and "11": reset completed, first Null one bit period after the last reset edge, no simultaneous transition; reset input asserted with data and strobe at '1': strobe first, data one cycle later | EN-TX-07, EN-TX-06, EN-IF-03 |
| `test_null_detection` (TC-EN-10) | Characters without a Null: no gotNull, no character passed; the Null sequence with each of its three parity bits wrong is not detected, the correct sequence is; gotNull cleared only by Receive Enable; a Null after a data character with an odd number of ones is not the first Null | EN-RX-02, EN-IF-02 |
| `test_rx_characters` (TC-EN-11) | 3000 characters of all kinds at 50 Mb/s passed in order; the last character is passed only after the parity bit of the next one | EN-RX-01, EN-RX-03, EN-RX-04, EN-IF-02 |
| `test_rx_parity` (TC-EN-12) | Parity error in an FCT, a data character, an EOP and the ESC of a broadcast code: error event, the character before is not passed, no further event; reception after restart | EN-RX-04, EN-RX-07 |
| `test_rx_esc_error` (TC-EN-13) | ESC followed by ESC, EOP and EEP: ESC error, the character before the ESC is passed | EN-RX-05, EN-RX-07 |
| `test_rx_disconnect` (TC-EN-14) | No disconnect before the first edge; five disconnects with the time from the last edge between 727 ns and 1 us; no disconnect at 2 Mb/s | EN-RX-06, EN-RX-08 |
| `test_rx_simultaneous` (TC-EN-15) | 20 simultaneous transitions at different bit positions: a later parity or ESC error, no lock-up, reception after restart | EN-RX-01, EN-RX-07 |
| `test_rx_rates` (TC-EN-16) | 200 characters at bit periods of 1.2 receive sample periods (12 ns with one sample per cycle), 17 ns, 100 ns, 333 ns and 500 ns (2 Mb/s) | EN-RX-08 |
| `test_loopback` (TC-EN-17) | Port loopback: the receiver gets gotNull from the own transmitter and receives 500 characters at the run divider 4 | EN-LB-01 |
| `test_tx_group_rates` (TC-EN-18) | N = 8 and 10: run dividers from 0 (clamped to `ceil(N/2)`) to 255; every edge `Div` transmit sample periods after the previous one, bit boundaries at every sample position of a group, cycles with two boundaries, one acknowledge per character, rate changes only at bit boundaries | EN-TX-08, EN-TX-09, EN-TX-10, EN-IF-05 |
| `test_init_rate_groups` (TC-EN-19) | N = 2, 7, 8 and 10: the initial bit period gives 10 Mb/s +/- 1 Mb/s from N times the clock frequency | EN-TX-08 |
| `test_rx_group_rates` (TC-EN-20) | 1000 characters at the fastest specified bit period (1.2 receive sample periods, and one third of a clock period for M > 3), at 2 Mb/s and at three rates between, with the phase of the far end swept over all positions of a group; cycles with zero to three bits | EN-RX-01, EN-RX-08, EN-RX-10 |
| `test_rx_skew_jitter` (TC-EN-21) | Bit period of the fastest specified separation plus a skew of a fifth and a jitter of a tenth of it: 10000 characters without error; with a skew that puts data and strobe edges into one sample: receive errors or no first Null, no lock-up, reception after the restart | EN-RX-08, EN-RX-07 |
| `test_rx_overrun` (TC-EN-22) | M = 4, 8 and 10: 16 sequences that change to a bit period with four bit transitions in one receive group: one parity error event, no ESC error, no character passed after the error and no corrupted character before it, reception after restart | EN-RX-09, EN-RX-07 |
| `test_rx_simultaneous_groups` (TC-EN-23) | Simultaneous transitions at every sample position of a group and between two groups: a later parity or ESC error, no lock-up | EN-RX-01, EN-RX-07 |
| `test_disconnect_groups` (TC-EN-24) | `RxLatency_g` 0, 1 and 15: the last edge at different sample positions of a group; disconnect between 727 ns and 1 us after the last edge on the line | EN-RX-06 |
| `test_loopback_groups` (TC-EN-25) | Port loopback with N = M and with different N and M: gotNull and 500 characters at the fastest run divider that the receiver decodes and at the next one | EN-LB-01 |
| `test_tx_reset_input` (TC-EN-27) | Configurations `n1m1` and `n8m8`: reset input asserted with data and strobe at '1' in the cycle of the next bit boundary and one cycle before and after it, 24 times: strobe reset first, data one cycle later, never both in one clock edge | EN-TX-07 |
| `test_tx_reset_groups` (TC-EN-26) | N = 8: controlled reset at bit boundaries in every position of a group, strobe then data one initial bit period later at sample resolution, no simultaneous transition, first Null after the restart | EN-TX-06, EN-TX-07, EN-TX-10 |

## 4. Requirement coverage

| Requirement | Test cases |
| --- | --- |
| EN-IF-01 | TC-EN-01, TC-EN-02 |
| EN-IF-02 | TC-EN-10, TC-EN-11 |
| EN-IF-03 | TC-EN-01, TC-EN-04 |
| EN-IF-04 | TC-EN-01 (every configuration) |
| EN-IF-05 | TC-EN-02, TC-EN-18 |
| EN-TX-01 to EN-TX-05 | TC-EN-02 |
| EN-TX-06 | TC-EN-01, TC-EN-04, TC-EN-26 |
| EN-TX-07 | TC-EN-04, TC-EN-26, TC-EN-27 |
| EN-TX-08 | TC-EN-01, TC-EN-03, TC-EN-18, TC-EN-19 |
| EN-TX-09 | TC-EN-03, TC-EN-18 |
| EN-TX-10 | TC-EN-18, TC-EN-26 |
| EN-RX-01 | TC-EN-11, TC-EN-15, TC-EN-20, TC-EN-23 |
| EN-RX-02 | TC-EN-10 |
| EN-RX-03 | TC-EN-11 |
| EN-RX-04 | TC-EN-11, TC-EN-12 |
| EN-RX-05 | TC-EN-13 |
| EN-RX-06 | TC-EN-14, TC-EN-24 |
| EN-RX-07 | TC-EN-12, TC-EN-13, TC-EN-15, TC-EN-21, TC-EN-22, TC-EN-23 |
| EN-RX-08 | TC-EN-14, TC-EN-16, TC-EN-20, TC-EN-21 |
| EN-RX-09 | TC-EN-22 |
| EN-RX-10 | TC-EN-20 |
| EN-LB-01 | TC-EN-17, TC-EN-25 |

## 5. Negative tests

| Checker | Test |
| --- | --- |
| Parity check | TC-EN-12, TC-EN-15, TC-EN-23 |
| ESC error | TC-EN-13 |
| Disconnect timer | TC-EN-14, TC-EN-24 |
| Null detection (three parity bits) | TC-EN-10 |
| Bit transitions per receive group | TC-EN-22 |
| Receive margin (skew beyond the specified separation) | TC-EN-21 |

## 6. Functional coverage

| Coverpoint | Requirements | Bins |
| --- | --- | --- |
| Bits per receive group | EN-RX-09, EN-RX-10 | 0, 1, 2, 3, more than 3 |
| Position of a bit transition in a receive group | EN-RX-01 | every sample position, the pair between two groups |
| Bit boundaries per transmit group | EN-TX-10 | 0, 1, 2 |
| Position of a bit boundary in a transmit group | EN-TX-10 | every sample position |
| Run divider | EN-TX-08 | below the minimum (clamped), minimum, 2 to 254, 255 |
| Receive bit period in receive samples | EN-RX-08 | fastest specified, nominal, 2 Mb/s |

## 7. Mutation checks

Each mutation of the design makes at least one test fail; the run is recorded in the verification report.

| Mutation | Test that fails |
| --- | --- |
| Bit recovery compares the first sample of a group with itself instead of the last sample of the previous group | TC-EN-20, TC-EN-23 |
| Transition count check removed or off by one | TC-EN-22 |
| Bit boundary one sample late | TC-EN-18 |
| Run divider minimum `ceil(N/2)` removed | TC-EN-18 |
| Initial divider from the clock frequency instead of N times the clock frequency | TC-EN-19 |
| `RxLatency_g` not subtracted from the disconnect timer | TC-EN-24 |
| Loopback index wrong for N /= M | TC-EN-25 |
| Second or third bit of a receive cycle not decoded | TC-EN-20 |
| Simultaneous transition counted as a bit | TC-EN-23 |
