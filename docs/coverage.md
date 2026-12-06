# OpenWire: Code Coverage

## 1. Method

The code coverage of the OpenWire sources is measured with QuestaSim (Questa Pro Microchip Edition 2024.3) over the
complete regression of `run.py`, the same test set that GHDL runs in CI, at the time resolution of GHDL (1 fs):

```shell
python run.py --questa --coverage -p 1
```

A release whose sources changed runs the regression in QuestaSim once, with code coverage: this run is the QuestaSim
evidence of the release and its code coverage ([conventions.md](conventions.md)). The coverage options reduce the
optimisation of the simulator; a failure that only a fully optimised simulation shows is investigated with a run
without them (`python run.py --questa -p 1`).

The sources of `hdl/<module>/src` of the modules in `component_list.txt` are compiled with `+cover=sbcef`: statements,
branches, conditions, expressions (focused expression coverage) and state machines. Open Logic, UVVM and the testbenches
are not instrumented; Open Logic is verified by its own regression. The front-end adapters `owr_front_end_versal` and
`owr_front_end_polarfire` instantiate primitives of their device families and run in the simulators of their vendors
with the primitive models (`tools/run_xsim.py`, `tools/run_polarfire.py`), without code coverage; their verification
reports record these runs. `run.py` merges the coverage of all tests into `coverage/coverage.ucdb` and writes the
reports `coverage/coverage_report.txt` (details per instance) and `coverage/coverage_byfile.txt`; a design unit is
covered when any of its instances in any test covers it.

Closure rules:

- Statements, branches, state machine states and transitions: every item is covered by a test or listed with its
  justification in section 4.
- Conditions and expressions: reported, not a closure criterion. Focused expression coverage requires every input
  term to change the result while the other terms do not mask it; many combinations cannot occur by construction (for
  example an EDAC flag of a FIFO is only defined together with its valid signal) or need two independent events in
  the same clock cycle. Their misses were reviewed for untested behaviour (section 3).
- `-- coverage off` / `-- coverage on` are used for one kind of code only: the `when others` branch of a state machine
  whose enumerated state type lists every state. The branch is the recovery path of an illegal state (architecture
  D8) and cannot be reached in simulation.

## 2. Result

Run of release 0.2.0 on 2026-12-06 with Open Logic 4.8.0-ft.2 at a time resolution of 1 fs: 283 tests, all passed,
0 skipped, 38 minutes in one simulator process. Numbers are covered/total bins per file; bold marks a metric with
misses.

| File | Statements | Branches | FSM States | FSM Transitions | Conditions | Expressions |
| --- | --- | --- | --- | --- | --- | --- |
| `owr_core/src/owr_core.vhd` | 14/14 | 2/2 |  |  |  |  |
| `owr_data_link/src/owr_data_link.vhd` | 17/17 | 17/17 | 2/2 | 2/2 | **4/6** | **12/14** |
| `owr_data_link/src/owr_data_link_flow_control.vhd` | 27/27 | 25/25 |  |  | 11/11 | 6/6 |
| `owr_data_link/src/owr_data_link_recovery.vhd` | 25/25 | 22/22 | 3/3 | **4/5** | 2/2 |  |
| `owr_data_link/src/owr_data_link_rx.vhd` | **38/39** | **21/22** |  |  | **8/10** | 6/6 |
| `owr_data_link/src/owr_data_link_state_machine.vhd` | 48/48 | 50/50 | 6/6 | 10/10 | **28/31** | 12/12 |
| `owr_data_link/src/owr_data_link_tx.vhd` | 54/54 | 39/39 |  |  | **7/8** | 4/4 |
| `owr_encoding/src/owr_encoding.vhd` | 4/4 | 4/4 |  |  |  |  |
| `owr_encoding/src/owr_encoding_rx.vhd` | 116/116 | **55/56** |  |  | **8/9** | 2/2 |
| `owr_encoding/src/owr_encoding_tx.vhd` | **122/123** | **46/47** |  |  | 14/14 | 2/2 |
| `owr_front_end/src/owr_front_end.vhd` | 22/22 | 17/17 |  |  |  | **1/2** |
| `owr_front_end/src/owr_front_end_pkg.vhd` | **0/3** | **0/3** |  |  |  |  |
| `owr_mib/src/owr_mib.vhd` | 20/20 | 2/2 |  |  |  | **5/6** |
| `owr_mib/src/owr_mib_bridge.vhd` | 25/25 | 14/14 |  |  | 4/4 | **23/28** |
| `owr_mib/src/owr_mib_regs.vhd` | 183/183 | 84/84 |  |  | **6/8** | 2/2 |
| `owr_network/src/owr_network.vhd` | 23/23 |  |  |  |  | 2/2 |
| `owr_network/src/owr_network_broadcast.vhd` | 70/70 | 36/36 |  |  | 14/14 | **30/38** |
| `owr_network/src/owr_network_interrupt.vhd` | 75/75 | 43/43 |  |  | 6/6 |  |
| `owr_network/src/owr_network_time_code.vhd` | 26/26 | 13/13 |  |  |  |  |
| `owr_pkg/src/owr_cc_pulse.vhd` | 19/19 | 8/8 |  |  |  |  |
| `owr_pkg/src/owr_pkg.vhd` | 9/9 |  |  |  |  | 2/2 |
| Total | 937/942 (99.5 %) | 498/504 (98.8 %) | 11/11 (100.0 %) | 16/17 (94.1 %) | 112/123 (91.1 %) | 109/126 (86.5 %) |

