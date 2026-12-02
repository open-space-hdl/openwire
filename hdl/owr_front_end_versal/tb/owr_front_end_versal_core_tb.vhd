---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Testbench of owr_core on the Versal front-end adapter (FE-2) in the AMD Vivado simulator with the
-- unisim models: core A with two samples per cycle at LinkClk 125 MHz on the adapter, core B with one
-- sample per cycle at 400 MHz; link start at the initial rate, packets in both directions at the
-- fastest rates, a rate change and a line cut. The run ends with "Simulation done"; every failed
-- check reports "FAIL".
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

library work;
    use work.owr_regs_pkg.all;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_front_end_versal_core_tb is
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture sim of owr_front_end_versal_core_tb is

    constant LineDelay_c : time := 25 ns;
    -- Packets per direction and step; packet i has 1 + (i * 37) mod 200 bytes
    constant Packets_c   : positive := 12;

    type Pkt_r is record
        Data  : std_logic_vector(7 downto 0);
        Last  : std_logic;
        Valid : std_logic;
        Ready : std_logic;
    end record;

    type Axi_r is record
        ArAddr  : std_logic_vector(7 downto 0);
        ArValid : std_logic;
        AwAddr  : std_logic_vector(7 downto 0);
        AwValid : std_logic;
        WData   : std_logic_vector(31 downto 0);
        WValid  : std_logic;
        BReady  : std_logic;
        RReady  : std_logic;
    end record;

    type AxiRsp_r is record
        ArReady : std_logic;
        AwReady : std_logic;
        WReady  : std_logic;
        BValid  : std_logic;
        RData   : std_logic_vector(31 downto 0);
        RValid  : std_logic;
    end record;

    constant AxiIdle_c : Axi_r := (ArAddr => x"00", ArValid => '0', AwAddr => x"00", AwValid => '0',
                                   WData => (others => '0'), WValid => '0', BReady => '0', RReady => '0');

    signal Rst      : std_logic := '1';
    signal LinkClkA : std_logic := '0';
    signal LinkClkB : std_logic := '0';
    signal UserClk  : std_logic := '0';
    signal MgmtClk  : std_logic := '0';
    signal LinkRstA : std_logic := '1';
    signal Cut      : std_logic := '0';
    signal Arm      : std_logic := '0';
    signal BitMin   : time      := 0 ns;
    signal BitMax   : time      := 0 ns;

    -- Packet ports: index 0 core A, 1 core B
    type PktArr_t is array (0 to 1) of Pkt_r;
    type Count_t is array (0 to 1) of natural;

    signal TxPkt   : PktArr_t;
    signal RxPkt   : PktArr_t;
    signal SendGo  : std_logic_vector(1 downto 0) := "00";
    signal SendNum : natural                      := 0;
    signal Sent    : Count_t                      := (0, 0);
    signal RxGood  : Count_t                      := (0, 0);
    signal RxBad   : Count_t                      := (0, 0);

    signal AxiA    : Axi_r := AxiIdle_c;
    signal AxiARsp : AxiRsp_r;
    signal AxiB    : Axi_r := AxiIdle_c;
    signal AxiBRsp : AxiRsp_r;

    signal SmpDOut : std_logic_vector(1 downto 0);
    signal SmpSOut : std_logic_vector(1 downto 0);
    signal SmpDIn  : std_logic_vector(1 downto 0);
    signal SmpSIn  : std_logic_vector(1 downto 0);
    signal DOutP   : std_logic;
    signal DOutN   : std_logic;
    signal SOutP   : std_logic;
    signal SOutN   : std_logic;
    signal DInA    : std_logic := '0';
    signal SInA    : std_logic := '0';
    signal DInAN   : std_logic;
    signal SInAN   : std_logic;
    signal DOutB   : std_logic;
    signal SOutB   : std_logic;
    signal DInB    : std_logic := '0';
    signal SInB    : std_logic := '0';

    -- Byte j of packet i
    function pktByte (
        i : natural;
        j : natural) return std_logic_vector is
    begin
        return std_logic_vector(to_unsigned((i * 17 + j * 3) mod 256, 8));
    end function;

    function pktLen (
        i : natural) return positive is
    begin
        return 1 + (i * 37) mod 200;
    end function;

