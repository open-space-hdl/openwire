---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Testbench of the generic front end (FE-1): order, latency and continuity of the transmit samples on
-- the line and of the receive samples in the groups, and the reset.
--
-- Documentation: hdl/owr_front_end/docs/verification_plan.md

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
    use work.owr_front_end_pkg.all;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_front_end_tb is
    generic (
        runner_cfg  : string;
        TxSamples_g : positive range 2 to 10 := 4;
        RxSamples_g : positive range 2 to 10 := 4
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture sim of owr_front_end_tb is

    signal Clk        : std_logic;
    signal Rst        : std_logic := '1';
    signal Start      : std_logic := '0';
    signal Stat_Ready : std_logic;
    signal TxEarly    : natural;
    signal TxLatency  : integer;
    signal TxChecked  : natural;
    signal TxErrors   : natural;
    signal RxLatency  : integer;
    signal RxChecked  : natural;
    signal RxErrors   : natural;
    signal LineD      : std_logic;
    signal LineS      : std_logic;
    signal GroupNz    : std_logic;

begin

    test_runner_watchdog(runner, 10 ms);

    p_main : process is
        variable TxLat_v : integer;
        variable RxLat_v : integer;

        procedure startStreams is
        begin
            wait until rising_edge(Clk);
            Start <= '1';
            wait until rising_edge(Clk);
            Start <= '0';
        end procedure;

        -- Runs both streams for the given number of cycles and checks them
        procedure runStreams (
            cycles : natural;
            msg    : string) is
        begin
            startStreams;

            for c in 1 to cycles loop
                wait until rising_edge(Clk);
            end loop;

            check_value(TxLatency >= 0, error, msg & ": transmit marker on the line");
            check_value(TxEarly, 0, error, msg & ": line '0' before the first group");
            check_value(TxChecked >= (cycles - 40) * TxSamples_g, error, msg & ": transmit samples checked (" &
                        to_string(TxChecked) & ")");
            check_value(TxErrors, 0, error, msg & ": transmit samples on the line in order, without gap");
            check_value(RxLatency >= 0, error, msg & ": receive marker in a group");
            check_value(RxChecked >= cycles - 40, error, msg & ": receive groups checked (" & to_string(RxChecked) &
                        ")");
            check_value(RxErrors, 0, error, msg & ": receive samples in the groups in order, without gap");
            check_value(Stat_Ready, '1', error, msg & ": ready");
        end procedure;

    -- Comment for the style checker: procedures above, statements below
    begin
        test_runner_setup(runner, runner_cfg);
        disable_log_msg(ID_POS_ACK);

        while test_suite loop

            Rst <= '1';
            wait for 100 ns;
            wait until rising_edge(Clk);
            Rst <= '0';
            -- The groups are zero until the first stream starts: the line stays '0' from the reset to the ready flag
            wait until LineD /= '0' or LineS /= '0' or Stat_Ready = '1' for 2 us;
            check_value(Stat_Ready, '1', error, "ready after reset");
            check_value(LineD = '0' and LineS = '0', error, "data and strobe '0' from the reset to the ready flag");

            if run("test_tx_order") then
                -- TC-FE-01
                check_value(LineD = '0' and LineS = '0', error, "data and strobe '0' before the first group");
                runStreams(2000, "transmit order");
                log(ID_SEQUENCER, "transmit latency " & to_string(TxLatency) & " samples");

            elsif run("test_rx_groups") then
                -- TC-FE-02
                runStreams(2000, "receive order");
                -- A line edge in receive sample i reaches the core RxLatency - M + 1 to RxLatency sample periods after
                -- the sample, against 0 to M for a direct asynchronous input: (RxLatency - M + 1) / M cycles more
                log(ID_SEQUENCER, "receive latency " & to_string(RxLatency) & " samples");
                check_value((RxLatency - RxSamples_g + 1) / RxSamples_g, frontEndRxLatency(RxSamples_g), error,
                            "receive latency in whole LinkClk cycles (owr_front_end_pkg.frontEndRxLatency)");

            elsif run("test_continuity") then
                -- TC-FE-03
                runStreams(20000, "continuity");

            elsif run("test_reset") then
                -- TC-FE-04
                runStreams(1000, "before the reset");
                TxLat_v := TxLatency;
                RxLat_v := RxLatency;
                wait until rising_edge(Clk);
                Rst     <= '1';

                for c in 1 to 20 loop
                    wait until rising_edge(Clk);
                end loop;

                check_value(Stat_Ready, '0', error, "not ready during the reset");
                check_value(LineD = '0' and LineS = '0', error, "data and strobe '0' during the reset");
                check_value(GroupNz, '0', error, "receive group zero during the reset");
                Rst <= '0';
                await_value(Stat_Ready, '1', 0 ns, 2 us, error, "ready after the reset");
                runStreams(1000, "after the reset");
                check_value(TxLatency, TxLat_v, error, "transmit latency after the reset");
                check_value(RxLatency, RxLat_v, error, "receive latency after the reset");
            end if;

        end loop;

        owrTestEnd(runner);
    end process;

    i_th : entity work.owr_front_end_th
        generic map (
            TxSamples_g => TxSamples_g,
            RxSamples_g => RxSamples_g
        )
        port map (
            Clk        => Clk,
            Rst        => Rst,
            Start      => Start,
            Stat_Ready => Stat_Ready,
            TxEarly    => TxEarly,
            TxLatency  => TxLatency,
            TxChecked  => TxChecked,
            TxErrors   => TxErrors,
            RxLatency  => RxLatency,
            RxChecked  => RxChecked,
            RxErrors   => RxErrors,
            LineD      => LineD,
            LineS      => LineS,
            GroupNz    => GroupNz
        );

end architecture;
