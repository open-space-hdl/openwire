# OpenWire Conventions

OpenWire follows the coding conventions of Open Logic and the module development process of the architecture
document. This page lists the rules and the few OpenWire-specific additions.

## VHDL coding

- The [Open Logic coding conventions](../open-logic/doc/Conventions.md) apply in full: port names
  `<Interface>_<Signal>`, generics `_g`, constants `_c`, variables `_v`, types `_t`, FSM types `<Name>Fsm_t` with
  states `_s`, functions in `lowerCamelCase`, four spaces of indentation, no tabs, no trailing whitespace.
- Entities are named `owr_<function>` in full words: a module after its layer (`owr_data_link`), a block after the
  module and its function (`owr_data_link_flow_control`). Short forms are limited to the common `rx`, `tx`, `pkg`,
  `regs` and `cc` (clock crossing, as in Open Logic) and the term `mib` of the standard. All OpenWire sources are
  compiled into the VHDL library `openwire`; Open Logic is compiled into the library `olo`.
- Language: VHDL-2008. `run.py` analyses the synthesis sources (`hdl/*/src`) as strict VHDL-2008, without the
  `-frelaxed` option of GHDL that Open Logic, UVVM and the testbenches need.
- An attribute specification of an entity or an architecture uses a literal value (for example
  `attribute syn_radhardlevel of rtl : architecture is "none";`): VHDL requires a locally static expression there, so
  a constant of the Open Logic attribute packages is not allowed. Attributes of signals use those constants.
- A port of a constrained subtype (for example `natural range 0 to Depth_g`) gets a signal as its actual, not an
  expression such as `to_integer(...)`; an explicit signal of the port's subtype carries the value. QuestaSim with full
  optimisation gave the implicit signal of such an expression the range 0 to 0, which is neither the subtype of the
  port nor that of the expression, and stopped the simulation. Expressions on ports of an unconstrained
  `std_logic_vector` subtype are allowed.
- Entities with non-trivial state use the two-process pattern of Open Logic: all registers in one `TwoProcess_r`
  record, signals `r` and `r_next`, a combinational process starting with `v := r;` and ending with
  `r_next <= v;`, a sequential process with `r <= r_next;` and the reset override at its end.
- Resets are synchronous and high-active. Only state registers are reset. `olo_base_reset_gen` brings the reset
  into each clock domain.
- Every data path between blocks is a valid / ready stream (AXI4-Stream handshake semantics) or a valid-only stream
  of one-cycle events where the receiver is never slower than the source.
- Standard functions (FIFOs, RAMs, crossings, synchronisers, arbiters, pipeline stages) are instantiated from Open
  Logic, never rewritten. FIFOs and crossings use the fault-tolerant `olo_ft_*` entities.
- State machines have a `when others` branch that returns to a defined recovery state; the reset leads to that state
  from any state.
- Every line that implements an ECSS requirement is traceable through the module specification; comments name the
  clause where it helps the reader (for example `-- ECSS 5.5.7.6b`).
- File header: copyright line and authors, then a 1 to 2 sentence description that links to the module
  documentation. Never write "all rights reserved".
- Never use em-dashes in code, comments or documentation. Use UTF-8 only.
- VSG 3.27 with the Open Logic configuration in `lint/config` must report no errors and no warnings:
  `vsg -c lint/config/vsg_config.yml -f <file>`. Safe automatic fixes:
  `vsg -c lint/config/vsg_config.yml --fix --fix_only lint/config/fix_only_config.yml -f <file>`.
- The design must be synthesizable in a technology-independent way: `python lint/synth_check.py` elaborates
  `owr_core` with the synthesis of GHDL (after `python run.py --compile`) and fails on errors and inferred latches.
  `to_01` and other simulation-only functions are not used in RTL.
- Traceability: every requirement of a specification is verified by at least one test case of the verification plan,
  every ECSS clause of the traceability matrix (architecture section 10) by the test cases of its requirements, and
  every test case of a plan is run by a testbench. `python tools/compliance.py` writes the
  [compliance matrix](compliance.md); `python tools/compliance.py --check` fails on a gap.

## Module development process

Every module goes through the seven phases of the architecture document (section 9):

| Phase | Output |
| --- | --- |
| A Requirements | `hdl/<module>/docs/specification.md`: requirements with IDs, each tracing to ECSS clauses |
| B Architecture | `hdl/<module>/docs/architecture.md`: blocks, ports, state machines, data formats |
| C Verification plan | `hdl/<module>/docs/verification_plan.md`: test cases with IDs, requirement coverage |
| D RTL | `hdl/<module>/src/*.vhd` |
| E Testbenches | `hdl/<module>/tb/<entity>_th.vhd` (harness) and `<entity>_tb.vhd` (VUnit runner) |
| F Verification | Regression green, `hdl/<module>/docs/verification_report.md` |
| G Integration | Tests at the next level that cross every seam the module touches |

