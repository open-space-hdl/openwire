---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Ideal sample line model between the sample groups of a port and the continuous-time data and strobe
-- lines. Transmit: sample k of the group that the port presents after a rising clock edge t0 drives the
-- line from t0 + 1 ps + k * ClkPeriod_g / TxSamples_g. Receive: the lines are sampled at
-- t0 + Phase + k * ClkPeriod_g / RxSamples_g (Phase is one third of a sample period) and the group of a
-- clock period is presented after the next rising edge, delayed by RxDelay_g further clock cycles. With
-- one sample per cycle and no delay the lines are connected directly.
--
-- What this model does NOT check or reproduce:
-- - It does not check that the port presents a group in every cycle; it reads the group once per cycle.
-- - Skew, jitter and the capture window of real serialisers and deserialisers are not modelled; the
--   far-end model adds skew and jitter on the line.
-- - The model is written independently of owr_front_end and is not a model of it.
--
-- Documentation: docs/conventions.md (section Verification)

---------------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_tb_line_model is
    generic (
        ClkPeriod_g : time     := 10 ns;
        TxSamples_g : positive := 1;
        RxSamples_g : positive := 1;
        RxDelay_g   : natural  := 0
    );
    port (
        Clk       : in    std_logic;
        -- Transmit groups of the port and the lines they drive
        Smp_DOut  : in    std_logic_vector(TxSamples_g - 1 downto 0);
        Smp_SOut  : in    std_logic_vector(TxSamples_g - 1 downto 0);
        Line_DOut : out   std_logic                                  := '0';
        Line_SOut : out   std_logic                                  := '0';
        -- Lines to the port and the receive groups sampled from them
        Line_DIn  : in    std_logic;
        Line_SIn  : in    std_logic;
        Smp_DIn   : out   std_logic_vector(RxSamples_g - 1 downto 0) := (others => '0');
        Smp_SIn   : out   std_logic_vector(RxSamples_g - 1 downto 0) := (others => '0')
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture sim of owr_tb_line_model is

    constant TxPeriod_c : time := ClkPeriod_g / TxSamples_g;
    constant RxPeriod_c : time := ClkPeriod_g / RxSamples_g;
    constant Phase_c    : time := RxPeriod_c / 3;

begin

    -----------------------------------------------------------------------------------------------
    -- Transmit
    -----------------------------------------------------------------------------------------------
    g_tx_direct : if TxSamples_g = 1 generate
        Line_DOut <= Smp_DOut(0);
        Line_SOut <= Smp_SOut(0);
    end generate;

    g_tx_samples : if TxSamples_g > 1 generate

        p_tx : process is
            variable D_v : std_logic_vector(TxSamples_g - 1 downto 0);
            variable S_v : std_logic_vector(TxSamples_g - 1 downto 0);
        begin
            wait until rising_edge(Clk);
            -- The group of this cycle is stable 1 ps after the edge
            wait for 1 ps;
            D_v := Smp_DOut;
            S_v := Smp_SOut;

            for k in 0 to TxSamples_g - 1 loop
                Line_DOut <= transport D_v(k) after (k * ClkPeriod_g) / TxSamples_g;
                Line_SOut <= transport S_v(k) after (k * ClkPeriod_g) / TxSamples_g;
            end loop;

        end process;

    end generate;

    -----------------------------------------------------------------------------------------------
    -- Receive
    -----------------------------------------------------------------------------------------------
    g_rx_direct : if RxSamples_g = 1 and RxDelay_g = 0 generate
        Smp_DIn(0) <= Line_DIn;
        Smp_SIn(0) <= Line_SIn;
    end generate;

    g_rx_samples : if RxSamples_g > 1 or RxDelay_g > 0 generate

        p_rx : process is
            type Groups_t is array (0 to RxDelay_g) of std_logic_vector(RxSamples_g - 1 downto 0);

            variable D_v     : std_logic_vector(RxSamples_g - 1 downto 0) := (others => '0');
            variable S_v     : std_logic_vector(RxSamples_g - 1 downto 0) := (others => '0');
            variable PipeD_v : Groups_t                                   := (others => (others => '0'));
            variable PipeS_v : Groups_t                                   := (others => (others => '0'));
        begin
            wait until rising_edge(Clk);

            loop
                -- Group of the previous clock period, through the delay pipeline
                PipeD_v := D_v & PipeD_v(0 to RxDelay_g - 1);
                PipeS_v := S_v & PipeS_v(0 to RxDelay_g - 1);
                Smp_DIn <= PipeD_v(RxDelay_g);
                Smp_SIn <= PipeS_v(RxDelay_g);

                -- Samples of this clock period
                for k in 0 to RxSamples_g - 1 loop
                    if k = 0 then
                        wait for Phase_c;
                    else
                        wait for RxPeriod_c;
                    end if;
                    D_v(k) := Line_DIn;
                    S_v(k) := Line_SIn;
                end loop;

                wait until rising_edge(Clk);
            end loop;

        end process;

    end generate;

end architecture;
