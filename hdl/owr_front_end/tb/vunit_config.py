# ---------------------------------------------------------------------------------------------------
# Copyright (c) 2026 by Julian Schneider
# Authors: Julian Schneider
# ---------------------------------------------------------------------------------------------------
"""VUnit configurations of the generic front end testbench: every value of the samples per cycle 2 to 10 (the same
number in both directions) and two configurations with different numbers."""

CONFIGS = [(n, n) for n in range(2, 11)] + [(8, 2), (2, 8)]


def configure(lib):
    tb = lib.test_bench("owr_front_end_tb")
    for n, m in CONFIGS:
        tb.add_config(name=f"n{n}m{m}", generics={"TxSamples_g": n, "RxSamples_g": m})
