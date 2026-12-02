# owr_front_end_versal

Front-end adapter of OpenWire for AMD Versal adaptive SoCs (FE-2): drives and receives the LVDS data and strobe
signals through the double data rate registers of the I/O logic (ODDRE1, IDDRE1), two samples per `LinkClk` cycle in
each direction. The adapter uses production primitives that are instantiated in RTL; it needs no IP generation. The
same primitives exist in UltraScale and UltraScale+ devices. The module is a target module: it is not part of
`owr_core` and not in `component_list.txt`. Reference board: VCK190.

| Document | Content |
| --- | --- |
| [specification.md](docs/specification.md) | Requirements, behaviour of the I/O logic |
| [architecture.md](docs/architecture.md) | Primitives, sample order, clocks |
| [verification_plan.md](docs/verification_plan.md) | Test cases in the AMD Vivado simulator |

## Tests

```shell
python tools/run_xsim.py
```

The script compiles Open Logic, OpenWire, the adapter and its benches with the AMD Vivado simulator (unisim library)
and runs the benches. The Vivado installation is taken from `VIVADO_PATH`.
