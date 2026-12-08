---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Testbench of the Versal front-end adapter (FE-2) in the AMD Vivado simulator with the unisim models:
-- a pseudo-random transmit stream of two samples per LinkClk cycle checked at the LVDS pins in the
-- middle of every sample period, a pseudo-random receive stream checked in the receive groups, and
-- the outputs during a reset. The run ends with "Simulation done"; every failed check reports "FAIL".
--
-- Documentation: hdl/owr_front_end_versal/docs/verification_plan.md

---------------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;
    use ieee.numeric_std.all;

library std;
    use std.env.all;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_front_end_versal_tb is
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture sim of owr_front_end_versal_tb is

    -- LinkClk 125 MHz, two samples per cycle in each direction
    constant ClkPeriod_c : time     := 8 ns;
    constant Samples_c   : positive := 2;
    constant SmpPeriod_c : time     := ClkPeriod_c / Samples_c;
    constant Gap_c       : positive := 20;

    signal Clk      : std_logic                    := '0';
    signal Rst      : std_logic                    := '1';
    signal Start    : std_logic                    := '0';
    signal Cycle    : natural                      := 0;
    signal SmpDOut  : std_logic_vector(1 downto 0) := (others => '0');
    signal SmpSOut  : std_logic_vector(1 downto 0) := (others => '0');
    signal SmpDIn   : std_logic_vector(1 downto 0);
    signal SmpSIn   : std_logic_vector(1 downto 0);
    signal DOutP    : std_logic;
    signal DOutN    : std_logic;
    signal SOutP    : std_logic;
    signal SOutN    : std_logic;
    signal DIn      : std_logic                    := '0';
    signal SIn      : std_logic                    := '0';
    signal DInN     : std_logic;
    signal SInN     : std_logic;
    signal TxStart  : integer                      := -1;
    signal TxEdge   : time                         := 0 ns;
    signal RxStart  : integer                      := -1;
    signal TxLat    : time                         := -1 ns;
    signal TxCheck  : natural                      := 0;
    signal TxErr    : natural                      := 0;
    signal PairErr  : natural                      := 0;
    signal RxLat    : integer                      := -1;
    signal RxCheck  : natural                      := 0;
    signal RxErr    : natural                      := 0;
    signal Failures : natural                      := 0;

    -- Sample n of a stream: pseudo-random data (bit 0) and strobe (bit 1); the marker is data '1', strobe '0'
    function streamSample (
        n     : integer;
        start : integer) return std_logic_vector is
        variable H_v : natural;
    begin
        if start < 0 or n < start then
            return "00";
        elsif n = start then
            return "01";
        end if;
        H_v := (n * 7919 + 104729) mod 65521;
        return std_logic_vector(to_unsigned(H_v mod 4, 2));
    end function;

