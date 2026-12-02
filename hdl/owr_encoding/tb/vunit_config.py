# ---------------------------------------------------------------------------------------------------
# Copyright (c) 2026 by Julian Schneider
# Authors: Julian Schneider
# ---------------------------------------------------------------------------------------------------
"""VUnit configurations of the Encoding layer testbench: the receive tests with 2, 3 and 4 synchroniser stages, and
the tests with groups of samples (N transmit, M receive samples per cycle)."""

RX_TESTS = ("test_null_detection", "test_rx_characters", "test_rx_parity", "test_rx_esc_error", "test_rx_disconnect",
            "test_rx_simultaneous", "test_rx_rates", "test_loopback")

# Configurations with the full set of tests and the smoke configurations of every other value of the generics
FULL = ((2, 2), (8, 8), (10, 10))
SMOKE = ((3, 3), (4, 4), (5, 5), (6, 6), (7, 7), (9, 9))
ASYM = ((8, 2), (10, 2), (1, 8), (8, 1))

# Tests of the full configurations (test_tx_reset and test_tx_rates check timing in clock cycles: one sample only)
FULL_TESTS = ("test_first_null", "test_tx_characters") + RX_TESTS + (
    "test_tx_group_rates", "test_rx_group_rates", "test_rx_skew_jitter", "test_rx_simultaneous_groups",
    "test_disconnect_groups", "test_loopback_groups", "test_tx_reset_groups")
SMOKE_TESTS = ("test_tx_characters", "test_tx_group_rates", "test_rx_characters", "test_rx_group_rates")
ASYM_TESTS = {
    (8, 2): ("test_first_null", "test_tx_characters", "test_rx_characters", "test_rx_rates", "test_loopback",
             "test_tx_group_rates", "test_rx_group_rates", "test_loopback_groups", "test_tx_reset_groups"),
    (10, 2): ("test_tx_characters", "test_rx_characters", "test_rx_group_rates", "test_loopback_groups"),
    (1, 8): ("test_tx_characters", "test_rx_characters", "test_rx_group_rates", "test_loopback",
             "test_loopback_groups", "test_rx_overrun"),
    (8, 1): ("test_tx_characters", "test_rx_characters", "test_rx_group_rates", "test_loopback_groups"),
}


def name(n, m, delay=0):
    return f"n{n}m{m}" + (f"_delay{delay}" if delay else "")


def generics(n, m, delay=0):
    return {"TxSamples_g": n, "RxSamples_g": m, "RxDelay_g": delay}


def configure(lib):
    tb = lib.test_bench("owr_encoding_tb")
    configs = {}  # test name -> list of (config name, generics)

    def add(test, cfg_name, gens):
        configs.setdefault(test, []).append((cfg_name, gens))

    for test in RX_TESTS:
        for stages in (2, 3, 4):
            add(test, f"sync_{stages}", {"SyncStages_g": stages})
    # Tests with one sample per cycle in the default configuration
    for test in ("test_first_null", "test_tx_characters", "test_tx_group_rates", "test_rx_group_rates",
                 "test_rx_skew_jitter", "test_rx_simultaneous_groups",
                 "test_disconnect_groups", "test_loopback_groups", "test_tx_reset_groups", "test_init_rate_groups"):
        add(test, "n1m1", generics(1, 1))
    for n, m in FULL:
        for test in FULL_TESTS:
            add(test, name(n, m), generics(n, m))
    for n, m in SMOKE:
        for test in SMOKE_TESTS:
            add(test, name(n, m), generics(n, m))
    for (n, m), tests in ASYM_TESTS.items():
        for test in tests:
            add(test, name(n, m), generics(n, m))
    # Initial rate from N times the clock frequency for every value of TxSamples_g
    for n in range(2, 11):
        add("test_init_rate_groups", name(n, n), generics(n, n))
    # More than three transitions in one group: only with more than three receive samples
    for n, m in ((8, 8), (10, 10), (4, 4)):
        add("test_rx_overrun", name(n, m), generics(n, m))
    # Reset input at a bit boundary with data and strobe at '1'
    add("test_tx_reset_input", "n1m1", generics(1, 1))
    add("test_tx_reset_input", name(8, 8), generics(8, 8))
    # Disconnect time with the largest receive latency of the front end (RxLatency_g = 15)
    add("test_disconnect_groups", name(8, 8, 14), generics(8, 8, 14))
    add("test_disconnect_groups", name(1, 1, 14), generics(1, 1, 14))

    for test, cfgs in configs.items():
        for cfg_name, gens in cfgs:
            tb.test(test).add_config(name=cfg_name, generics=gens)
