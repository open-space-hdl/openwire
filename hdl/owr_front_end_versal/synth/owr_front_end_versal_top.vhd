---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Integration example and synthesis top of the Versal front-end adapter (FE-2): owr_core with two
-- transmit and two receive samples per LinkClk cycle on owr_front_end_versal, every user port of the
-- core at a device pin.
--
-- Documentation: hdl/owr_front_end_versal/docs/architecture.md

---------------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;

library olo;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_front_end_versal_top is
    port (
        Rst               : in    std_logic;
        LinkClk           : in    std_logic;
        UserClk           : in    std_logic;
        MgmtClk           : in    std_logic;
        S_Pkt_TData       : in    std_logic_vector(7 downto 0);
        S_Pkt_TLast       : in    std_logic;
        S_Pkt_TValid      : in    std_logic;
        S_Pkt_TReady      : out   std_logic;
        M_Pkt_TData       : out   std_logic_vector(7 downto 0);
        M_Pkt_TLast       : out   std_logic;
        M_Pkt_TValid      : out   std_logic;
        M_Pkt_TReady      : in    std_logic;
        S_Tc_TData        : in    std_logic_vector(5 downto 0);
        S_Tc_TValid       : in    std_logic;
        S_Tc_TReady       : out   std_logic;
        M_Tc_TData        : out   std_logic_vector(5 downto 0);
        M_Tc_TValid       : out   std_logic;
        M_Tc_TReady       : in    std_logic;
        S_Int_TData       : in    std_logic_vector(4 downto 0);
        S_Int_TValid      : in    std_logic;
        S_Int_TReady      : out   std_logic;
        S_IntAck_TData    : in    std_logic_vector(4 downto 0);
        S_IntAck_TValid   : in    std_logic;
        S_IntAck_TReady   : out   std_logic;
        M_Int_TData       : out   std_logic_vector(4 downto 0);
        M_Int_TValid      : out   std_logic;
        M_Int_TReady      : in    std_logic;
        M_IntAck_TData    : out   std_logic_vector(4 downto 0);
        M_IntAck_TValid   : out   std_logic;
        M_IntAck_TReady   : in    std_logic;
        S_AxiLite_ArAddr  : in    std_logic_vector(7 downto 0);
        S_AxiLite_ArValid : in    std_logic;
        S_AxiLite_ArReady : out   std_logic;
        S_AxiLite_AwAddr  : in    std_logic_vector(7 downto 0);
        S_AxiLite_AwValid : in    std_logic;
        S_AxiLite_AwReady : out   std_logic;
        S_AxiLite_WData   : in    std_logic_vector(31 downto 0);
        S_AxiLite_WStrb   : in    std_logic_vector(3 downto 0);
        S_AxiLite_WValid  : in    std_logic;
        S_AxiLite_WReady  : out   std_logic;
        S_AxiLite_BResp   : out   std_logic_vector(1 downto 0);
        S_AxiLite_BValid  : out   std_logic;
        S_AxiLite_BReady  : in    std_logic;
        S_AxiLite_RData   : out   std_logic_vector(31 downto 0);
        S_AxiLite_RResp   : out   std_logic_vector(1 downto 0);
        S_AxiLite_RValid  : out   std_logic;
        S_AxiLite_RReady  : in    std_logic;
        Irq               : out   std_logic;
        Phy_TxEn          : out   std_logic;
        Phy_RxEn          : out   std_logic;
        Spw_DOutP         : out   std_logic;
        Spw_DOutN         : out   std_logic;
        Spw_SOutP         : out   std_logic;
        Spw_SOutN         : out   std_logic;
        Spw_DInP          : in    std_logic;
        Spw_DInN          : in    std_logic;
        Spw_SInP          : in    std_logic;
        Spw_SInN          : in    std_logic
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture rtl of owr_front_end_versal_top is

    signal LinkRst : std_logic;
    signal SmpDOut : std_logic_vector(1 downto 0);
    signal SmpSOut : std_logic_vector(1 downto 0);
    signal SmpDIn  : std_logic_vector(1 downto 0);
    signal SmpSIn  : std_logic_vector(1 downto 0);

begin

    -- Reset of the DDR registers: asynchronous assertion, synchronous release in LinkClk
    i_rst_link : entity olo.olo_base_reset_gen
        generic map (
            SyncTmr_g => true
        )
        port map (
            Clk    => LinkClk,
            RstOut => LinkRst,
            RstIn  => Rst
        );

    i_front_end : entity work.owr_front_end_versal
        port map (
            Clk       => LinkClk,
            Rst       => LinkRst,
            Smp_DOut  => SmpDOut,
            Smp_SOut  => SmpSOut,
            Smp_DIn   => SmpDIn,
            Smp_SIn   => SmpSIn,
            Spw_DOutP => Spw_DOutP,
            Spw_DOutN => Spw_DOutN,
            Spw_SOutP => Spw_SOutP,
            Spw_SOutN => Spw_SOutN,
            Spw_DInP  => Spw_DInP,
            Spw_DInN  => Spw_DInN,
            Spw_SInP  => Spw_SInP,
            Spw_SInN  => Spw_SInN
        );

    i_core : entity work.owr_core
        generic map (
            LinkClkFreq_g => 125.0e6,
            TxSamples_g   => 2,
            RxSamples_g   => 2,
            RxLatency_g   => 1
        )
        port map (
            Rst               => Rst,
            UserClk           => UserClk,
            LinkClk           => LinkClk,
            MgmtClk           => MgmtClk,
            S_Pkt_TData       => S_Pkt_TData,
            S_Pkt_TLast       => S_Pkt_TLast,
            S_Pkt_TValid      => S_Pkt_TValid,
            S_Pkt_TReady      => S_Pkt_TReady,
            M_Pkt_TData       => M_Pkt_TData,
            M_Pkt_TLast       => M_Pkt_TLast,
            M_Pkt_TValid      => M_Pkt_TValid,
            M_Pkt_TReady      => M_Pkt_TReady,
            S_Tc_TData        => S_Tc_TData,
            S_Tc_TValid       => S_Tc_TValid,
            S_Tc_TReady       => S_Tc_TReady,
            M_Tc_TData        => M_Tc_TData,
            M_Tc_TValid       => M_Tc_TValid,
            M_Tc_TReady       => M_Tc_TReady,
            S_Int_TData       => S_Int_TData,
            S_Int_TValid      => S_Int_TValid,
            S_Int_TReady      => S_Int_TReady,
            S_IntAck_TData    => S_IntAck_TData,
            S_IntAck_TValid   => S_IntAck_TValid,
            S_IntAck_TReady   => S_IntAck_TReady,
            M_Int_TData       => M_Int_TData,
            M_Int_TValid      => M_Int_TValid,
            M_Int_TReady      => M_Int_TReady,
            M_IntAck_TData    => M_IntAck_TData,
            M_IntAck_TValid   => M_IntAck_TValid,
            M_IntAck_TReady   => M_IntAck_TReady,
            S_AxiLite_ArAddr  => S_AxiLite_ArAddr,
            S_AxiLite_ArValid => S_AxiLite_ArValid,
            S_AxiLite_ArReady => S_AxiLite_ArReady,
            S_AxiLite_AwAddr  => S_AxiLite_AwAddr,
            S_AxiLite_AwValid => S_AxiLite_AwValid,
            S_AxiLite_AwReady => S_AxiLite_AwReady,
            S_AxiLite_WData   => S_AxiLite_WData,
            S_AxiLite_WStrb   => S_AxiLite_WStrb,
            S_AxiLite_WValid  => S_AxiLite_WValid,
            S_AxiLite_WReady  => S_AxiLite_WReady,
            S_AxiLite_BResp   => S_AxiLite_BResp,
            S_AxiLite_BValid  => S_AxiLite_BValid,
            S_AxiLite_BReady  => S_AxiLite_BReady,
            S_AxiLite_RData   => S_AxiLite_RData,
            S_AxiLite_RResp   => S_AxiLite_RResp,
            S_AxiLite_RValid  => S_AxiLite_RValid,
            S_AxiLite_RReady  => S_AxiLite_RReady,
            Irq               => Irq,
            Spw_DOut          => open,
            Spw_SOut          => open,
            Smp_DOut          => SmpDOut,
            Smp_SOut          => SmpSOut,
            Smp_DIn           => SmpDIn,
            Smp_SIn           => SmpSIn,
            Phy_TxEn          => Phy_TxEn,
            Phy_RxEn          => Phy_RxEn
        );

end architecture;
