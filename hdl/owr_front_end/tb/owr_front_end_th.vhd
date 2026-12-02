---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Test harness of the generic front end: owr_front_end with LinkClk 100 MHz and phase-aligned sample
-- clocks, a transmit sample stream into the groups with a checker of the line, and a receive sample stream
-- on the line with a checker of the groups. Both streams are a pseudo-random function of the sample index
-- and start with a marker sample 20 cycles after the start command (zeros before it), from which the checkers
-- find the latency; a marker is only accepted at or after its own sample index, so samples of an earlier
-- stream in the pipeline are not taken for it.
--
-- Documentation: hdl/owr_front_end/docs/verification_plan.md

---------------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;
    use ieee.numeric_std.all;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_front_end_th is
    generic (
        TxSamples_g : positive range 2 to 10 := 4;
        RxSamples_g : positive range 2 to 10 := 4
    );
    port (
        Clk        : out   std_logic;
        Rst        : in    std_logic;
        -- Start of the streams (a pulse restarts both with their marker)
        Start      : in    std_logic;
        Stat_Ready : out   std_logic;
        -- Transmit checker: line samples before the marker that are not '0', latency in samples, checked samples
        -- and mismatches after the marker
        TxEarly    : out   natural;
        TxLatency  : out   integer;
        TxChecked  : out   natural;
        TxErrors   : out   natural;
        -- Receive checker: latency in receive samples from the line to the group, checked groups and mismatches after
        -- the marker
        RxLatency  : out   integer;
        RxChecked  : out   natural;
        RxErrors   : out   natural;
        -- Line levels for the reset checks
        LineD      : out   std_logic;
        LineS      : out   std_logic;
        GroupNz    : out   std_logic
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture sim of owr_front_end_th is

    constant ClkPeriod_c : time := 10 ns;

    signal Clk_i    : std_logic                                  := '0';
    signal TxSmpClk : std_logic                                  := '0';
    signal RxSmpClk : std_logic                                  := '0';
    signal SmpDOut  : std_logic_vector(TxSamples_g - 1 downto 0) := (others => '0');
    signal SmpSOut  : std_logic_vector(TxSamples_g - 1 downto 0) := (others => '0');
    signal SmpDIn   : std_logic_vector(RxSamples_g - 1 downto 0);
    signal SmpSIn   : std_logic_vector(RxSamples_g - 1 downto 0);
    signal DOut     : std_logic;
    signal SOut     : std_logic;
    signal DIn      : std_logic                                  := '0';
    signal SIn      : std_logic                                  := '0';

    -- Cycles from the start command to the marker
    constant Gap_c : positive := 20;

    -- Stream start: sample index of the marker (a multiple of the samples per cycle)
    signal TxStart : integer := -1;
    signal RxStart : integer := -1;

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

    -- Index of the sample period of a clock with samples per cycle at the current time
    impure function sampleIndex (
        samples : positive) return integer is
        variable C_v : integer;
    begin
        C_v := now / ClkPeriod_c;
        return C_v * samples + ((now - C_v * ClkPeriod_c) * samples) / ClkPeriod_c;
    end function;

begin

    -----------------------------------------------------------------------------------------------
    -- Clocks: all edges of a cycle scheduled at once from the cycle start, so that coincident edges of LinkClk
    -- and the sample clocks fall into the same delta cycle
    -----------------------------------------------------------------------------------------------
    p_clk : process is
    begin

        loop
            Clk_i <= transport '1';
            Clk_i <= transport '0' after ClkPeriod_c / 2;

            for k in 0 to TxSamples_g - 1 loop
                TxSmpClk <= transport '1' after (k * ClkPeriod_c) / TxSamples_g;
                TxSmpClk <= transport '0' after (k * ClkPeriod_c) / TxSamples_g + ClkPeriod_c / (2 * TxSamples_g);
            end loop;

            for k in 0 to RxSamples_g - 1 loop
                RxSmpClk <= transport '1' after (k * ClkPeriod_c) / RxSamples_g;
                RxSmpClk <= transport '0' after (k * ClkPeriod_c) / RxSamples_g + ClkPeriod_c / (2 * RxSamples_g);
            end loop;

            wait for ClkPeriod_c;
        end loop;

    end process;

    Clk <= Clk_i;

    -----------------------------------------------------------------------------------------------
    -- DUT
    -----------------------------------------------------------------------------------------------
    i_dut : entity work.owr_front_end
        generic map (
            TxSamples_g => TxSamples_g,
            RxSamples_g => RxSamples_g
        )
        port map (
            Clk        => Clk_i,
            Rst        => Rst,
            TxSmpClk   => TxSmpClk,
            RxSmpClk   => RxSmpClk,
            Smp_DOut   => SmpDOut,
            Smp_SOut   => SmpSOut,
            Smp_DIn    => SmpDIn,
            Smp_SIn    => SmpSIn,
            Spw_DOut   => DOut,
            Spw_SOut   => SOut,
            Spw_DIn    => DIn,
            Spw_SIn    => SIn,
            Stat_Ready => Stat_Ready
        );

    LineD <= DOut;
    LineS <= SOut;

    -----------------------------------------------------------------------------------------------
    -- Transmit: group of cycle c carries the samples c * N to c * N + N - 1 of the stream
    -----------------------------------------------------------------------------------------------
    p_tx_gen : process (Clk_i) is
        variable C_v : integer;
        variable S_v : std_logic_vector(1 downto 0);
    begin
        if rising_edge(Clk_i) then
            C_v := now / ClkPeriod_c;

            for k in 0 to TxSamples_g - 1 loop
                if Start = '1' then
                    -- Zeros until the marker Gap_c cycles later
                    S_v := "00";
                else
                    S_v := streamSample(C_v * TxSamples_g + k, TxStart);
                end if;
                SmpDOut(k) <= S_v(0);
                SmpSOut(k) <= S_v(1);
            end loop;

            if Start = '1' then
                TxStart <= (C_v + Gap_c) * TxSamples_g;
            end if;
        end if;
    end process;

    -- Line sampled in the middle of each transmit sample period
    p_tx_check : process is
        variable J_v       : integer;
        variable Lat_v     : integer := -1;
        variable Early_v   : natural := 0;
        variable Checked_v : natural := 0;
        variable Errors_v  : natural := 0;
        variable Line_v    : std_logic_vector(1 downto 0);
        variable Start_v   : integer := -1;
    begin
        TxLatency <= -1;
        TxEarly   <= 0;
        TxChecked <= 0;
        TxErrors  <= 0;

        loop
            wait until falling_edge(TxSmpClk);
            if TxStart /= Start_v then
                -- New stream: find the latency again
                Start_v   := TxStart;
                Lat_v     := -1;
                Early_v   := 0;
                Checked_v := 0;
                Errors_v  := 0;
            end if;
            J_v    := sampleIndex(TxSamples_g);
            Line_v := SOut & DOut;
            if Start_v >= 0 then
                if Lat_v < 0 then
                    if Line_v = "01" and J_v >= Start_v then
                        Lat_v := J_v - Start_v;
                    elsif Line_v /= "00" and J_v > Start_v then
                        Early_v := Early_v + 1;
                    end if;
                else
                    Checked_v := Checked_v + 1;
                    if Line_v /= streamSample(J_v - Lat_v, Start_v) then
                        Errors_v := Errors_v + 1;
                    end if;
                end if;
            end if;
            TxLatency <= Lat_v;
            TxEarly   <= Early_v;
            TxChecked <= Checked_v;
            TxErrors  <= Errors_v;
        end loop;

    end process;

    -----------------------------------------------------------------------------------------------
    -- Receive: the line carries sample i of the stream from the falling edge before the rising edge i of the
    -- receive sample clock to the falling edge after it
    -----------------------------------------------------------------------------------------------
    p_rx_gen : process is
        variable I_v : integer;
        variable S_v : std_logic_vector(1 downto 0);
    begin

        loop
            wait until falling_edge(RxSmpClk) or (rising_edge(Clk_i) and Start = '1');
            if rising_edge(Clk_i) then
                -- Marker Gap_c cycles later, zeros before it
                RxStart <= (now / ClkPeriod_c + Gap_c) * RxSamples_g;
            else
                I_v := sampleIndex(RxSamples_g) + 1;
                S_v := streamSample(I_v, RxStart);
                DIn <= S_v(0);
                SIn <= S_v(1);
            end if;
        end loop;

    end process;

    -- Group checker: the group read at the rising edge of cycle c holds the samples c * M - L to c * M - L + M - 1;
    -- the alignment of the groups to the cycles is constant but not fixed, so L is any integer
    p_rx_check : process (Clk_i) is
        variable C_v       : integer;
        variable Lat_v     : integer := -1;
        variable Checked_v : natural := 0;
        variable Errors_v  : natural := 0;
        variable Start_v   : integer := -1;
        variable Nz_v      : std_logic;
    begin
        if rising_edge(Clk_i) then
            C_v  := now / ClkPeriod_c;
            Nz_v := '0';
            if RxStart /= Start_v then
                Start_v   := RxStart;
                Lat_v     := -1;
                Checked_v := 0;
                Errors_v  := 0;
            end if;

            for k in 0 to RxSamples_g - 1 loop
                if SmpDIn(k) /= '0' or SmpSIn(k) /= '0' then
                    Nz_v := '1';
                end if;
            end loop;

            if Start_v >= 0 then
                if Lat_v < 0 then

                    for k in 0 to RxSamples_g - 1 loop
                        if Lat_v < 0 and SmpSIn(k) = '0' and SmpDIn(k) = '1' and C_v * RxSamples_g + k >= Start_v then
                            Lat_v := C_v * RxSamples_g + k - Start_v;
                        end if;
                    end loop;

                end if;
                if Lat_v >= 0 then
                    Checked_v := Checked_v + 1;

                    for k in 0 to RxSamples_g - 1 loop
                        if (SmpSIn(k) & SmpDIn(k)) /= streamSample(C_v * RxSamples_g - Lat_v + k, Start_v) then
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
