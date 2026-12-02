# owr_front_end

Generic front end of OpenWire (FE-1): serialises the transmit sample groups of `owr_core` onto single-ended data and
strobe outputs and deserialises the data and strobe inputs into receive sample groups, in fabric flip-flops at
phase-aligned multiples of `LinkClk`. It contains no vendor primitive; it serves devices whose I/O offers no suitable
serialiser and is the reference of the sample-group interface in simulation.

| Document | Content |
| --- | --- |
| [specification.md](docs/specification.md) | Requirements |
| [architecture.md](docs/architecture.md) | Blocks, ports, clocks, timing |
| [verification_plan.md](docs/verification_plan.md) | Test cases |
| [verification_report.md](docs/verification_report.md) | Results, latencies |

## Tests

```shell
python run.py "*owr_front_end*"
```

| File | Content |
| --- | --- |
| `tb/owr_front_end_tb.vhd`, `tb/owr_front_end_th.vhd` | Testbench of the front end against the sample line model and the Data-Strobe far-end model |
