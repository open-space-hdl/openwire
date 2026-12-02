---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Test harness of the PolarFire core testbench: core A on owr_front_end_polarfire (LinkClk 150 MHz,
-- eight transmit and two receive samples) and core B with one sample per cycle at 400 MHz, connected
-- through a line with delay and a cut; a monitor of the bit periods at the pins of A.
--
-- Documentation: hdl/owr_front_end_polarfire/docs/verification_plan.md

---------------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;

library uvvm_vvc_framework;

library work;
    use work.owr_core_tb_pkg.all;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_front_end_polarfire_core_th is
    port (
        Rst      : in    std_logic;
        ReadyA   : out   std_logic;
        UserClkA : out   std_logic;
        UserClkB : out   std_logic;
        -- Line from A to B and from B to A interrupted while '1'
        Cut      : in    std_logic;
        -- Bit period monitor at the pins of A: a pulse arms it, it measures the first BitCount_c intervals between
        -- edges of data or strobe after the next edge
        Arm      : in    std_logic;
        BitMin   : out   time;
        BitMax   : out   time;
        BitCount : out   natural
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture sim of owr_front_end_polarfire_core_th is

    constant Intervals_c : positive := 16;

    signal DOutP : std_logic;
    signal DOutN : std_logic;
    signal SOutP : std_logic;
    signal SOutN : std_logic;
    signal DInA  : std_logic;
    signal SInA  : std_logic;
    signal DInAN : std_logic;
    signal SInAN : std_logic;
    signal DOutB : std_logic;
    signal SOutB : std_logic;
    signal DInB  : std_logic;
    signal SInB  : std_logic;

begin

    i_uvvm : entity uvvm_vvc_framework.ti_uvvm_engine;

    i_a : entity work.owr_front_end_polarfire_tb_node
        generic map (
            TxVvc_g  => VvcATx_c,
            RxVvc_g  => VvcARx_c,
            AxiVvc_g => AxiA_c
        )
        port map (
            Rst        => Rst,
            UserClk    => UserClkA,
            LinkClk    => open,
            Stat_Ready => ReadyA,
            Spw_DOutP  => DOutP,
            Spw_DOutN  => DOutN,
            Spw_SOutP  => SOutP,
            Spw_SOutN  => SOutN,
            Spw_DInP   => DInA,
            Spw_DInN   => DInAN,
            Spw_SInP   => SInA,
            Spw_SInN   => SInAN
        );

    i_b : entity work.owr_core_tb_node
        generic map (
            LinkHalf_g => 1.25 ns,
            UserHalf_g => 4 ns,
            MgmtHalf_g => 5 ns,
            LinkFreq_g => 400.0e6,
            TxVvc_g    => VvcBTx_c,
            RxVvc_g    => VvcBRx_c,
            AxiVvc_g   => AxiB_c,
            IndLog_g   => IndB_c
        )
        port map (
            Rst      => Rst,
            BcIn     => CoreBcInInit_c,
            Obs      => open,
            UserClk  => UserClkB,
            LinkClk  => open,
            Spw_DOut => DOutB,
            Spw_SOut => SOutB,
            Spw_DIn  => DInB,
            Spw_SIn  => SInB
        );

    -- Line with propagation delay; the receiver of B sees the positive LVDS outputs of A
    p_line : process (all) is
    begin
        if Cut = '0' then
            DInB <= transport DOutP after LineDelay_c;
            SInB <= transport SOutP after LineDelay_c;
            DInA <= transport DOutB after LineDelay_c;
            SInA <= transport SOutB after LineDelay_c;
        else
            DInB <= '0';
            SInB <= '0';
            DInA <= '0';
            SInA <= '0';
        end if;
    end process;

    DInAN <= not DInA;
    SInAN <= not SInA;

    p_bits : process is
        variable Min_v  : time;
        variable Max_v  : time;
        variable Last_v : time;
    begin
        BitMin   <= 0 ns;
        BitMax   <= 0 ns;
        BitCount <= 0;

        loop
            wait until rising_edge(Arm);
            wait until DOutP'event or SOutP'event;
            Last_v := now;
            Min_v  := 1 sec;
            Max_v  := 0 ns;

            for i in 1 to Intervals_c loop
                wait until DOutP'event or SOutP'event;
                if now - Last_v < Min_v then
                    Min_v := now - Last_v;
                end if;
                if now - Last_v > Max_v then
                    Max_v := now - Last_v;
                end if;
                Last_v := now;
            end loop;

            BitMin   <= Min_v;
            BitMax   <= Max_v;
            BitCount <= Intervals_c;
        end loop;

    end process;

end architecture;