The receive phase of `owr_encoding_rx` (parity, flag, data or control bits) advances in a procedure that decodes up to
three bits per cycle. QuestaSim does not extract it as a state machine; its phases are the branches of the case
statement in that procedure and are covered as branches.

## 3. Gaps found and closed

The first run (98.8 % of the statements, 98.7 % of the branches, 86.4 % of the state machine transitions) showed
behaviour that the requirements ask for but no test exercised, and the review of the condition misses found one
design defect. The tests below close these gaps.

| Gap | Test |
| --- | --- |
| Transmitter: Transmit Enable asserted again before the end of the controlled reset (condition miss in `owr_encoding_tx`). The transmitter stayed inactive with data or strobe at '1' until Transmit Enable was de-asserted again. Design fix: the controlled reset continues while the transmitter is inactive, the restart follows at a bit boundary at least one bit period after the last reset edge (EN-TX-07). The core was not affected: the link state machine keeps Transmit Enable low for at least 19.2 us | TC-EN-04 (extended: restart with data and strobe at "01", "10" and "11") |
| Link error recovery: a new error in Run while the recovery still discards the remainder of a packet (transition Recovery to Starting) | TC-DL-32 (new) |
| Interrupt timers with the tick setting 0 (one tick per cycle); acknowledgement delay of every identifier | TC-NI-09 (extended) |
| MIB: ECC_INJECT written without SINGLE and DOUBLE | TC-MG-08 (extended) |
| Register bridge: request FIFO without room, new accesses held (MG-BR-01); reachable only with a management clock several times faster than `LinkClk` (expression miss in `owr_mib_bridge`) | TC-MG-09 (new configuration `mgmt_very_fast`, 500 MHz) |

The remaining condition and expression misses fall into three groups, none of them behaviour without a test:

- Coincidences of independent events in one clock cycle: a double error on the receive FIFO while the user is not
  ready, a double error on an end of packet marker during the discard of a packet, an EEP of a recovery while the
  write register of the receive handler is occupied; a disconnect in the cycle of a receive group with more bit
  transitions than the receiver decodes (`owr_encoding_rx.vhd` line 331), which cannot occur, because a disconnect is
  detected only in a cycle without a transition.
- The order of the two start flags of the generic front end (`owr_front_end.vhd` line 250): the transmit path takes
  its first group before the receive path, behind its synchroniser and clock crossing, delivers its first, so the
  ready flag never waits for the transmit path alone.
- Terms that are masked by construction: the EDAC flags of a FIFO are defined only together with its valid and ready
  signals (`owr_data_link.vhd`, `owr_network_broadcast.vhd`, `owr_mib_bridge.vhd`); a grant of the request arbiter while
  the request FIFO is full; a read request or a double error in the register request FIFO while the request FIFO has no
  room.
- An FCT, N-Char or broadcast code received in Started (`owr_data_link_state_machine.vhd` line 166): Started is entered
  with gotNull either not yet asserted (then no character is decoded) or asserted (then the port moves to Connecting two
  cycles later, after its first Null). The exit to ErrorReset is implemented as ECSS 5.5.7.5 specifies; the same terms
  in Ready and Connecting are covered.

## 4. Remaining misses

Two statements, three branches and one state machine transition of the design remain uncovered, and the three
statements and branches of a package function are reported as not executed. None of them is behaviour that a
requirement asks for:

| Location | Item not covered | Justification |
| --- | --- | --- |
| `owr_data_link/src/owr_data_link_rx.vhd:111`, statement 112 | Branch: N-Char lost because the write register to the receive FIFO is occupied (EVENTS.RX_OVERFLOW) | Defensive. The flow control (DL-4) gives credit only for free places of the receive FIFO, so the FIFO always accepts the word, and received N-Chars are at least four bits apart, while the write register empties in one cycle. |
| `owr_data_link/src/owr_data_link_recovery.vhd:138` | Transition Starting to Normal | Reset input asserted in the one-cycle state Starting. The return to Normal is covered from Recovery, at the end of the recovery actions and by the port reset (TC-DL-06). |
| `owr_encoding/src/owr_encoding_tx.vhd:309`, statement 310 | Branch: no bit boundary left beyond the group, the sample counter of the next group set to 0 | Defensive, keeps the difference in the range of the counter. The bit boundaries of a group always reach beyond it: at most `min(TxSamples_g, 3)` boundaries per group, of which only the start advances by one sample and every other by at least `ceil(TxSamples_g / 2)` samples (`RunDivMin_c`; `InitDiv_g` is at least as long, by assertion), so the position after the last boundary is at least `TxSamples_g`. |
| `owr_encoding/src/owr_encoding_rx.vhd:296` | Branch: the transition count of a receive group not incremented (all conditions false) | Saturation of the count at `Bits_c + 1`, reached with five or more transitions in one receive group. The receiver only distinguishes up to `Bits_c` transitions from more (line 331, a receive error); TC-EN-22 covers more with four transitions in a group, and further transitions leave the count at `Bits_c + 1` and the result unchanged. The saturation keeps the variable in its range. |
| `owr_front_end/src/owr_front_end_pkg.vhd:33` to `38` | Statements and branches: body of `frontEndRxLatency` | The function is called only with a generic as argument (`owr_front_end_tb`, `owr_core_tb_node`); QuestaSim evaluates such a call when it optimises the design, without executing the body as statements. TC-FE-02 compares the result with the measured receive latency for 2 to 10 receive samples per cycle, which covers each of the three return values. |

## 5. Reproduction

```shell
python run.py --questa --coverage -p 1
vcover report -byfile -details -zeros -code sbf coverage/coverage.ucdb
```

The second command lists the statements, branches and state machine items that are not covered, per file.
