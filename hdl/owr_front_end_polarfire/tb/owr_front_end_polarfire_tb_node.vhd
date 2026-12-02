---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Node of the PolarFire core testbench: owr_core with eight transmit and two receive samples per
-- LinkClk cycle on owr_front_end_polarfire, LinkClk from the adapter, AXI4-Stream VVCs on the packet
-- ports and an AXI4-Lite VVC on the MIB.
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
entity owr_front_end_polarfire_tb_node is
    generic (
        TxVvc_g  : natural;
        RxVvc_g  : natural;
        AxiVvc_g : natural
    );
    port (
        Rst        : in    std_logic;
        UserClk    : out   std_logic;
        LinkClk    : out   std_logic;
        Stat_Ready : out   std_logic;
        -- LVDS pins
        Spw_DOutP  : out   std_logic;
        Spw_DOutN  : out   std_logic;
        Spw_SOutP  : out   std_logic;
        Spw_SOutN  : out   std_logic;
        Spw_DInP   : in    std_logic;
        Spw_DInN   : in    std_logic;
        Spw_SInP   : in    std_logic;
        Spw_SInN   : in    std_logic
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture sim of owr_front_end_polarfire_tb_node is

    -- Reference clock 50 MHz, LinkClk 100 MHz from the adapter; receive latency of the adapter (two receive samples,
    -- DDR input registers): one LinkClk cycle beyond a direct input
    constant RefHalf_c   : time    := 10 ns;
    constant RxLatency_c : natural := 1;

    signal RefClk    : std_logic := '0';
    signal UserClk_i : std_logic := '0';
    signal MgmtClk   : std_logic := '0';
    signal LinkClk_i : std_logic;
    signal FeReady   : std_logic;
    signal CoreRst   : std_logic;
    signal TxData    : std_logic_vector(7 downto 0);
    signal TxLast    : std_logic;
    signal TxValid   : std_logic;
    signal TxReady   : std_logic;
    signal RxData    : std_logic_vector(7 downto 0);
    signal RxLast    : std_logic;
    signal RxValid   : std_logic;
    signal RxReady   : std_logic;
    signal ArAddr    : std_logic_vector(7 downto 0);
    signal ArValid   : std_logic;
    signal ArReady   : std_logic;
    signal AwAddr    : std_logic_vector(7 downto 0);
    signal AwValid   : std_logic;
    signal AwReady   : std_logic;
    signal WData     : std_logic_vector(31 downto 0);
    signal WStrb     : std_logic_vector(3 downto 0);
    signal WValid    : std_logic;
    signal WReady    : std_logic;
    signal BResp     : std_logic_vector(1 downto 0);
    signal BValid    : std_logic;
    signal BReady    : std_logic;
    signal RData     : std_logic_vector(31 downto 0);
    signal RResp     : std_logic_vector(1 downto 0);
    signal RValid    : std_logic;
    signal RReady    : std_logic;
    signal SmpDOut   : std_logic_vector(7 downto 0);
    signal SmpSOut   : std_logic_vector(7 downto 0);
    signal SmpDIn    : std_logic_vector(1 downto 0);
    signal SmpSIn    : std_logic_vector(1 downto 0);

begin

    RefClk     <= not RefClk after RefHalf_c;
    UserClk_i  <= not UserClk_i after 5 ns;
    MgmtClk    <= not MgmtClk after 10 ns;
    UserClk    <= UserClk_i;
    LinkClk    <= LinkClk_i;
    Stat_Ready <= FeReady;

    i_front_end : entity work.owr_front_end_polarfire
        port map (
            Rst        => Rst,
            RefClk     => RefClk,
            LinkClk    => LinkClk_i,
            Stat_Ready => FeReady,
            Smp_DOut   => SmpDOut,
            Smp_SOut   => SmpSOut,
            Smp_DIn    => SmpDIn,
            Smp_SIn    => SmpSIn,
            Spw_DOutP  => Spw_DOutP,
            Spw_DOutN  => Spw_DOutN,
            Spw_SOutP  => Spw_SOutP,
            Spw_SOutN  => Spw_SOutN,
            Spw_DInP   => Spw_DInP,
            Spw_DInN   => Spw_DInN,
            Spw_SInP   => Spw_SInP,
            Spw_SInN   => Spw_SInN
        );

    -- The core is held in reset until the adapter delivers groups
    CoreRst <= Rst or not FeReady;

    i_core : entity work.owr_core
        generic map (
            LinkClkFreq_g => 100.0e6,
            TxSamples_g   => 8,
            RxSamples_g   => 2,
            RxLatency_g   => RxLatency_c
        )
        port map (
            Rst               => CoreRst,
            UserClk           => UserClk_i,
            LinkClk           => LinkClk_i,
            MgmtClk           => MgmtClk,
            S_Pkt_TData       => TxData,
            S_Pkt_TLast       => TxLast,
            S_Pkt_TValid      => TxValid,
            S_Pkt_TReady      => TxReady,
            M_Pkt_TData       => RxData,
            M_Pkt_TLast       => RxLast,
            M_Pkt_TValid      => RxValid,
            M_Pkt_TReady      => RxReady,
            S_Tc_TData        => (others => '0'),
            S_Tc_TValid       => '0',
            S_Tc_TReady       => open,
            M_Tc_TData        => open,
            M_Tc_TValid       => open,
            M_Tc_TReady       => '1',
            S_Int_TData       => (others => '0'),
            S_Int_TValid      => '0',
            S_Int_TReady      => open,
            S_IntAck_TData    => (others => '0'),
            S_IntAck_TValid   => '0',
            S_IntAck_TReady   => open,
            M_Int_TData       => open,
            M_Int_TValid      => open,
            M_Int_TReady      => '1',
            M_IntAck_TData    => open,
            M_IntAck_TValid   => open,
            M_IntAck_TReady   => '1',
            S_AxiLite_ArAddr  => ArAddr,
            S_AxiLite_ArValid => ArValid,
            S_AxiLite_ArReady => ArReady,
            S_AxiLite_AwAddr  => AwAddr,
            S_AxiLite_AwValid => AwValid,
            S_AxiLite_AwReady => AwReady,
            S_AxiLite_WData   => WData,
            S_AxiLite_WStrb   => WStrb,
            S_AxiLite_WValid  => WValid,
            S_AxiLite_WReady  => WReady,
            S_AxiLite_BResp   => BResp,
            S_AxiLite_BValid  => BValid,
            S_AxiLite_BReady  => BReady,
            S_AxiLite_RData   => RData,
            S_AxiLite_RResp   => RResp,
            S_AxiLite_RValid  => RValid,
            S_AxiLite_RReady  => RReady,
            Irq               => open,
            Spw_DOut          => open,
            Spw_SOut          => open,
            Smp_DOut          => SmpDOut,
            Smp_SOut          => SmpSOut,
            Smp_DIn           => SmpDIn,
            Smp_SIn           => SmpSIn,
            Phy_TxEn          => open,
            Phy_RxEn          => open
        );

    i_tx_vvc : entity work.owr_tb_axis_master
        generic map (
            InstanceIdx_g => TxVvc_g,
            DataWidth_g   => 8
        )
        port map (
            Clk       => UserClk_i,
            Out_Data  => TxData,
            Out_Last  => TxLast,
            Out_Valid => TxValid,
            Out_Ready => TxReady
        );

    i_rx_vvc : entity work.owr_tb_axis_slave
        generic map (
            InstanceIdx_g => RxVvc_g,
            DataWidth_g   => 8
        )
        port map (
            Clk      => UserClk_i,
            In_Data  => RxData,
            In_Last  => RxLast,
            In_Valid => RxValid,
            In_Ready => RxReady
        );

    i_axi : entity work.owr_tb_axilite_master
        generic map (
            InstanceIdx_g => AxiVvc_g,
            AddrWidth_g   => 8
        )
        port map (
            Clk     => MgmtClk,
            ArAddr  => ArAddr,
            ArValid => ArValid,
            ArReady => ArReady,
            AwAddr  => AwAddr,
            AwValid => AwValid,
            AwReady => AwReady,
            WData   => WData,
            WStrb   => WStrb,
            WValid  => WValid,
            WReady  => WReady,
            BResp   => BResp,
            BValid  => BValid,
            BReady  => BReady,
            RData   => RData,
            RResp   => RResp,
            RValid  => RValid,
            RReady  => RReady
        );

end architecture;
