---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Testbench of the PolarFire front-end adapter (FE-3) with the PolarFire simulation library: sample
-- order and latency at the pins and in the groups, start, continuity, reset and restarts.
--
-- Documentation: hdl/owr_front_end_polarfire/docs/verification_plan.md

---------------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;

library uvvm_util;
    context uvvm_util.uvvm_util_context;

library vunit_lib;
    context vunit_lib.vunit_context;

library work;
    use work.owr_tb_pkg.all;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_front_end_polarfire_tb is
    generic (
        runner_cfg : string
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture sim of owr_front_end_polarfire_tb is

    -- Receive latency in LinkClk cycles beyond a direct asynchronous input (RxLatency_g of the core) with two receive
    -- samples: (L - 1) / 2 for a latency of L receive samples
    constant RxLatencyCycles_c : natural := 1;

    signal LinkClk      : std_logic;
    signal Rst          : std_logic := '1';
    signal Start        : std_logic := '0';
    signal Stat_Ready   : std_logic;
    signal TxEarly      : natural;
    signal TxLatency    : time;
    signal TxChecked    : natural;
    signal TxErrors     : natural;
    signal TxPairErrors : natural;
    signal RxLatency    : integer;
    signal RxChecked    : natural;
    signal RxErrors     : natural;
    signal LineD        : std_logic;
    signal LineS        : std_logic;
    signal GroupNz      : std_logic;

begin

    test_runner_watchdog(runner, 20 ms);

    p_main : process is
        variable TxLat_v : time;
        variable RxLat_v : integer;

        -- LinkClk edges are not on the 0.1 ns grid of the UVVM log; a log message waits for the next grid point
        procedure logStep (
            msg : string) is
        begin
            if now mod 100 ps /= 0 ps then
                wait for 100 ps - now mod 100 ps;
            end if;
            log(ID_SEQUENCER, msg);
        end procedure;

        procedure startStreams is
        begin
            wait until rising_edge(LinkClk);
            Start <= '1';
            wait until rising_edge(LinkClk);
            Start <= '0';
        end procedure;

        -- Runs both streams for the given number of cycles and checks them
        procedure runStreams (
            cycles : natural;
            msg    : string) is
        begin
            startStreams;

            for c in 1 to cycles loop
                wait until rising_edge(LinkClk);
            end loop;

            check_value(TxLatency >= 0 ns, error, msg & ": transmit marker on the pins");
            check_value(TxEarly, 0, error, msg & ": pins '0' before the marker");
            check_value(TxChecked >= (cycles - 40) * 8, error, msg & ": transmit samples checked (" &
                        to_string(TxChecked) & ")");
            check_value(TxErrors, 0, error, msg & ": transmit samples at the pins in order, without gap");
            check_value(TxPairErrors, 0, error, msg & ": LVDS outputs complementary");
            check_value(RxLatency >= 0, error, msg & ": receive marker in a group");
            check_value(RxChecked >= cycles - 40, error, msg & ": receive groups checked (" & to_string(RxChecked) &
                        ")");
            check_value(RxErrors, 0, error, msg & ": receive samples in the groups in order, without gap");
            check_value(Stat_Ready, '1', error, msg & ": ready");
        end procedure;

        -- Reset release: the pins stay '0' until the ready flag (the groups are zero until the first stream)
        procedure releaseReset (
            msg : string) is
        begin
            Rst <= '0';
            wait until LineD /= '0' or LineS /= '0' or Stat_Ready = '1' for 100 us;
            check_value(Stat_Ready, '1', error, msg & ": ready after the reset");
            check_value(LineD = '0' and LineS = '0', error, msg & ": data and strobe '0' up to the ready flag");
            logStep(msg & ": ready");
        end procedure;

    -- Comment for the style checker: procedures above, statements below
    begin
        test_runner_setup(runner, runner_cfg);
        disable_log_msg(ID_POS_ACK);

        while test_suite loop

            Rst <= '1';
            wait for 2 us;
            releaseReset("start");

            if run("test_order") then
                -- TC-FP-01
                runStreams(2000, "order");
                logStep("transmit latency " & to_string(TxLatency, ps) & ", receive latency " & to_string(RxLatency) &
                        " samples");
                check_value((RxLatency - 1) / 2, RxLatencyCycles_c, error,
                            "receive latency in whole LinkClk cycles beyond a direct input (RxLatency_g)");

            elsif run("test_start_restart") then
                -- TC-FP-02
                runStreams(20000, "continuity");
                TxLat_v := TxLatency;
                RxLat_v := RxLatency;
                -- Reset in the middle of traffic
                wait until rising_edge(LinkClk);
                Rst <= '1';
                wait for 200 ns;
                check_value(Stat_Ready, '0', error, "not ready during the reset");
                check_value(LineD = '0' and LineS = '0', error, "data and strobe '0' during the reset");
                wait for 2 us;
                check_value(LineD = '0' and LineS = '0', error, "data and strobe '0' during the reset");
                releaseReset("restart");
                runStreams(2000, "after the restart");
                check_value(TxLatency, TxLat_v, error, "transmit latency after the restart");
                check_value(RxLatency, RxLat_v, error, "receive latency after the restart");

            elsif run("test_latency_restarts") then
                -- TC-FP-03
                runStreams(500, "first start");
                TxLat_v := TxLatency;
                RxLat_v := RxLatency;

                for i in 1 to 10 loop
                    Rst <= '1';
                    wait for 1 us + i * 137 ns;
                    releaseReset("restart " & to_string(i));
                    runStreams(500, "restart " & to_string(i));
                    check_value(TxLatency, TxLat_v, error, "transmit latency after restart " & to_string(i));
                    check_value(RxLatency, RxLat_v, error, "receive latency after restart " & to_string(i));
                end loop;

            end if;

        end loop;

        if now mod 100 ps /= 0 ps then
            wait for 100 ps - now mod 100 ps;
        end if;
        owrTestEnd(runner);
    end process;

    i_th : entity work.owr_front_end_polarfire_th
        port map (
            Rst          => Rst,
            Start        => Start,
            LinkClk      => LinkClk,
            Stat_Ready   => Stat_Ready,
            TxEarly      => TxEarly,
            TxLatency    => TxLatency,
            TxChecked    => TxChecked,
            TxErrors     => TxErrors,
            TxPairErrors => TxPairErrors,
            RxLatency    => RxLatency,
            RxChecked    => RxChecked,
            RxErrors     => RxErrors,
            LineD        => LineD,
            LineS        => LineS,
            GroupNz      => GroupNz
        );

end architecture;
