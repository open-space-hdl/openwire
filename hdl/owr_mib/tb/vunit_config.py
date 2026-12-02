# ---------------------------------------------------------------------------------------------------
# Copyright (c) 2026 by Julian Schneider
# Authors: Julian Schneider
# ---------------------------------------------------------------------------------------------------
"""VUnit configurations of the MIB testbench: the register bridge with a fast, a slow and a very fast management
clock, and FRONT_END with one and with several samples per cycle."""


def configure(lib):
    tb = lib.test_bench("owr_mib_tb")
    test = tb.test("test_read_after_write")
    # MgmtClk 166.7 MHz (faster than LinkClk), 25 MHz (slower than LinkClk) and 500 MHz (back-to-back writes fill
    # the request FIFO)
    test.add_config(name="mgmt_fast", generics={"MgmtHalfPs_g": 3000})
    test.add_config(name="mgmt_slow", generics={"MgmtHalfPs_g": 20000})
    test.add_config(name="mgmt_very_fast", generics={"MgmtHalfPs_g": 1000})
    front_end = tb.test("test_front_end")
    front_end.add_config(name="samples_1_1", generics={"TxSamples_g": 1, "RxSamples_g": 1})
    front_end.add_config(name="samples_8_2", generics={"TxSamples_g": 8, "RxSamples_g": 2})
