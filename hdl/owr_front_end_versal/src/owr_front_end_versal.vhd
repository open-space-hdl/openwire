---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Front-end adapter of OpenWire for AMD Versal devices (FE-2): two transmit and two receive samples
-- per LinkClk cycle through the DDR registers of the I/O logic (ODDRE1, IDDRE1 in component mode) and
-- LVDS buffers.
--
-- Documentation: hdl/owr_front_end_versal/docs/architecture.md

---------------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;

library unisim;
    use unisim.vcomponents.all;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_front_end_versal is
    generic (
        -- SIM_DEVICE of ODDRE1 (simulation model of the device family)
        SimDevice_g : string := "VERSAL_AI_CORE"
    );
    port (
        -- LinkClk and its reset (asynchronous reset of the DDR registers, synchronous release)
        Clk       : in    std_logic;
        Rst       : in    std_logic;
        -- Sample groups of the core (Clk), sample 0 first
        Smp_DOut  : in    std_logic_vector(1 downto 0);
        Smp_SOut  : in    std_logic_vector(1 downto 0);
        Smp_DIn   : out   std_logic_vector(1 downto 0);
        Smp_SIn   : out   std_logic_vector(1 downto 0);
        -- LVDS data and strobe
        Spw_DOutP : out   std_logic;
        Spw_DOutN : out   std_logic;
        Spw_SOutP : out   std_logic;
        Spw_SOutN : out   std_logic;
        Spw_DInP  : in    std_logic;
        Spw_DInN  : in    std_logic;
        Spw_SInP  : in    std_logic;
        Spw_SInN  : in    std_logic
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture rtl of owr_front_end_versal is

    -- Index 0: data, index 1: strobe
    signal OutQ : std_logic_vector(1 downto 0);
    signal OutP : std_logic_vector(1 downto 0);
    signal OutN : std_logic_vector(1 downto 0);
    signal InP  : std_logic_vector(1 downto 0);
    signal InN  : std_logic_vector(1 downto 0);
    signal InB  : std_logic_vector(1 downto 0);
    signal SmpI : std_logic_vector(3 downto 0);

begin

    InP <= Spw_SInP & Spw_DInP;
    InN <= Spw_SInN & Spw_DInN;

    g_pin : for i in 0 to 1 generate
        signal Smp0 : std_logic;
        signal Smp1 : std_logic;
    begin

        -- Sample 0 after the rising edge, sample 1 after the falling edge (SAME_EDGE); '0' during a reset
        Smp0 <= Smp_DOut(0) when i = 0 else Smp_SOut(0);
        Smp1 <= Smp_DOut(1) when i = 0 else Smp_SOut(1);

        -- Primitive and port names of the unisim library
        -- vsg_off port_map_002 generic_map_002
        i_oddr : component oddre1
            generic map (
                SIM_DEVICE => SimDevice_g,
                SRVAL      => '0'
            )
            port map (
                Q  => OutQ(i),
                C  => Clk,
                D1 => Smp0,
                D2 => Smp1,
                SR => Rst
            );

        i_obuf : component obufds
            port map (
                O  => OutP(i),
                OB => OutN(i),
                I  => OutQ(i)
            );

        -- Sample 0 from the rising edge, sample 1 from the falling edge of the same period, both presented on the
        -- next rising edge (SAME_EDGE_PIPELINED)
        i_iddr : component iddre1
            generic map (
                DDR_CLK_EDGE   => "SAME_EDGE_PIPELINED",
                IS_CB_INVERTED => '1'
            )
            port map (
                Q1 => SmpI(2 * i),
                Q2 => SmpI(2 * i + 1),
                C  => Clk,
                CB => Clk,
                D  => InB(i),
                R  => Rst
            );

        i_ibuf : component ibufds
            port map (
                O  => InB(i),
                I  => InP(i),
                IB => InN(i)
            );

    -- vsg_on port_map_002 generic_map_002

    end generate;

    Spw_DOutP <= OutP(0);
    Spw_DOutN <= OutN(0);
    Spw_SOutP <= OutP(1);
    Spw_SOutN <= OutN(1);

    Smp_DIn <= SmpI(1 downto 0);
    Smp_SIn <= SmpI(3 downto 2);

end architecture;