begin

    Clk <= not Clk after ClkPeriod_c / 2;

    i_dut : entity work.owr_front_end_versal
        port map (
            Clk       => Clk,
            Rst       => Rst,
            Smp_DOut  => SmpDOut,
            Smp_SOut  => SmpSOut,
            Smp_DIn   => SmpDIn,
            Smp_SIn   => SmpSIn,
            Spw_DOutP => DOutP,
            Spw_DOutN => DOutN,
            Spw_SOutP => SOutP,
            Spw_SOutN => SOutN,
            Spw_DInP  => DIn,
            Spw_DInN  => DInN,
            Spw_SInP  => SIn,
            Spw_SInN  => SInN
        );

    DInN <= not DIn;
    SInN <= not SIn;

    p_cycle : process (Clk) is
    begin
        if rising_edge(Clk) then
            Cycle <= Cycle + 1;
        end if;
    end process;

    -- Transmit: the group of cycle c carries the samples 2c and 2c + 1 of the stream
    p_tx_gen : process (Clk) is
        variable S_v : std_logic_vector(1 downto 0);
    begin
        if rising_edge(Clk) then

            for k in 0 to Samples_c - 1 loop
                if Start = '1' then
                    S_v := "00";
                else
                    S_v := streamSample(Cycle * Samples_c + k, TxStart);
                end if;
                SmpDOut(k) <= S_v(0);
                SmpSOut(k) <= S_v(1);
            end loop;

            if Start = '1' then
                TxStart <= (Cycle + Gap_c) * Samples_c;
                TxEdge  <= 0 ns;
            elsif Cycle * Samples_c = TxStart then
                TxEdge <= now;
            end if;
        end if;
    end process;

    -- Pins checked in the middle of each sample period after the marker
    p_tx_check : process is
        variable Start_v : integer := -1;
        variable Mark_v  : time;
        variable J_v     : natural;
        variable Line_v  : std_logic_vector(1 downto 0);
    begin

        loop
            if TxStart = Start_v then
                wait until TxStart'event;
            end if;
            Start_v := TxStart;
            TxLat   <= -1 ns;
            TxCheck <= 0;
            TxErr   <= 0;
            PairErr <= 0;

            loop
                wait until DOutP'event or SOutP'event or TxStart'event;
                exit when TxStart'event or (DOutP = '1' and SOutP = '0' and TxEdge > 0 ns and now > TxEdge);
            end loop;

            next when TxStart'event;
            Mark_v := now;
            TxLat  <= Mark_v - TxEdge;
            J_v    := 1;

            loop
                wait until TxStart'event for Mark_v + J_v * SmpPeriod_c + SmpPeriod_c / 2 - now;
                exit when TxStart'event;
                Line_v := SOutP & DOutP;
                if Line_v /= streamSample(Start_v + J_v, Start_v) then
                    TxErr <= TxErr + 1;
                end if;
                if DOutN /= not DOutP or SOutN /= not SOutP then
                    PairErr <= PairErr + 1;
                end if;
                TxCheck <= TxCheck + 1;
                J_v     := J_v + 1;
            end loop;

        end loop;

    end process;

    -- Receive: the rising edge of cycle c samples stream sample 2c, the falling edge sample 2c + 1; each sample is on
    -- the pins from a quarter period before its sampling edge to a quarter period after it
    p_rx_gen : process (Clk) is
        variable S_v : std_logic_vector(1 downto 0);
    begin
        if rising_edge(Clk) then
            if Start = '1' then
                RxStart <= (Cycle + Gap_c) * Samples_c;
            end if;
            S_v := streamSample(Cycle * Samples_c + 1, RxStart);
            DIn <= transport S_v(0) after ClkPeriod_c / 4;
            SIn <= transport S_v(1) after ClkPeriod_c / 4;
            S_v := streamSample(Cycle * Samples_c + 2, RxStart);
            DIn <= transport S_v(0) after 3 * ClkPeriod_c / 4;
            SIn <= transport S_v(1) after 3 * ClkPeriod_c / 4;
        end if;
    end process;

    p_rx_check : process (Clk) is
        variable Lat_v   : integer := -1;
        variable Start_v : integer := -1;
        variable Check_v : natural := 0;
        variable Err_v   : natural := 0;
    begin
        if rising_edge(Clk) then
            if RxStart /= Start_v then
                Start_v := RxStart;
                Lat_v   := -1;
                Check_v := 0;
                Err_v   := 0;
            end if;
            if Start_v >= 0 then
                if Lat_v < 0 then

                    for k in 0 to Samples_c - 1 loop
                        if Lat_v < 0 and SmpSIn(k) = '0' and SmpDIn(k) = '1' and Cycle * Samples_c + k >= Start_v then
                            Lat_v := Cycle * Samples_c + k - Start_v;
                        end if;
                    end loop;

                end if;
                if Lat_v >= 0 then
                    Check_v := Check_v + 1;

                    for k in 0 to Samples_c - 1 loop
                        if (SmpSIn(k) & SmpDIn(k)) /= streamSample(Cycle * Samples_c - Lat_v + k, Start_v) then
                            Err_v := Err_v + 1;
                        end if;
                    end loop;

                end if;
            end if;
            RxLat   <= Lat_v;
            RxCheck <= Check_v;
            RxErr   <= Err_v;
        end if;
    end process;

    p_main : process is
        variable TxLat_v : time;
        variable RxLat_v : integer;
        variable Fail_v  : natural := 0;

        procedure check (
            cond : boolean;
            msg  : string) is
        begin
            if not cond then
                report "FAIL: " & msg severity error;
                Fail_v := Fail_v + 1;
            end if;
        end procedure;

        procedure runStreams (
            cycles : natural;
            msg    : string) is
        begin
            wait until rising_edge(Clk);
            Start <= '1';
            wait until rising_edge(Clk);
            Start <= '0';

            for c in 1 to cycles loop
                wait until rising_edge(Clk);
            end loop;

            check(TxLat >= 0 ns, msg & ": transmit marker on the pins");
            check(TxCheck >= (cycles - 40) * Samples_c, msg & ": transmit samples checked");
            check(TxErr = 0, msg & ": transmit samples at the pins in order (" & integer'image(TxErr) & " errors)");
            check(PairErr = 0, msg & ": LVDS outputs complementary");
            check(RxLat >= 0, msg & ": receive marker in a group");
            check(RxCheck >= cycles - 40, msg & ": receive groups checked");
            check(RxErr = 0, msg & ": receive samples in the groups in order (" & integer'image(RxErr) & " errors)");
        end procedure;

    -- Comment for the style checker: procedures above, statements below
    begin
        -- TC-FV-01
        wait for 100 ns;
        check(DOutP = '0' and SOutP = '0', "data and strobe '0' during the reset");
        wait until rising_edge(Clk);
        Rst     <= '0';
        runStreams(5000, "streams");
        TxLat_v := TxLat;
        RxLat_v := RxLat;
        report "transmit latency " & time'image(TxLat_v) & ", receive latency " & integer'image(RxLat_v) &
               " samples, RxLatency_g " & integer'image((RxLat_v - 1) / 2);
        check((RxLat_v - 1) / 2 = 1, "receive latency in whole LinkClk cycles beyond a direct input (RxLatency_g 1)");
        -- Reset during traffic: outputs '0' at once (asynchronous reset of the registers)
        wait until rising_edge(Clk);
        wait for 1 ns;
        Rst <= '1';
        wait for 1 ns;
        check(DOutP = '0' and SOutP = '0', "data and strobe '0' 1 ns after the reset");

        for c in 1 to 20 loop
            wait until rising_edge(Clk);
            check(DOutP = '0' and SOutP = '0', "data and strobe '0' during the reset");
        end loop;

        Rst <= '0';
        runStreams(2000, "after the reset");
        check(TxLat = TxLat_v, "transmit latency after the reset");
        check(RxLat = RxLat_v, "receive latency after the reset");

        if Fail_v = 0 then
            report "Simulation done: 0 failures";
        else
            report "Simulation done: " & integer'image(Fail_v) & " failures" severity error;
        end if;
        finish;
    end process;

end architecture;