begin

    LinkClkA <= not LinkClkA after 4 ns;
    LinkClkB <= not LinkClkB after 1.25 ns;
    UserClk  <= not UserClk after 5 ns;
    MgmtClk  <= not MgmtClk after 5 ns;

    -- Reset of the adapter registers: synchronous release in LinkClk of A
    p_link_rst : process (LinkClkA) is
    begin
        if rising_edge(LinkClkA) then
            LinkRstA <= Rst;
        end if;
    end process;

    -----------------------------------------------------------------------------------------------
    -- Core A on the adapter
    -----------------------------------------------------------------------------------------------
    i_front_end : entity work.owr_front_end_versal
        port map (
            Clk       => LinkClkA,
            Rst       => LinkRstA,
            Smp_DOut  => SmpDOut,
            Smp_SOut  => SmpSOut,
            Smp_DIn   => SmpDIn,
            Smp_SIn   => SmpSIn,
            Spw_DOutP => DOutP,
            Spw_DOutN => DOutN,
            Spw_SOutP => SOutP,
            Spw_SOutN => SOutN,
            Spw_DInP  => DInA,
            Spw_DInN  => DInAN,
            Spw_SInP  => SInA,
            Spw_SInN  => SInAN
        );

    DInAN <= not DInA;
    SInAN <= not SInA;

    i_a : entity work.owr_core
        generic map (
            LinkClkFreq_g => 125.0e6,
            TxSamples_g   => 2,
            RxSamples_g   => 2,
            RxLatency_g   => 1
        )
        port map (
            Rst               => Rst,
            UserClk           => UserClk,
            LinkClk           => LinkClkA,
            MgmtClk           => MgmtClk,
            S_Pkt_TData       => TxPkt(0).Data,
            S_Pkt_TLast       => TxPkt(0).Last,
            S_Pkt_TValid      => TxPkt(0).Valid,
            S_Pkt_TReady      => TxPkt(0).Ready,
            M_Pkt_TData       => RxPkt(0).Data,
            M_Pkt_TLast       => RxPkt(0).Last,
            M_Pkt_TValid      => RxPkt(0).Valid,
            M_Pkt_TReady      => RxPkt(0).Ready,
            S_AxiLite_ArAddr  => AxiA.ArAddr,
            S_AxiLite_ArValid => AxiA.ArValid,
            S_AxiLite_ArReady => AxiARsp.ArReady,
            S_AxiLite_AwAddr  => AxiA.AwAddr,
            S_AxiLite_AwValid => AxiA.AwValid,
            S_AxiLite_AwReady => AxiARsp.AwReady,
            S_AxiLite_WData   => AxiA.WData,
            S_AxiLite_WStrb   => "1111",
            S_AxiLite_WValid  => AxiA.WValid,
            S_AxiLite_WReady  => AxiARsp.WReady,
            S_AxiLite_BResp   => open,
            S_AxiLite_BValid  => AxiARsp.BValid,
            S_AxiLite_BReady  => AxiA.BReady,
            S_AxiLite_RData   => AxiARsp.RData,
            S_AxiLite_RResp   => open,
            S_AxiLite_RValid  => AxiARsp.RValid,
            S_AxiLite_RReady  => AxiA.RReady,
            Irq               => open,
            Smp_DOut          => SmpDOut,
            Smp_SOut          => SmpSOut,
            Smp_DIn           => SmpDIn,
            Smp_SIn           => SmpSIn,
            Phy_TxEn          => open,
            Phy_RxEn          => open
        );

    -----------------------------------------------------------------------------------------------
    -- Core B: one sample per cycle at 400 MHz
    -----------------------------------------------------------------------------------------------
    i_b : entity work.owr_core
        generic map (
            LinkClkFreq_g => 400.0e6
        )
        port map (
            Rst               => Rst,
            UserClk           => UserClk,
            LinkClk           => LinkClkB,
            MgmtClk           => MgmtClk,
            S_Pkt_TData       => TxPkt(1).Data,
            S_Pkt_TLast       => TxPkt(1).Last,
            S_Pkt_TValid      => TxPkt(1).Valid,
            S_Pkt_TReady      => TxPkt(1).Ready,
            M_Pkt_TData       => RxPkt(1).Data,
            M_Pkt_TLast       => RxPkt(1).Last,
            M_Pkt_TValid      => RxPkt(1).Valid,
            M_Pkt_TReady      => RxPkt(1).Ready,
            S_AxiLite_ArAddr  => AxiB.ArAddr,
            S_AxiLite_ArValid => AxiB.ArValid,
            S_AxiLite_ArReady => AxiBRsp.ArReady,
            S_AxiLite_AwAddr  => AxiB.AwAddr,
            S_AxiLite_AwValid => AxiB.AwValid,
            S_AxiLite_AwReady => AxiBRsp.AwReady,
            S_AxiLite_WData   => AxiB.WData,
            S_AxiLite_WStrb   => "1111",
            S_AxiLite_WValid  => AxiB.WValid,
            S_AxiLite_WReady  => AxiBRsp.WReady,
            S_AxiLite_BResp   => open,
            S_AxiLite_BValid  => AxiBRsp.BValid,
            S_AxiLite_BReady  => AxiB.BReady,
            S_AxiLite_RData   => AxiBRsp.RData,
            S_AxiLite_RResp   => open,
            S_AxiLite_RValid  => AxiBRsp.RValid,
            S_AxiLite_RReady  => AxiB.RReady,
            Irq               => open,
            Spw_DOut          => DOutB,
            Spw_SOut          => SOutB,
            Spw_DIn           => DInB,
            Spw_SIn           => SInB,
            Phy_TxEn          => open,
            Phy_RxEn          => open
        );

    -- Line with propagation delay; B sees the positive outputs of A
    DInB <= transport DOutP after LineDelay_c when Cut = '0' else '0';
    SInB <= transport SOutP after LineDelay_c when Cut = '0' else '0';
    DInA <= transport DOutB after LineDelay_c when Cut = '0' else '0';
    SInA <= transport SOutB after LineDelay_c when Cut = '0' else '0';

    -- Bit periods at the pins of A: the first 16 intervals between edges after the arm pulse
    p_bits : process is
        variable Last_v : time;
        variable Min_v  : time;
        variable Max_v  : time;
    begin
        wait until rising_edge(Arm);
        wait until DOutP'event or SOutP'event;
        Last_v := now;
        Min_v  := 1 sec;
        Max_v  := 0 ns;

        for i in 1 to 16 loop
            wait until DOutP'event or SOutP'event;
            if now - Last_v < Min_v then
                Min_v := now - Last_v;
            end if;
            if now - Last_v > Max_v then
                Max_v := now - Last_v;
            end if;
            Last_v := now;
        end loop;

        BitMin <= Min_v;
        BitMax <= Max_v;
        wait;
    end process;

    -----------------------------------------------------------------------------------------------
    -- Packet sources and checkers: core p sends packets SendNum to SendNum + Packets_c - 1 on SendGo(p)
    -----------------------------------------------------------------------------------------------
    g_pkt : for p in 0 to 1 generate

        p_send : process is
        begin
            TxPkt(p).Data  <= x"00";
            TxPkt(p).Last  <= '0';
            TxPkt(p).Valid <= '0';

            loop
                wait until rising_edge(SendGo(p));

                for i in SendNum to SendNum + Packets_c - 1 loop

                    for j in 0 to pktLen(i) loop
                        wait until rising_edge(UserClk);
                        TxPkt(p).Valid <= '1';
                        if j < pktLen(i) then
                            TxPkt(p).Data <= pktByte(i + 100 * p, j);
                            TxPkt(p).Last <= '0';
                        else
                            -- End of packet marker (EOP)
                            TxPkt(p).Data <= x"00";
                            TxPkt(p).Last <= '1';
                        end if;

                        loop
                            wait until rising_edge(UserClk);
                            exit when TxPkt(p).Ready = '1';
                        end loop;

                        TxPkt(p).Valid <= '0';
                    end loop;

                    Sent(p) <= Sent(p) + 1;
                end loop;

            end loop;

        end process;

        -- Packets of core 1 - p arrive at core p
        RxPkt(p).Ready <= '1';

        p_check : process (UserClk) is
            variable I_v  : natural := 0;
            variable J_v  : natural := 0;
            variable Ok_v : boolean := true;
        begin
            if rising_edge(UserClk) then
                if SendGo(1 - p) = '1' and SendNum /= I_v and J_v = 0 then
                    I_v := SendNum;
                end if;
                if RxPkt(p).Valid = '1' then
                    if RxPkt(p).Last = '1' then
                        if Ok_v and J_v = pktLen(I_v) and RxPkt(p).Data(0) = '0' then
                            RxGood(p) <= RxGood(p) + 1;
                        else
                            RxBad(p) <= RxBad(p) + 1;
                        end if;
                        I_v  := I_v + 1;
                        J_v  := 0;
                        Ok_v := true;
                    else
                        if J_v >= pktLen(I_v) or RxPkt(p).Data /= pktByte(I_v + 100 * (1 - p), J_v) then
                            Ok_v := false;
                        end if;
                        J_v := J_v + 1;
                    end if;
                end if;
            end if;
        end process;

    end generate;

    -----------------------------------------------------------------------------------------------
    -- Test sequence (TC-FV-02)
    -----------------------------------------------------------------------------------------------
    p_main : process is
        variable Fail_v : natural := 0;
        variable Data_v : std_logic_vector(31 downto 0);
        variable Good_v : Count_t;

        procedure check (
            cond : boolean;
            msg  : string) is
        begin
            if not cond then
                report "FAIL: " & msg severity error;
                Fail_v := Fail_v + 1;
            end if;
        end procedure;

        procedure axiWrite (
            signal axi : out Axi_r;
            signal rsp : in AxiRsp_r;
            addr       : natural;
            data       : std_logic_vector(31 downto 0)) is
        begin
            wait until rising_edge(MgmtClk);
            axi         <= AxiIdle_c;
            axi.AwAddr  <= std_logic_vector(to_unsigned(addr, 8));
            axi.AwValid <= '1';
            axi.WData   <= data;
            axi.WValid  <= '1';
            axi.BReady  <= '1';

            loop
                wait until rising_edge(MgmtClk);
                if rsp.AwReady = '1' then
                    axi.AwValid <= '0';
                end if;
                if rsp.WReady = '1' then
                    axi.WValid <= '0';
                end if;
                exit when rsp.BValid = '1';
            end loop;

            axi <= AxiIdle_c;
        end procedure;

        procedure axiRead (
            signal axi : out Axi_r;
            signal rsp : in AxiRsp_r;
            addr       : natural;
            data       : out std_logic_vector(31 downto 0)) is
        begin
            wait until rising_edge(MgmtClk);
            axi         <= AxiIdle_c;
            axi.ArAddr  <= std_logic_vector(to_unsigned(addr, 8));
            axi.ArValid <= '1';
            axi.RReady  <= '1';

            loop
                wait until rising_edge(MgmtClk);
                if rsp.ArReady = '1' then
                    axi.ArValid <= '0';
                end if;
                exit when rsp.RValid = '1';
            end loop;

            data := rsp.RData;
            axi  <= AxiIdle_c;
        end procedure;

        -- Polls PORT_STATUS of A until Run
        procedure waitRun (
            timeout : time;
            msg     : string) is
            variable End_v : time;
            variable D_v   : std_logic_vector(31 downto 0);
        begin
            End_v := now + timeout;

            loop
                axiRead(AxiA, AxiARsp, RegPortStatus_c, D_v);
                exit when D_v(2 downto 0) = "101" or now > End_v;
                wait for 1 us;
            end loop;

            check(D_v(2 downto 0) = "101", msg & ": core A in Run");
        end procedure;

        procedure exchange (
            first : natural;
            msg   : string) is
        begin
            Good_v  := RxGood;
            wait until rising_edge(UserClk);
            SendNum <= first;
            SendGo  <= "11";
            wait until rising_edge(UserClk);
            SendGo  <= "00";
            wait until (RxGood(0) - Good_v(0) = Packets_c and RxGood(1) - Good_v(1) = Packets_c) for 2 ms;
            check(RxGood(1) - Good_v(1) = Packets_c, msg & ": packets A to B");
            check(RxGood(0) - Good_v(0) = Packets_c, msg & ": packets B to A");
            check(RxBad(0) = 0 and RxBad(1) = 0, msg & ": no corrupted packet");
            report msg & ": " & integer'image(RxGood(1) - Good_v(1)) & " packets A to B, " &
                   integer'image(RxGood(0) - Good_v(0)) & " packets B to A at " & time'image(now);
        end procedure;

    -- Comment for the style checker: procedures above, statements below
    begin
        wait for 200 ns;
        check(DOutP = '0' and SOutP = '0', "data and strobe '0' during the reset");
        Rst <= '0';
        wait for 1 us;
        -- Link speeds: A run divider 1 (250 Mb/s), B run divider 2 (200 Mb/s, the fastest rate that the two receive
        -- samples of A at 125 MHz decode); B with AutoStart, A with LinkStart
        axiWrite(AxiA, AxiARsp, RegLinkSpeed_c, x"00000001");
        axiWrite(AxiB, AxiBRsp, RegLinkSpeed_c, x"00000002");
        axiWrite(AxiB, AxiBRsp, RegPortCtrl_c, x"00000038");
        Arm <= '1';
        axiWrite(AxiA, AxiARsp, RegPortCtrl_c, x"00000034");
        Arm <= '0';
        waitRun(200 us, "link start");
        report "Run at " & time'image(now) & ", initial bit period of A " & time'image(BitMin) & " to " &
               time'image(BitMax);
        check(BitMin >= 90 ns and BitMax <= 110 ns, "initial bit period of A at the pins between 90 and 110 ns (" &
              time'image(BitMin) & " to " & time'image(BitMax) & ")");
        exchange(0, "250 Mb/s");
        axiRead(AxiA, AxiARsp, RegErrors_c, Data_v);
        check(Data_v = x"00000000", "no error at A after 250 Mb/s");
        -- A at 125 Mb/s
        axiWrite(AxiA, AxiARsp, RegLinkSpeed_c, x"00000002");
        exchange(Packets_c, "125 Mb/s");
        axiRead(AxiA, AxiARsp, RegErrors_c, Data_v);
        check(Data_v = x"00000000", "no error at A after 125 Mb/s");
        -- Line cut: disconnect at A, restart, packets again
        Cut <= '1';
        wait for 3 us;
        axiRead(AxiA, AxiARsp, RegErrors_c, Data_v);
        check(Data_v(0) = '1', "disconnect error at A");
        Cut <= '0';
        waitRun(200 us, "after the cut");
        exchange(2 * Packets_c, "after the cut");

        if Fail_v = 0 then
            report "Simulation done: 0 failures";
        else
            report "Simulation done: " & integer'image(Fail_v) & " failures" severity error;
        end if;
        finish;
    end process;

end architecture;
