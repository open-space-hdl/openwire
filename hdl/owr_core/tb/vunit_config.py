# ---------------------------------------------------------------------------------------------------
# Copyright (c) 2026 by Julian Schneider
# Authors: Julian Schneider
# ---------------------------------------------------------------------------------------------------
"""VUnit configurations of the core testbench: the broadcast services of core B (test_no_services) and the reset
values of LinkDisabled, LinkStart and AutoStart of core B (test_reset_values), the sample groups of both cores
(test_group_link: 8 transmit and 8 or 2 receive samples per cycle through the sample line model;
test_group_front_end: 4 and 4 through the generic front end)."""


def configure(lib):
    tb = lib.test_bench("owr_core_tb")
    services = tb.test("test_no_services")
    services.add_config(name="no_services", generics={"TimeCodesB_g": False, "InterruptsB_g": False})
    services.add_config(name="time_codes_only", generics={"TimeCodesB_g": True, "InterruptsB_g": False})
    services.add_config(name="interrupts_only", generics={"TimeCodesB_g": False, "InterruptsB_g": True})
    reset_values = tb.test("test_reset_values")
    reset_values.add_config(name="link_start", generics={"LinkStartB_g": True})
    reset_values.add_config(name="auto_start", generics={"AutoStartB_g": True})
    reset_values.add_config(name="link_disabled", generics={"LinkDisabledB_g": True})
    groups = tb.test("test_group_link")
    groups.add_config(name="groups_8_8", generics={"TxSamples_g": 8, "RxSamples_g": 8})
    groups.add_config(name="groups_8_2", generics={"TxSamples_g": 8, "RxSamples_g": 2})
    tb.test("test_group_front_end").add_config(name="front_end_4_4",
                                               generics={"TxSamples_g": 4, "RxSamples_g": 4, "FrontEnd_g": True})
