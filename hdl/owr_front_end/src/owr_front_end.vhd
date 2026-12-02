---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Generic front end of OpenWire (FE-1): serialises the transmit sample groups of owr_core onto the
-- single-ended data and strobe outputs and deserialises the data and strobe inputs into receive sample
-- groups, in fabric flip-flops at phase-aligned integer multiples of LinkClk (ECSS-E-ST-50-12C Rev.1
-- clause 6.4).
--
-- Documentation: hdl/owr_front_end/docs/architecture.md

---------------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;
    use ieee.numeric_std.all;

library olo;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_front_end is
    generic (
        TxSamples_g  : positive range 2 to 10 := 4;
        RxSamples_g  : positive range 2 to 10 := 4;
        SyncStages_g : positive range 2 to 4  := 2
    );
    port (
        -- LinkClk and its synchronous reset
        Clk        : in    std_logic;
        Rst        : in    std_logic;
        -- Sample clocks: TxSamples_g and RxSamples_g times Clk, phase aligned with it
        TxSmpClk   : in    std_logic;
        RxSmpClk   : in    std_logic;
        -- Sample groups of the core (Clk), sample 0 first
        Smp_DOut   : in    std_logic_vector(TxSamples_g - 1 downto 0);
        Smp_SOut   : in    std_logic_vector(TxSamples_g - 1 downto 0);
        Smp_DIn    : out   std_logic_vector(RxSamples_g - 1 downto 0);
        Smp_SIn    : out   std_logic_vector(RxSamples_g - 1 downto 0);
        -- Data and strobe to the line driver (TxSmpClk) and from the line receiver (asynchronous)
        Spw_DOut   : out   std_logic;
        Spw_SOut   : out   std_logic;
        Spw_DIn    : in    std_logic;
        Spw_SIn    : in    std_logic;
        -- Groups flow in both directions (Clk)
        Stat_Ready : out   std_logic
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture rtl of owr_front_end is

    -- Transmit path: group in Clk, samples in TxSmpClk; sample k of a group in bits 2k (data) and 2k + 1 (strobe)
    signal TxGroup    : std_logic_vector(2 * TxSamples_g - 1 downto 0);
    signal TxReady    : std_logic;
    signal TxRstSmp   : std_logic;
    signal TxCcData   : std_logic_vector(2 * TxSamples_g - 1 downto 0);
    signal TxCcValid  : std_logic;
    signal TxCcReady  : std_logic;
    signal TxSmpData  : std_logic_vector(1 downto 0);
    signal TxSmpValid : std_logic;
    signal TxOutD     : std_logic := '0';
    signal TxOutS     : std_logic := '0';

    -- Receive path: samples in RxSmpClk, group in Clk
    signal RxRstSmp    : std_logic;
    signal RxSync      : std_logic_vector(1 downto 0);
    signal RxWconvData : std_logic_vector(2 * RxSamples_g - 1 downto 0);
    signal RxWconvVld  : std_logic;
    signal RxWconvRdy  : std_logic;
    signal RxCcData    : std_logic_vector(2 * RxSamples_g - 1 downto 0);
    signal RxCcValid   : std_logic;
    signal RxGroupD    : std_logic_vector(RxSamples_g - 1 downto 0);
    signal RxGroupS    : std_logic_vector(RxSamples_g - 1 downto 0);

    -- Status
    signal TxStarted : std_logic;
    signal RxStarted : std_logic;

begin

    -----------------------------------------------------------------------------------------------
    -- Transmit: crossing into TxSmpClk, serialisation sample 0 first, output flip-flops
    -----------------------------------------------------------------------------------------------
    g_tx_pack : for k in 0 to TxSamples_g - 1 generate
        TxGroup(2 * k)     <= Smp_DOut(k);
        TxGroup(2 * k + 1) <= Smp_SOut(k);
    end generate;

    i_tx_cc : entity olo.olo_base_cc_n2xn
        generic map (
            Width_g      => 2 * TxSamples_g,
            SyncStages_g => SyncStages_g,
            SyncTmr_g    => true
        )
        port map (
            In_Clk     => Clk,
            In_RstIn   => Rst,
            In_RstOut  => open,
            In_Data    => TxGroup,
            In_Valid   => '1',
            In_Ready   => TxReady,
            Out_Clk    => TxSmpClk,
            Out_RstIn  => '0',
            Out_RstOut => TxRstSmp,
            Out_Data   => TxCcData,
            Out_Valid  => TxCcValid,
            Out_Ready  => TxCcReady
        );

    i_tx_wconv : entity olo.olo_base_wconv_xn2n
        generic map (
            InWidth_g  => 2 * TxSamples_g,
            OutWidth_g => 2
        )
        port map (
            Clk       => TxSmpClk,
            Rst       => TxRstSmp,
            In_Valid  => TxCcValid,
            In_Ready  => TxCcReady,
            In_Data   => TxCcData,
            Out_Valid => TxSmpValid,
            Out_Ready => '1',
            Out_Data  => TxSmpData
        );

    -- Output flip-flops: only valid samples are driven, '0' after a reset until the first group (ECSS 5.4.4b)
    p_tx_out : process (TxSmpClk) is
    begin
        if rising_edge(TxSmpClk) then
            if TxSmpValid = '1' then
                TxOutD <= TxSmpData(0);
                TxOutS <= TxSmpData(1);
            end if;
            if TxRstSmp = '1' then
                TxOutD <= '0';
                TxOutS <= '0';
            end if;
        end if;
    end process;

    Spw_DOut <= TxOutD;
    Spw_SOut <= TxOutS;

    -----------------------------------------------------------------------------------------------
    -- Receive: triplicated synchroniser in RxSmpClk, deserialisation sample 0 first, crossing into Clk
    -----------------------------------------------------------------------------------------------
    i_rx_sync : entity olo.olo_intf_sync
        generic map (
            Width_g      => 2,
            SyncStages_g => SyncStages_g,
            SyncTmr_g    => true
        )
        port map (
            Clk          => RxSmpClk,
            Rst          => RxRstSmp,
            DataAsync(0) => Spw_DIn,
            DataAsync(1) => Spw_SIn,
            DataSync     => RxSync
        );

    i_rx_wconv : entity olo.olo_base_wconv_n2xn
        generic map (
            InWidth_g  => 2,
            OutWidth_g => 2 * RxSamples_g
        )
        port map (
            Clk         => RxSmpClk,
            Rst         => RxRstSmp,
            In_Valid    => '1',
            In_Ready    => open,
            In_Data     => RxSync,
            Out_Valid   => RxWconvVld,
            Out_Ready   => RxWconvRdy,
            Out_Data    => RxWconvData,
            Out_Last    => open,
            Out_WordEna => open
        );

    i_rx_cc : entity olo.olo_base_cc_xn2n
        generic map (
            Width_g      => 2 * RxSamples_g,
            SyncStages_g => SyncStages_g,
            SyncTmr_g    => true
        )
        port map (
            In_Clk     => RxSmpClk,
            In_RstIn   => '0',
            In_RstOut  => RxRstSmp,
            In_Valid   => RxWconvVld,
            In_Ready   => RxWconvRdy,
            In_Data    => RxWconvData,
            Out_Clk    => Clk,
            Out_RstIn  => Rst,
            Out_RstOut => open,
            Out_Valid  => RxCcValid,
            Out_Ready  => '1',
            Out_Data   => RxCcData
        );

    -- Group register: holds zeros until the first group after a reset
    p_rx_group : process (Clk) is
    begin
        if rising_edge(Clk) then
            if RxCcValid = '1' then

                for k in 0 to RxSamples_g - 1 loop
                    RxGroupD(k) <= RxCcData(2 * k);
                    RxGroupS(k) <= RxCcData(2 * k + 1);
                end loop;

            end if;
            if Rst = '1' then
                RxGroupD <= (others => '0');
                RxGroupS <= (others => '0');
            end if;
        end if;
    end process;

    Smp_DIn <= RxGroupD;
    Smp_SIn <= RxGroupS;

    -----------------------------------------------------------------------------------------------
    -- Status: set when the first transmit group has been taken and the first receive group delivered
    -----------------------------------------------------------------------------------------------
    p_status : process (Clk) is
    begin
        if rising_edge(Clk) then
            if TxReady = '1' then
                TxStarted <= '1';
            end if;
            if RxCcValid = '1' then
                RxStarted <= '1';
            end if;
            if Rst = '1' then
                TxStarted <= '0';
                RxStarted <= '0';
            end if;
        end if;
    end process;

    Stat_Ready <= TxStarted and RxStarted;

end architecture;
