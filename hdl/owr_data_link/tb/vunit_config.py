# ---------------------------------------------------------------------------------------------------
# Copyright (c) 2026 by Julian Schneider
# Authors: Julian Schneider
# ---------------------------------------------------------------------------------------------------
"""VUnit configurations of the Data Link layer testbench: the minimum FIFO depths (transmit 2, receive 16) for
test_small_fifos, and Encoding layers with eight samples per cycle for test_char_rate."""


def configure(lib):
    tb = lib.test_bench("owr_data_link_tb")
    tb.test("test_small_fifos").add_config(name="fifos_min", generics={"TxFifoDepth_g": 2, "RxFifoDepth_g": 16})
    tb.test("test_char_rate").add_config(name="groups_8_8", generics={"TxSamples_g": 8, "RxSamples_g": 8})
