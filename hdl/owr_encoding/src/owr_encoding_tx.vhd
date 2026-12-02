---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- SpaceWire transmitter (EN-1): encodes characters and control codes with odd parity, serialises
-- them and drives the Data-Strobe signals as groups of TxSamples_g line samples per clock cycle with
-- the initial or the run bit period (ECSS-E-ST-50-12C Rev.1 clauses 5.4.2 to 5.4.5 and 5.4.10).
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
entity owr_encoding_tx is
    generic (
        InitDiv_g   : positive range 1 to 256 := 10;
        TxSamples_g : positive range 1 to 10  := 1
    );
    port (
        Clk          : in    std_logic;
        Rst          : in    std_logic;
        -- Control from the link state machine
        TxEnable     : in    std_logic;
        TxRun        : in    std_logic;
        Cfg_RunDiv   : in    std_logic_vector(7 downto 0);
        -- Character to send, taken with Char_Ack
        Char_Kind    : in    CharKind_t;
        Char_Data    : in    std_logic_vector(7 downto 0);
        Char_Ack     : out   std_logic;
        -- Data and strobe: one group of samples per cycle, sample 0 first
        Smp_DOut     : out   std_logic_vector(TxSamples_g - 1 downto 0);
        Smp_SOut     : out   std_logic_vector(TxSamples_g - 1 downto 0)
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture rtl of owr_encoding_tx is

    -- Smallest bit period in samples: at most two bits per cycle (one bit per cycle with one sample)
    constant RunDivMin_c : positive := (TxSamples_g + 1) / 2;

    -- Bit boundaries per cycle: two bits, before them an activation (one sample before the first bit) or
    -- a reset transition
    constant Events_c : positive := minimum(TxSamples_g, 3);

    subtype Sample_t is natural range 0 to TxSamples_g - 1;

    type Positions_t is array (0 to Events_c - 1) of Sample_t;

    -- Kind of a boundary: bit, start of the transmitter, reset step of data and strobe
    subtype EvKind_t is std_logic_vector(1 downto 0);

    constant EvBit_c   : EvKind_t := "00";
    constant EvStart_c : EvKind_t := "01";
    constant EvReset_c : EvKind_t := "10";

    type EvKinds_t is array (0 to Events_c - 1) of EvKind_t;

    type TwoProcess_r is record
        D      : std_logic;
        S      : std_logic;
        Active : std_logic;
        First  : std_logic;
        Bits   : std_logic_vector(13 downto 0);
        Remain : natural range 0 to 14;
        Acc    : std_logic;
        DivCnt : natural range 0 to 255;
        SmpD   : std_logic_vector(TxSamples_g - 1 downto 0);
        SmpS   : std_logic_vector(TxSamples_g - 1 downto 0);
    end record;

    signal r, r_next : TwoProcess_r;

    -- Bits of a character, bit 0 is sent first
    type Encoded_t is record
        Bits : std_logic_vector(13 downto 0);
        Len  : natural range 4 to 14;
        Acc  : std_logic;
    end record;

    function encode (
        kind : CharKind_t;
        data : std_logic_vector(7 downto 0);
        acc  : std_logic) return Encoded_t is
        variable Res_v : Encoded_t;
        variable Typ_v : CtrlType_t;
    begin
        Res_v.Bits := (others => '0');
        if kind = KindData_c then
            -- ECSS 5.4.3.1: P 0 D0 .. D7
            Res_v.Bits(0)          := parityBit(acc, '0');
            Res_v.Bits(1)          := '0';
            Res_v.Bits(9 downto 2) := data;
            Res_v.Len              := 10;
            Res_v.Acc              := xorReduce(data);
        elsif kind = KindNull_c or kind = KindBc_c then
            -- ECSS 5.4.3.3: ESC (P 1 1 1) followed by FCT (P 1 0 0) or a data character
            Res_v.Bits(0)          := parityBit(acc, '1');
            Res_v.Bits(3 downto 1) := "111";
            if kind = KindNull_c then
                Res_v.Bits(4)          := parityBit('0', '1');
                Res_v.Bits(7 downto 5) := "001";
                Res_v.Len              := 8;
                Res_v.Acc              := '0';
            else
                Res_v.Bits(4)           := parityBit('0', '0');
                Res_v.Bits(5)           := '0';
                Res_v.Bits(13 downto 6) := data;
                Res_v.Len               := 14;
                Res_v.Acc               := xorReduce(data);
            end if;
        else
            -- ECSS 5.4.3.2: P 1 T0 T1
            if kind = KindEop_c then
                Typ_v := CtrlEop_c;
            elsif kind = KindEep_c then
                Typ_v := CtrlEep_c;
            else
                Typ_v := CtrlFct_c;
            end if;
            Res_v.Bits(0)          := parityBit(acc, '1');
            Res_v.Bits(1)          := '1';
            Res_v.Bits(3 downto 2) := Typ_v;
            Res_v.Len              := 4;
            Res_v.Acc              := Typ_v(0) xor Typ_v(1);
        end if;
        return Res_v;
    end function;

begin

    -- At most two bit boundaries per cycle also at the initial rate
    assert InitDiv_g >= RunDivMin_c
        report "owr_encoding_tx: InitDiv_g below the minimum bit period of the samples per cycle"
        severity failure;

    p_comb : process (all) is
        variable v         : TwoProcess_r;
        variable EncNext_v : Encoded_t;
        variable EncNull_v : Encoded_t;
        variable Enc_v     : Encoded_t;
        variable Div_v     : natural range 1 to 256;
        variable Pos_v     : natural range 0 to 511;
        variable Bit_v     : std_logic;
        variable EvVld_v   : std_logic_vector(Events_c - 1 downto 0);
        variable EvPos_v   : Positions_t;
        variable EvD_v     : std_logic_vector(Events_c - 1 downto 0);
        variable EvS_v     : std_logic_vector(Events_c - 1 downto 0);
        variable EvKind_v  : EvKinds_t;
        variable Act_v     : std_logic;
        variable D_v       : std_logic;
        variable S_v       : std_logic;
        variable Rem_v     : natural range 0 to 14;
        variable First_v   : std_logic;
        variable Take_v    : std_logic;
        variable TakeNul_v : std_logic;
        variable SmpD_v    : std_logic;
        variable SmpS_v    : std_logic;
    begin
        v        := r;
        Char_Ack <= '0';

        -- Bit period of the next bit in samples (ECSS 5.4.10)
        if TxRun = '1' then
            Div_v := maximum(RunDivMin_c, to_integer(unsigned(Cfg_RunDiv)));
        else
            Div_v := InitDiv_g;
        end if;

        -- At most one character is taken per cycle (a character has at least four bits): its encoding after the
        -- previous character, and the first Null after the activation
        EncNext_v := encode(Char_Kind, Char_Data, r.Acc);
        EncNull_v := encode(KindNull_c, Char_Data, '0');
        Enc_v     := EncNext_v;

        -- Transmit Enable de-asserted: the transmitter stops at once and resets data and strobe at the next bit
        -- boundaries
        if TxEnable = '0' then
            v.Active := '0';
            v.Remain := 0;
        end if;

        -- Bit boundaries of this group of samples, their sample positions and kinds, in their order. The positions do
        -- not depend on the characters: once the transmitter is active every boundary is a bit, and before that only
        -- the reset of data and strobe changes them, so the bit timer has no path from the character interface. The
        -- boundary that takes a character follows from the bits left of the current character alone, so the
        -- acknowledge has no path through the encoder either
        Pos_v     := r.DivCnt;
        Act_v     := v.Active;
        D_v       := r.D;
        S_v       := r.S;
        Rem_v     := v.Remain;
        First_v   := v.First;
        Take_v    := '0';
        TakeNul_v := '0';
        EvVld_v   := (others => '0');
        EvPos_v   := (others => 0);
        EvKind_v  := (others => EvReset_c);

        for i in 0 to Events_c - 1 loop
            if Pos_v < TxSamples_g then
                EvVld_v(i) := '1';
                EvPos_v(i) := Pos_v;
                if TxEnable = '1' and Act_v = '1' then
                    EvKind_v(i) := EvBit_c;
                    Pos_v       := Pos_v + Div_v;
                    -- A character of at least four bits: at most one is taken per cycle
                    if Rem_v = 0 then
                        Take_v    := '1';
                        TakeNul_v := First_v;
                        First_v   := '0';
                        Rem_v     := 3;
                    else
                        Rem_v := Rem_v - 1;
                    end if;
                elsif TxEnable = '1' and D_v = '0' and S_v = '0' then
                    -- The first character is taken one sample later
                    EvKind_v(i) := EvStart_c;
                    Act_v       := '1';
                    Pos_v       := Pos_v + 1;
                    First_v     := '1';
                    Rem_v       := 0;
                else
                    EvKind_v(i) := EvReset_c;
                    if S_v = '1' then
                        S_v := '0';
                    elsif D_v = '1' then
                        D_v := '0';
                    end if;
                    Pos_v := Pos_v + Div_v;
                end if;
            end if;
        end loop;

        -- ECSS 5.4.5: the first character after the start is a Null; the presented character is taken only if it is a
        -- Null
        if Take_v = '1' and (TakeNul_v = '0' or Char_Kind = KindNull_c) then
            Char_Ack <= '1';
        end if;

        -- Line levels after each boundary
        EvD_v := (others => '0');
        EvS_v := (others => '0');

        for i in 0 to Events_c - 1 loop
            if EvVld_v(i) = '1' then
                if EvKind_v(i) = EvBit_c then
                    -- Bit boundary
                    if v.Remain = 0 then
                        if v.First = '1' then
                            Enc_v   := EncNull_v;
                            v.First := '0';
                        else
                            Enc_v := EncNext_v;
                        end if;
                        v.Bits   := Enc_v.Bits;
                        v.Remain := Enc_v.Len;
                        v.Acc    := Enc_v.Acc;
                    end if;
                    -- Data-Strobe encoding (ECSS 5.4.4a)
                    Bit_v := v.Bits(0);
                    if Bit_v = v.D then
                        v.S := not v.S;
                    else
                        v.D := Bit_v;
                    end if;
                    v.Bits   := '0' & v.Bits(13 downto 1);
                    v.Remain := v.Remain - 1;
                elsif EvKind_v(i) = EvStart_c then
                    -- Start at a bit boundary after the reset of data and strobe
                    v.Active := '1';
                    v.First  := '1';
                    v.Acc    := '0';
                    v.Remain := 0;
                else
                    -- Controlled reset (ECSS 5.4.4c to e): strobe first, data one bit period later. Transmit Enable
                    -- asserted again before the end of the reset waits for it, and the first transition comes at least
                    -- one bit period after the last reset transition
                    if v.S = '1' then
                        v.S := '0';
                    elsif v.D = '1' then
                        v.D := '0';
                    end if;
                end if;
                EvD_v(i) := v.D;
                EvS_v(i) := v.S;
            end if;
        end loop;

        -- Samples until the first bit boundary of the next group
        if Pos_v >= TxSamples_g then
            v.DivCnt := Pos_v - TxSamples_g;
        else
            v.DivCnt := 0;
        end if;

        -- Line levels of the samples: the levels before the first boundary, from each boundary on its levels
        for k in 0 to TxSamples_g - 1 loop
            SmpD_v := r.D;
            SmpS_v := r.S;

            for i in 0 to Events_c - 1 loop
                if EvVld_v(i) = '1' and k >= EvPos_v(i) then
                    SmpD_v := EvD_v(i);
                    SmpS_v := EvS_v(i);
                end if;
            end loop;

            v.SmpD(k) := SmpD_v;
            v.SmpS(k) := SmpS_v;
        end loop;

        r_next <= v;
    end process;

    Smp_DOut <= r.SmpD;
    Smp_SOut <= r.SmpS;

    p_seq : process (Clk) is
    begin
        if rising_edge(Clk) then
            r <= r_next;
            if Rst = '1' then
                -- Controlled reset (ECSS 5.4.4c): with data and strobe at '1', strobe is reset first and data one
                -- cycle later (the reset lasts several cycles); otherwise both at once
                if r.D = '1' and r.S = '1' then
                    r.D    <= '1';
                    r.S    <= '0';
                    r.SmpD <= (others => '1');
                    r.SmpS <= (others => '0');
                else
                    r.D    <= '0';
                    r.S    <= '0';
                    r.SmpD <= (others => '0');
                    r.SmpS <= (others => '0');
                end if;
                r.Active <= '0';
                r.First  <= '0';
                r.Remain <= 0;
                r.Acc    <= '0';
                r.DivCnt <= 0;
            end if;
        end if;
    end process;

end architecture;
