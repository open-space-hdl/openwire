---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- One node of the core testbench: owr_core with its own clocks, AXI4-Stream VVCs on the packet
-- ports, an AXI4-Lite VVC on the MIB and a log of the broadcast service indications.
--
-- Documentation: hdl/owr_core/docs/verification_plan.md

---------------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;
    use ieee.numeric_std.all;

library work;
    use work.owr_tb_ds_pkg.all;
    use work.owr_tb_farend_pkg.all;
    use work.owr_core_tb_pkg.all;
    use work.owr_front_end_pkg.all;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_core_tb_node is
    generic (
        LinkHalf_g     : time;
        UserHalf_g     : time;
        MgmtHalf_g     : time;
        LinkFreq_g     : real;
        TimeCodes_g    : boolean  := true;
        Interrupts_g   : boolean  := true;
        LinkDisabled_g : boolean  := false;
        LinkStart_g    : boolean  := false;
        AutoStart_g    : boolean  := false;
        -- Samples per cycle; with more than one the sample groups pass the sample line model or, with FrontEnd_g,
        -- the generic front end owr_front_end
        TxSamples_g    : positive := 1;
        RxSamples_g    : positive := 1;
        FrontEnd_g     : boolean  := false;
        TxVvc_g        : natural;
        RxVvc_g        : natural;
        AxiVvc_g       : natural;
        IndLog_g       : natural
    );
    port (
        Rst      : in    std_logic;
        BcIn     : in    CoreBcIn_t;
        Obs      : out   CoreObs_t;
        UserClk  : out   std_logic;
        LinkClk  : out   std_logic;
        Spw_DOut : out   std_logic;
        Spw_SOut : out   std_logic;
        Spw_DIn  : in    std_logic;
        Spw_SIn  : in    std_logic
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture sim of owr_core_tb_node is

    signal UserClk_i : std_logic := '0';
    signal LinkClk_i : std_logic := '0';
    signal MgmtClk_i : std_logic := '0';
    signal TxData    : std_logic_vector(7 downto 0);
    signal TxLast    : std_logic;
    signal TxValid   : std_logic;
    signal TxReady   : std_logic;
    signal RxData    : std_logic_vector(7 downto 0);
    signal RxLast    : std_logic;
    signal RxValid   : std_logic;
    signal RxReady   : std_logic;
    signal TcData    : std_logic_vector(5 downto 0);
    signal TcValid   : std_logic;
    signal IntData   : std_logic_vector(4 downto 0);
    signal IntValid  : std_logic;
    signal AckData   : std_logic_vector(4 downto 0);
    signal AckValid  : std_logic;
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

    -- Line and sample groups
    signal TxSmpClk : std_logic                                  := '0';
    signal RxSmpClk : std_logic                                  := '0';
    signal CoreDOut : std_logic;
    signal CoreSOut : std_logic;
    signal CoreDIn  : std_logic;
    signal CoreSIn  : std_logic;
    signal SmpDOut  : std_logic_vector(TxSamples_g - 1 downto 0);
    signal SmpSOut  : std_logic_vector(TxSamples_g - 1 downto 0);
    signal SmpDIn   : std_logic_vector(RxSamples_g - 1 downto 0) := (others => '0');
    signal SmpSIn   : std_logic_vector(RxSamples_g - 1 downto 0) := (others => '0');
    signal FeReady  : std_logic                                  := '1';
    signal CoreRst  : std_logic;

    constant LinkPeriod_c : time    := 2 * LinkHalf_g;
    constant Groups_c     : boolean := TxSamples_g > 1 or RxSamples_g > 1 or FrontEnd_g;

    -- Receive latency in LinkClk cycles: the sample line model one cycle, the generic front end as documented in its
    -- package
    function rxLatency return natural is
    begin
        if FrontEnd_g then
            return frontEndRxLatency(RxSamples_g);
        elsif RxSamples_g > 1 then
            return 1;
        end if;
        return 0;
    end function;

begin

    UserClk_i <= not UserClk_i after UserHalf_g;

    g_clk : if not FrontEnd_g generate
        LinkClk_i <= not LinkClk_i after LinkHalf_g;
    end generate;

    -- LinkClk and the phase-aligned sample clocks of the front end: all edges of a cycle scheduled at once
    g_clk_front_end : if FrontEnd_g generate

        p_clk : process is
        begin

            loop
                LinkClk_i <= transport '1';
                LinkClk_i <= transport '0' after LinkHalf_g;

                for k in 0 to TxSamples_g - 1 loop
                    TxSmpClk <= transport '1' after (k * LinkPeriod_c) / TxSamples_g;
                    TxSmpClk <= transport '0' after (k * LinkPeriod_c) / TxSamples_g + LinkPeriod_c / (2 * TxSamples_g);
                end loop;

                for k in 0 to RxSamples_g - 1 loop
                    RxSmpClk <= transport '1' after (k * LinkPeriod_c) / RxSamples_g;
                    RxSmpClk <= transport '0' after (k * LinkPeriod_c) / RxSamples_g + LinkPeriod_c / (2 * RxSamples_g);
                end loop;

                wait for LinkPeriod_c;
            end loop;

        end process;

    end generate;

    MgmtClk_i <= not MgmtClk_i after MgmtHalf_g;
    UserClk   <= UserClk_i;
    LinkClk   <= LinkClk_i;

    i_core : entity work.owr_core
        generic map (
            LinkClkFreq_g  => LinkFreq_g,
            TimeCodes_g    => TimeCodes_g,
            Interrupts_g   => Interrupts_g,
            LinkDisabled_g => LinkDisabled_g,
            LinkStart_g    => LinkStart_g,
            AutoStart_g    => AutoStart_g,
            TxSamples_g    => TxSamples_g,
            RxSamples_g    => RxSamples_g,
            RxLatency_g    => rxLatency
        )
        port map (
            Rst               => CoreRst,
            UserClk           => UserClk_i,
            LinkClk           => LinkClk_i,
            MgmtClk           => MgmtClk_i,
            S_Pkt_TData       => TxData,
            S_Pkt_TLast       => TxLast,
            S_Pkt_TValid      => TxValid,
            S_Pkt_TReady      => TxReady,
            M_Pkt_TData       => RxData,
            M_Pkt_TLast       => RxLast,
            M_Pkt_TValid      => RxValid,
            M_Pkt_TReady      => RxReady,
            S_Tc_TData        => BcIn.TcData,
            S_Tc_TValid       => BcIn.TcValid,
            S_Tc_TReady       => Obs.TcReady,
            M_Tc_TData        => TcData,
            M_Tc_TValid       => TcValid,
            M_Tc_TReady       => '1',
            S_Int_TData       => BcIn.IntData,
            S_Int_TValid      => BcIn.IntValid,
            S_Int_TReady      => Obs.IntReady,
            S_IntAck_TData    => BcIn.AckData,
            S_IntAck_TValid   => BcIn.AckValid,
            S_IntAck_TReady   => Obs.AckReady,
            M_Int_TData       => IntData,
            M_Int_TValid      => IntValid,
            M_Int_TReady      => '1',
            M_IntAck_TData    => AckData,
            M_IntAck_TValid   => AckValid,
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
            Irq               => Obs.Irq,
            Spw_DOut          => CoreDOut,
            Spw_SOut          => CoreSOut,
            Spw_DIn           => CoreDIn,
            Spw_SIn           => CoreSIn,
            Smp_DOut          => SmpDOut,
            Smp_SOut          => SmpSOut,
            Smp_DIn           => SmpDIn,
            Smp_SIn           => SmpSIn,
            Phy_TxEn          => Obs.PhyTxEn,
            Phy_RxEn          => Obs.PhyRxEn
        );

    -- The core is held in reset until the front end delivers groups
    CoreRst <= Rst or not FeReady;

    -- One sample per cycle: the lines of the core
    g_direct : if not Groups_c generate
        Spw_DOut <= CoreDOut;
        Spw_SOut <= CoreSOut;
        CoreDIn  <= Spw_DIn;
        CoreSIn  <= Spw_SIn;
    end generate;

    -- Sample groups through the sample line model
    g_line : if Groups_c and not FrontEnd_g generate
        CoreDIn <= '0';
        CoreSIn <= '0';

        i_line : entity work.owr_tb_line_model
            generic map (
                ClkPeriod_g => LinkPeriod_c,
                TxSamples_g => TxSamples_g,
                RxSamples_g => RxSamples_g
            )
            port map (
                Clk       => LinkClk_i,
                Smp_DOut  => SmpDOut,
                Smp_SOut  => SmpSOut,
                Line_DOut => Spw_DOut,
                Line_SOut => Spw_SOut,
                Line_DIn  => Spw_DIn,
                Line_SIn  => Spw_SIn,
                Smp_DIn   => SmpDIn,
                Smp_SIn   => SmpSIn
            );

    end generate;

    -- Sample groups through the generic front end
    g_front_end : if FrontEnd_g generate
        CoreDIn <= '0';
        CoreSIn <= '0';

        i_front_end : entity work.owr_front_end
            generic map (
                TxSamples_g => TxSamples_g,
                RxSamples_g => RxSamples_g
            )
            port map (
                Clk        => LinkClk_i,
                Rst        => Rst,
                TxSmpClk   => TxSmpClk,
                RxSmpClk   => RxSmpClk,
                Smp_DOut   => SmpDOut,
                Smp_SOut   => SmpSOut,
                Smp_DIn    => SmpDIn,
                Smp_SIn    => SmpSIn,
                Spw_DOut   => Spw_DOut,
                Spw_SOut   => Spw_SOut,
                Spw_DIn    => Spw_DIn,
                Spw_SIn    => Spw_SIn,
                Stat_Ready => FeReady
            );

    end generate;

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
            Clk     => MgmtClk_i,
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

    -- Log of the indications: kind (7:6) and value
    p_log : process (UserClk_i) is
        variable Char_v : TbChar_t;
    begin
        if rising_edge(UserClk_i) and Rst = '0' then
            Char_v      := TbCharInit_c;
            Char_v.Kind := TbBc;
            Char_v.T    := now;
            if TcValid = '1' then
                Char_v.Data := "00" & TcData;
                FarEnd_v.rxPush(IndLog_g, Char_v);
            end if;
            if IntValid = '1' then
                Char_v.Data := "010" & IntData;
                FarEnd_v.rxPush(IndLog_g, Char_v);
            end if;
            if AckValid = '1' then
                Char_v.Data := "100" & AckData;
                FarEnd_v.rxPush(IndLog_g, Char_v);
            end if;
        end if;
    end process;

end architecture;
