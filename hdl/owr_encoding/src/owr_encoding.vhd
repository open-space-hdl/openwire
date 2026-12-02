---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Encoding layer of OpenWire (ECSS-E-ST-50-12C Rev.1 clause 5.4): transmitter (EN-1), receiver
-- (EN-2) and the port loopback (EN-3) that connects the transmitter to the receiver for tests. Data
-- and strobe are exchanged as groups of line samples per clock cycle.
--
-- Documentation: hdl/owr_encoding/docs/architecture.md

---------------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;
    use ieee.numeric_std.all;

library work;
    use work.owr_pkg.all;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_encoding is
    generic (
        ClkFreq_g    : real                   := 100.0e6;
        SyncStages_g : positive range 2 to 4  := 2;
        TxSamples_g  : positive range 1 to 10 := 1;
        RxSamples_g  : positive range 1 to 10 := 1;
        RxLatency_g  : natural range 0 to 15  := 0
    );
    port (
        Clk           : in    std_logic;
        Rst           : in    std_logic;
        -- Control from the link state machine and the MIB
        TxEnable      : in    std_logic;
        RxEnable      : in    std_logic;
        TxRun         : in    std_logic;
        Cfg_RunDiv    : in    std_logic_vector(7 downto 0);
        Cfg_Loopback  : in    std_logic;
        -- Characters to send
        TxChar_Kind   : in    CharKind_t;
        TxChar_Data   : in    std_logic_vector(7 downto 0);
        TxChar_Ack    : out   std_logic;
        -- Received characters and status
        RxChar_Valid  : out   std_logic;
        RxChar_Kind   : out   CharKind_t;
        RxChar_Data   : out   std_logic_vector(7 downto 0);
        Rx_GotNull    : out   std_logic;
        Rx_ParityErr  : out   std_logic;
        Rx_EscErr     : out   std_logic;
        Rx_Disconnect : out   std_logic;
        -- Data and strobe: groups of samples, sample 0 first (asynchronous inputs for one receive sample)
        Smp_DOut      : out   std_logic_vector(TxSamples_g - 1 downto 0);
        Smp_SOut      : out   std_logic_vector(TxSamples_g - 1 downto 0);
        Smp_DIn       : in    std_logic_vector(RxSamples_g - 1 downto 0);
        Smp_SIn       : in    std_logic_vector(RxSamples_g - 1 downto 0)
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture rtl of owr_encoding is

    -- Transmit samples per second
    constant TxSmpFreq_c : real := real(TxSamples_g) * ClkFreq_g;

    constant InitDiv_c   : positive := initDivider(TxSmpFreq_c);
    constant RunDivMin_c : positive := (TxSamples_g + 1) / 2;

    -- Disconnect: timer cycles after the synchronised edge; the front end, the synchroniser and the edge detector
    -- add RxLatency_g + SyncStages_g + 1 cycles
    constant DisconnectInt_c    : integer  := timeCycles(TimeDisconnect_c, ClkFreq_g) - SyncStages_g - 1 - RxLatency_g;
    constant DisconnectCycles_c : positive := maximum(1, DisconnectInt_c);

    signal DOut : std_logic_vector(TxSamples_g - 1 downto 0);
    signal SOut : std_logic_vector(TxSamples_g - 1 downto 0);
    signal DIn  : std_logic_vector(RxSamples_g - 1 downto 0);
    signal SIn  : std_logic_vector(RxSamples_g - 1 downto 0);

begin

    -- Initial data signalling rate 10 Mb/s +/- 1 Mb/s (ECSS 5.4.10.1a)
    assert TxSmpFreq_c / real(InitDiv_c) >= 9.0e6 and TxSmpFreq_c / real(InitDiv_c) <= 11.0e6
        report "owr_encoding: ClkFreq_g does not allow 10 Mb/s +/- 1 Mb/s with an integer divider"
        severity failure;
    -- At most two bits per cycle at the initial rate
    assert InitDiv_c >= RunDivMin_c
        report "owr_encoding: ClkFreq_g too low for the initial rate with TxSamples_g samples per cycle"
        severity failure;
    -- Disconnect time between 727 ns and 1 us (ECSS 5.4.8c), including one cycle of sampling uncertainty
    assert DisconnectInt_c >= 1
        report "owr_encoding: RxLatency_g too large for the disconnect time of 727 ns to 1 us at ClkFreq_g"
        severity failure;
    assert real(DisconnectCycles_c + SyncStages_g + 1 + RxLatency_g) / ClkFreq_g > 727.0e-9 and
           real(DisconnectCycles_c + SyncStages_g + 2 + RxLatency_g) / ClkFreq_g <= 1.0e-6
        report "owr_encoding: ClkFreq_g too low for the disconnect time of 727 ns to 1 us"
        severity failure;

    i_tx : entity work.owr_encoding_tx
        generic map (
            InitDiv_g   => InitDiv_c,
            TxSamples_g => TxSamples_g
        )
        port map (
            Clk        => Clk,
            Rst        => Rst,
            TxEnable   => TxEnable,
            TxRun      => TxRun,
            Cfg_RunDiv => Cfg_RunDiv,
            Char_Kind  => TxChar_Kind,
            Char_Data  => TxChar_Data,
            Char_Ack   => TxChar_Ack,
            Smp_DOut   => DOut,
            Smp_SOut   => SOut
        );

    Smp_DOut <= DOut;
    Smp_SOut <= SOut;

    -- Port loopback (ECSS 5.6.10f): receive sample j is the transmit sample at the same time in the cycle
    g_loopback : for j in 0 to RxSamples_g - 1 generate
        DIn(j) <= DOut((j * TxSamples_g) / RxSamples_g) when Cfg_Loopback = '1' else Smp_DIn(j);
        SIn(j) <= SOut((j * TxSamples_g) / RxSamples_g) when Cfg_Loopback = '1' else Smp_SIn(j);
    end generate;

    i_rx : entity work.owr_encoding_rx
        generic map (
            DisconnectCycles_g => DisconnectCycles_c,
            SyncStages_g       => SyncStages_g,
            RxSamples_g        => RxSamples_g
        )
        port map (
            Clk           => Clk,
            Rst           => Rst,
            RxEnable      => RxEnable,
            Smp_DIn       => DIn,
            Smp_SIn       => SIn,
            Char_Valid    => RxChar_Valid,
            Char_Kind     => RxChar_Kind,
            Char_Data     => RxChar_Data,
            Rx_GotNull    => Rx_GotNull,
            Rx_ParityErr  => Rx_ParityErr,
            Rx_EscErr     => Rx_EscErr,
            Rx_Disconnect => Rx_Disconnect
        );

end architecture;