A module is one layer or one group of blocks of the architecture (section 7). Every block keeps its own entity and
its own unit testbench. `hdl/<module>/README.md` links the four documents and explains how to run the tests.

## Diagrams

- Every architecture document has a block diagram; state machines and data formats have one where text alone is
  hard to follow.
- Diagrams are draw.io drawings stored as editable SVG with the drawing embedded (`<name>.drawio.svg`) in the `img/`
  folder next to the document. The SVG is the source: open it in draw.io to change it. It is exported with the light
  theme on an opaque white background, so that it reads in both colour schemes of the documentation site.
- Blocks: light blue for OpenWire logic, white with a blue outline for an OpenWire entity instantiated as a whole,
  light grey for an Open Logic entity, drawn inside the block that instantiates it. A dashed outline groups the
  blocks of one entity instance. The title carries the building block ID of the architecture (`DL-5 Transmit
  scheduler`), the entity follows in grey.
- Connections: thick lines for streams and buses, thin lines for single signals or signal groups. Every line is
  horizontal or vertical; a dot marks a branch. A dashed vertical line separates two clock domains; a block on it is
  a crossing. Ports cross the frame of the entity: user side on the left, line side on the right.
- A diagram is at most about 1000 px wide, so that its text stays readable in the content column, and its alt text
  names the blocks it shows.

## Verification

- VUnit runs every test (`run.py`); UVVM supplies VVCs, BFMs, checks, randomisation and functional coverage.
- `run.py` gives every GHDL simulation its own copy of the option `ghdl.sim_flags` and stops when a GHDL command does
  not carry exactly the generics of its configuration: VUnit 5.0.0.dev7 appends the generics of a test to that list in
  place, and a configuration added after the option was set shares the list with the configuration it was copied
  from.
- The harness (`_th`) contains clocks, reset, the DUT and the VVCs, the testbench (`_tb`) contains one
  `if run("<test id>") then` block per test case of the verification plan. The test IDs of the plan and the names
  in `run(...)` are identical.
- A test passes only when UVVM reports no unexpected alerts and every expected alert occurred
  (`owr_tb_pkg.owrTestEnd`).
- Tests observe ports and management interfaces only, never internal signals.
- Packets longer than the 16 KiB of one AXI4-Stream VVC command come from the generator of `owr_tb_axis_master` and
  go into the checker of `owr_tb_axis_slave` (`owr_tb_pkg.OwrLongTx` and `OwrLongRx`), with every byte checked.
- GHDL is the default simulator and the evidence of every pull request. QuestaSim (`python run.py --questa`) runs the
  complete regression of a release whose sources or testbenches changed: with code coverage (`--coverage`,
  [coverage.md](coverage.md)) when the sources changed, which is the functional evidence and the code coverage in one
  run, and without it when only the testbenches changed. Every test passes in GHDL and in QuestaSim. The coverage
  options reduce the optimisation of the simulator; a failure that only a fully optimised simulation shows is
  investigated with a run without them.
- QuestaSim runs at the time resolution of GHDL, 1 fs (`run.py` passes `-t fs` to vsim): sample periods of a clock
  period divided by the samples per cycle have fractions of a picosecond.
- The front-end adapters run in the simulators of their vendors with the primitive models: `owr_front_end_versal` in
  the AMD Vivado simulator (`tools/run_xsim.py`), `owr_front_end_polarfire` in QuestaSim with the PolarFire library
  (`tools/run_polarfire.py`).
- A side effect is never obtained by calling an impure function and discarding its result: QuestaSim may remove such
  a call. Protected types offer a procedure for it (for example `txDrop` of the far-end model).
- The far end of a link is the behavioural Data-Strobe model of `tb/` (character encoder and decoder in continuous
  time) or a second port; tests never rely on the receiver of the port under test to check its own transmitter.
- Negative tests inject the fault from the bench (parity error, ESC error, disconnect, credit violation, double error
  through the `ErrInj` ports, ...) and expect the alert with `increment_expected_alerts` or the status in the MIB.

## Git

- `develop` holds the integrated state and `main` the released state. Every change is developed on a branch
  `feature/<topic>` or `bugfix/<topic>` from `develop` and merges into `develop` through a pull request with a merge
  commit once its CI is green.
- A release is a branch `release/x.y.z` from `develop`. The complete regression runs on its head: GHDL in the CI of
  the pull request, QuestaSim as described above, the benches of the front-end adapters and the synthesis checks;
  afterwards only documents change (code coverage, run records, change log). The branch merges into `main` through a
  pull request, the merge is tagged `vX.Y.Z`, and `main` is merged back into `develop`. A fix of a release is a branch
  `hotfix/x.y.z` from `main` with the same evidence.
- Commit messages: imperative subject line, body explains what and why.
