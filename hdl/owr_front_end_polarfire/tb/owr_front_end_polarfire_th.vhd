---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Test harness of the PolarFire front-end adapter (FE-3): reference clock, a pseudo-random transmit
-- stream of eight samples per LinkClk cycle checked at the LVDS pins in the middle of every transmit
-- sample period, and a pseudo-random receive stream of two samples per cycle on the LVDS inputs
-- checked in the receive groups. Each stream starts with a marker; the checkers find the latency at
-- the marker and compare every later sample.
--
-- Documentation: hdl/owr_front_end_polarfire/docs/verification_plan.md

---------------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;
    use ieee.numeric_std.all;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_front_end_polarfire_th is
    port (
        Rst          : in    std_logic;
        -- Start of the streams (a pulse in LinkClk restarts both with their marker)
        Start        : in    std_logic;
        LinkClk      : out   std_logic;
        Stat_Ready   : out   std_logic;
        -- Transmit checker: pin samples before the marker that are not '0', latency from the LinkClk edge that
        -- presents the marker group to the marker at the pins, checked samples and mismatches after the marker
        TxEarly      : out   natural;
        TxLatency    : out   time;
        TxChecked    : out   natural;
        TxErrors     : out   natural;
        -- Pairs of LVDS outputs that were not complementary at a check
        TxPairErrors : out   natural;
        -- Receive checker: latency in receive samples from the pins to the group, checked groups and mismatches
        RxLatency    : out   integer;
        RxChecked    : out   natural;
        RxErrors     : out   natural;
        -- Pin levels (positive outputs) and a group that is not zero
        LineD        : out   std_logic;
        LineS        : out   std_logic;
        GroupNz      : out   std_logic
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture sim of owr_front_end_polarfire_th is

    -- Reference clock 50 MHz; LinkClk 100 MHz (components of tcl/owr_iod.tcl with the default data rate of
    -- 800 Mb/s): a span of SpanCyc_c LinkClk cycles lasts exactly Span_c
    constant RefPeriod_c : time     := 20 ns;
    constant Span_c      : time     := 10 ns;
    constant SpanCyc_c   : positive := 1;
    constant TxSamples_c : positive := 8;
    constant RxSamples_c : positive := 2;

    -- Cycles from the start command to the marker
    constant Gap_c : positive := 20;

    signal RefClk    : std_logic                                  := '0';
    signal LinkClk_i : std_logic;
    signal Ready     : std_logic;
    signal SmpDOut   : std_logic_vector(TxSamples_c - 1 downto 0) := (others => '0');
    signal SmpSOut   : std_logic_vector(TxSamples_c - 1 downto 0) := (others => '0');
    signal SmpDIn    : std_logic_vector(RxSamples_c - 1 downto 0);
    signal SmpSIn    : std_logic_vector(RxSamples_c - 1 downto 0);
    signal DOutP     : std_logic;
    signal DOutN     : std_logic;
    signal SOutP     : std_logic;
    signal SOutN     : std_logic;
    signal DIn       : std_logic                                  := '0';
    signal SIn       : std_logic                                  := '0';
    signal DInN      : std_logic;
    signal SInN      : std_logic;

    -- LinkClk cycle counter (rising edges since time 0)
    signal Cycle : natural := 0;

    -- Stream start: sample index of the marker; time of the LinkClk edge that presents the transmit marker group
    signal TxStart    : integer := -1;
    signal TxMarkEdge : time    := 0 ns;
    signal RxStart    : integer := -1;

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

    RefClk <= not RefClk after RefPeriod_c / 2;

    -----------------------------------------------------------------------------------------------
    -- DUT
    -----------------------------------------------------------------------------------------------
    i_dut : entity work.owr_front_end_polarfire
        port map (
            Rst        => Rst,
            RefClk     => RefClk,
            LinkClk    => LinkClk_i,
            Stat_Ready => Ready,
            Smp_DOut   => SmpDOut,
            Smp_SOut   => SmpSOut,
            Smp_DIn    => SmpDIn,
            Smp_SIn    => SmpSIn,
            Spw_DOutP  => DOutP,
            Spw_DOutN  => DOutN,
            Spw_SOutP  => SOutP,
            Spw_SOutN  => SOutN,
            Spw_DInP   => DIn,
            Spw_DInN   => DInN,
            Spw_SInP   => SIn,
            Spw_SInN   => SInN
        );

    DInN       <= not DIn;
    SInN       <= not SIn;
    LinkClk    <= LinkClk_i;
    Stat_Ready <= Ready;
    LineD      <= DOutP;
    LineS      <= SOutP;

    p_cycle : process (LinkClk_i) is
    begin
        if rising_edge(LinkClk_i) then
            Cycle <= Cycle + 1;
        end if;
    end process;

    -----------------------------------------------------------------------------------------------
    -- Transmit: the group of cycle c carries the samples c * 8 to c * 8 + 7 of the stream
    -----------------------------------------------------------------------------------------------
    p_tx_gen : process (LinkClk_i) is
        variable S_v : std_logic_vector(1 downto 0);
    begin
        if rising_edge(LinkClk_i) then

            for k in 0 to TxSamples_c - 1 loop
                if Start = '1' then
                    -- Zeros until the marker Gap_c cycles later
                    S_v := "00";
                else
                    S_v := streamSample(Cycle * TxSamples_c + k, TxStart);
                end if;
                SmpDOut(k) <= S_v(0);
                SmpSOut(k) <= S_v(1);
            end loop;

            if Start = '1' then
                TxStart    <= (Cycle + Gap_c) * TxSamples_c;
                TxMarkEdge <= 0 ns;
            elsif Cycle * TxSamples_c = TxStart then
                TxMarkEdge <= now;
            end if;
        end if;
    end process;

    -- The pins are checked in the middle of each transmit sample period after the marker, at the marker edge plus
    -- (j + 1/2) sample periods: the period of LinkClk is 20 ns / 3, so the time is computed over whole spans
    p_tx_check : process is
        variable Start_v   : integer := -1;
        variable Mark_v    : time;
        variable J_v       : natural;
        variable Early_v   : natural := 0;
        variable Checked_v : natural := 0;
        variable Errors_v  : natural := 0;
        variable Pair_v    : natural := 0;
        variable Line_v    : std_logic_vector(1 downto 0);
        variable Next_v    : time;
        variable StartT_v  : time;
    begin
        TxLatency    <= -1 ns;
        TxEarly      <= 0;
        TxChecked    <= 0;
        TxErrors     <= 0;
        TxPairErrors <= 0;

        loop
            -- Wait for a stream (a new stream that ended the checks of the previous one has already started)
            if TxStart = Start_v then
                wait until TxStart'event;
            end if;
            Start_v   := TxStart;
            StartT_v  := now;
            Early_v   := 0;
            Checked_v := 0;
            Errors_v  := 0;
            TxLatency <= -1 ns;

            -- Marker: the first data '1' with strobe '0' after the stream start; the samples of an earlier stream
            -- leave the pins within ten cycles of the start command
            loop
                wait until DOutP'event or SOutP'event or TxStart'event;
                exit when TxStart'event;
                if DOutP = '1' and SOutP = '0' and now > TxMarkEdge and TxMarkEdge > 0 ns then
                    exit;
                elsif (DOutP /= '0' or SOutP /= '0') and now - StartT_v > (10 * Span_c) / SpanCyc_c then
                    Early_v := Early_v + 1;
                    TxEarly <= Early_v;
                end if;
            end loop;

            next when TxStart'event;
            Mark_v    := now;
            TxLatency <= Mark_v - TxMarkEdge;
            J_v       := 1;

            loop
                Next_v    := Mark_v + ((2 * J_v + 1) * Span_c) / (2 * SpanCyc_c * TxSamples_c);
                wait until TxStart'event for Next_v - now;
                exit when TxStart'event;
                Line_v    := SOutP & DOutP;
                Checked_v := Checked_v + 1;
                if Line_v /= streamSample(Start_v + J_v, Start_v) then
                    Errors_v := Errors_v + 1;
                end if;
                if DOutN /= not DOutP or SOutN /= not SOutP then
                    Pair_v := Pair_v + 1;
                end if;
                TxChecked    <= Checked_v;
                TxErrors     <= Errors_v;
                TxPairErrors <= Pair_v;
                J_v          := J_v + 1;
            end loop;

        end loop;

    end process;

    -----------------------------------------------------------------------------------------------
    -- Receive: the rising edge of cycle c samples stream sample 2c, the falling edge sample 2c + 1; each
    -- sample is on the pins from a quarter period before its sampling edge to a quarter period after it
    -----------------------------------------------------------------------------------------------
    p_rx_gen : process (LinkClk_i) is
        constant Quarter_c : time := Span_c / (4 * SpanCyc_c);
        variable S_v       : std_logic_vector(1 downto 0);
    begin
        if rising_edge(LinkClk_i) then
            if Start = '1' then
                RxStart <= (Cycle + Gap_c) * RxSamples_c;
            end if;
            S_v := streamSample(Cycle * RxSamples_c + 1, RxStart);
            DIn <= transport S_v(0) after Quarter_c;
            SIn <= transport S_v(1) after Quarter_c;
            S_v := streamSample(Cycle * RxSamples_c + 2, RxStart);
            DIn <= transport S_v(0) after 3 * Quarter_c;
            SIn <= transport S_v(1) after 3 * Quarter_c;
        end if;
    end process;

    -- Group checker: the group read at the rising edge of cycle c holds the samples c * 2 - L and c * 2 - L + 1
    p_rx_check : process (LinkClk_i) is
        variable Lat_v     : integer := -1;
        variable Checked_v : natural := 0;
        variable Errors_v  : natural := 0;
        variable Start_v   : integer := -1;
        variable Nz_v      : std_logic;
    begin
        if rising_edge(LinkClk_i) then
            Nz_v := '0';
            if RxStart /= Start_v then
                Start_v   := RxStart;
                Lat_v     := -1;
                Checked_v := 0;
                Errors_v  := 0;
            end if;

            for k in 0 to RxSamples_c - 1 loop
                if SmpDIn(k) /= '0' or SmpSIn(k) /= '0' then
                    Nz_v := '1';
                end if;
            end loop;

            if Start_v >= 0 then
                if Lat_v < 0 then

                    for k in 0 to RxSamples_c - 1 loop
                        if Lat_v < 0 and SmpSIn(k) = '0' and SmpDIn(k) = '1' and
                           Cycle * RxSamples_c + k >= Start_v then
                            Lat_v := Cycle * RxSamples_c + k - Start_v;
                        end if;
                    end loop;

                end if;
                if Lat_v >= 0 then
                    Checked_v := Checked_v + 1;

                    for k in 0 to RxSamples_c - 1 loop
                        if (SmpSIn(k) & SmpDIn(k)) /= streamSample(Cycle * RxSamples_c - Lat_v + k, Start_v) then
                            Errors_v := Errors_v + 1;
                        end if;
                    end loop;

                end if;
            end if;
            RxLatency <= Lat_v;
            RxChecked <= Checked_v;
            RxErrors  <= Errors_v;
            GroupNz   <= Nz_v;
        end if;
    end process;

end architecture;
