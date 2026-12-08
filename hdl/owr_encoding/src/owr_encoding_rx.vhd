---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- SpaceWire receiver (EN-2): samples the Data-Strobe signals as groups of RxSamples_g samples per clock
-- cycle, recovers up to three bits per cycle, detects the first Null, decodes characters and control
-- codes and detects parity errors, ESC errors and disconnects (ECSS-E-ST-50-12C Rev.1 clauses 5.4.2 to
-- 5.4.9). A character is passed only after the parity bit of the next character has been checked.
--
-- Documentation: hdl/owr_encoding/docs/architecture.md

---------------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;
    use ieee.numeric_std.all;

library olo;

library work;
    use work.owr_pkg.all;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_encoding_rx is
    generic (
        DisconnectCycles_g : positive               := 83;
        SyncStages_g       : positive range 2 to 4  := 2;
        RxSamples_g        : positive range 1 to 10 := 1
    );
    port (
        Clk           : in    std_logic;
        Rst           : in    std_logic;
        -- Control from the link state machine
        RxEnable      : in    std_logic;
        -- Data and strobe: one group of samples per cycle, sample 0 first (asynchronous for one sample)
        Smp_DIn       : in    std_logic_vector(RxSamples_g - 1 downto 0);
        Smp_SIn       : in    std_logic_vector(RxSamples_g - 1 downto 0);
        -- Received characters and control codes (one-cycle events)
        Char_Valid    : out   std_logic;
        Char_Kind     : out   CharKind_t;
        Char_Data     : out   std_logic_vector(7 downto 0);
        -- Status
        Rx_GotNull    : out   std_logic;
        Rx_ParityErr  : out   std_logic;
        Rx_EscErr     : out   std_logic;
        Rx_Disconnect : out   std_logic
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture rtl of owr_encoding_rx is

    -- Bits decoded per cycle: three at most, so that at most one data-control flag falls into a cycle
    constant Bits_c : positive := minimum(RxSamples_g, 3);

    -- Bit 8 is received first: ESC (0 1 1 1), FCT (0 1 0 0), parity bit of the next character (0)
    constant NullPattern_c : std_logic_vector(8 downto 0) := "011101000";

    type Phase_t is (Parity_s, Flag_s, Bits_s);

    -- Character waiting for the parity check of the next character
    type Pending_t is (None_s, Data_s, Fct_s, Eop_s, Eep_s, Esc_s);

    type TwoProcess_r is record
        PrevD     : std_logic;
        PrevS     : std_logic;
        FirstEdge : std_logic;
        TimeCnt   : natural range 0 to DisconnectCycles_g;
        GotNull   : std_logic;
        Halted    : std_logic;
        Window    : std_logic_vector(8 downto 0);
        Phase     : Phase_t;
        Par       : std_logic;
        Flag      : std_logic;
        BitCnt    : natural range 0 to 7;
        Bits      : std_logic_vector(7 downto 0);
        Acc       : std_logic;
        PrevAcc   : std_logic;
        Pending   : Pending_t;
        PendData  : std_logic_vector(7 downto 0);
        EscSeen   : std_logic;
        OutValid  : std_logic;
        OutKind   : CharKind_t;
        OutData   : std_logic_vector(7 downto 0);
        ParErr    : std_logic;
        EscErr    : std_logic;
        Disc      : std_logic;
    end record;

    signal r, r_next : TwoProcess_r;

    signal DSync : std_logic_vector(RxSamples_g - 1 downto 0);
    signal SSync : std_logic_vector(RxSamples_g - 1 downto 0);

begin

    -- TMR synchroniser of the samples: asynchronous inputs for one sample per cycle, the outputs of the
    -- deserialiser of a front end otherwise
    b_sync : block is
        signal Async : std_logic_vector(2 * RxSamples_g - 1 downto 0);
        signal Sync  : std_logic_vector(2 * RxSamples_g - 1 downto 0);
    begin
        Async <= Smp_SIn & Smp_DIn;

        i_sync : entity olo.olo_intf_sync
            generic map (
                Width_g      => 2 * RxSamples_g,
                SyncStages_g => SyncStages_g,
                SyncTmr_g    => true
            )
            port map (
                Clk       => Clk,
                Rst       => Rst,
                DataAsync => Async,
                DataSync  => Sync
            );

        DSync <= Sync(RxSamples_g - 1 downto 0);
        SSync <= Sync(2 * RxSamples_g - 1 downto RxSamples_g);
    end block;

    p_comb : process (all) is
        variable v        : TwoProcess_r;
        variable Edge_v   : boolean;
        variable Cnt_v    : natural range 0 to Bits_c + 1;
        variable BitVld_v : std_logic_vector(Bits_c - 1 downto 0);
        variable BitVal_v : std_logic_vector(Bits_c - 1 downto 0);
        variable PrevD_v  : std_logic;
        variable PrevS_v  : std_logic;
        variable Kind_v   : Pending_t;
        variable Typ_v    : CtrlType_t;

        -- Releases the pending character after its parity has been checked (reads the copy of the registers in v,
        -- which the bit step has not changed before the call)
        procedure releasePending is
        begin
            if v.Pending = Esc_s then
                if v.EscSeen = '1' then
                    -- ECSS 5.4.9: ESC followed by ESC
                    v.EscErr := '1';
                    v.Halted := '1';
                else
                    v.EscSeen := '1';
                end if;
            elsif v.Pending /= None_s then
                v.OutValid := '1';
                v.OutData  := v.PendData;
                if v.EscSeen = '1' then
                    v.EscSeen := '0';
                    if v.Pending = Fct_s then
                        v.OutKind := KindNull_c;
                    elsif v.Pending = Data_s then
                        v.OutKind := KindBc_c;
                    else
                        -- ECSS 5.4.9: ESC followed by EOP or EEP
                        v.OutValid := '0';
                        v.EscErr   := '1';
                        v.Halted   := '1';
                    end if;
                else

                    case v.Pending is

                        when Fct_s =>
                            v.OutKind := KindFct_c;

                        when Eop_s =>
                            v.OutKind := KindEop_c;

                        when Eep_s =>
                            v.OutKind := KindEep_c;

                        when others =>
                            v.OutKind := KindData_c;

                    end case;

                end if;
            end if;
            v.Pending := None_s;
        end procedure;

        -- One recovered bit: Null detection before gotNull, character decoding after it (ECSS 5.4.3, 5.4.6, 5.4.7)
        procedure stepBit (
            bitVal : std_logic) is
        begin
            if v.GotNull = '0' then
                -- Null detection (ECSS 5.4.6)
                v.Window := v.Window(7 downto 0) & bitVal;
                if v.Window = NullPattern_c then
                    v.GotNull := '1';
                    v.Par     := bitVal;
                    v.PrevAcc := '0';
                    v.Phase   := Flag_s;
                    v.Pending := None_s;
                    v.EscSeen := '0';
                end if;
            else

                case v.Phase is

                    when Parity_s =>
                        v.Par   := bitVal;
                        v.Phase := Flag_s;

                    when Flag_s =>
                        v.Flag := bitVal;
                        if (v.Par xor bitVal xor v.PrevAcc) /= '1' then
                            -- Parity error (ECSS 5.4.7): the pending character is not passed
                            v.ParErr  := '1';
                            v.Halted  := '1';
                            v.Pending := None_s;
                        else
                            releasePending;
                            v.BitCnt := 0;
                            v.Acc    := '0';
                            v.Bits   := (others => '0');
                            v.Phase  := Bits_s;
                        end if;

                    when Bits_s =>
                        v.Bits(v.BitCnt) := bitVal;
                        v.Acc            := v.Acc xor bitVal;
                        if (v.Flag = '1' and v.BitCnt = 1) or v.BitCnt = 7 then
                            -- Character complete: pending until the next parity check
                            v.PrevAcc  := v.Acc;
                            v.PendData := v.Bits;
                            v.Phase    := Parity_s;
                            if v.Flag = '0' then
                                Kind_v := Data_s;
                            else
                                Typ_v := v.Bits(1 downto 0);
                                if Typ_v = CtrlFct_c then
                                    Kind_v := Fct_s;
                                elsif Typ_v = CtrlEop_c then
                                    Kind_v := Eop_s;
                                elsif Typ_v = CtrlEep_c then
                                    Kind_v := Eep_s;
                                else
                                    Kind_v := Esc_s;
                                end if;
                            end if;
                            v.Pending := Kind_v;
                        else
                            v.BitCnt := v.BitCnt + 1;
                        end if;

                    -- Recovery state for an illegal state
                    -- coverage off
                    when others =>
                        v.Phase := Parity_s;
                    -- coverage on

                end case;

            end if;
        end procedure;

    -- Comment for the style checker: procedures above, statements below
    begin
        v := r;

        -- Events last one cycle
        v.OutValid := '0';
        v.ParErr   := '0';
        v.EscErr   := '0';
        v.Disc     := '0';

        -- Bit recovery (ECSS 5.4.4): a bit on every change of data XOR strobe between two consecutive samples, the
        -- last sample of the previous group included; the first Bits_c bits of the group are decoded
        Edge_v   := false;
        Cnt_v    := 0;
        BitVld_v := (others => '0');
        BitVal_v := (others => '0');
        PrevD_v  := r.PrevD;
        PrevS_v  := r.PrevS;

        for k in 0 to RxSamples_g - 1 loop
            if DSync(k) /= PrevD_v or SSync(k) /= PrevS_v then
                Edge_v := true;
            end if;
            if (DSync(k) xor SSync(k)) /= (PrevD_v xor PrevS_v) then
                if Cnt_v < Bits_c then
                    BitVld_v(Cnt_v) := '1';
                    BitVal_v(Cnt_v) := DSync(k);
                end if;
                if Cnt_v <= Bits_c then
                    Cnt_v := Cnt_v + 1;
                end if;
            end if;
            PrevD_v := DSync(k);
            PrevS_v := SSync(k);
        end loop;

        v.PrevD := PrevD_v;
        v.PrevS := PrevS_v;

        if RxEnable = '0' then
            -- Receiver reset (ECSS 5.4.2e.2); gotNull is cleared only here (ECSS 5.4.6b)
            v.FirstEdge := '0';
            v.TimeCnt   := 0;
            v.GotNull   := '0';
            v.Halted    := '0';
            v.Window    := (others => '1');
            v.Pending   := None_s;
            v.EscSeen   := '0';
        elsif r.Halted = '0' then

            -- Disconnect (ECSS 5.4.8): enabled by the first edge after the receiver is enabled
            if Edge_v then
                v.FirstEdge := '1';
                v.TimeCnt   := 0;
            elsif r.FirstEdge = '1' then
                if r.TimeCnt = DisconnectCycles_g - 1 then
                    v.Disc   := '1';
                    v.Halted := '1';
                else
                    v.TimeCnt := r.TimeCnt + 1;
                end if;
            end if;

            if Cnt_v > Bits_c and v.Halted = '0' then
                -- More bit transitions in the group than the receiver decodes in a cycle (only with more than three
                -- samples per cycle): a receive error in the received symbols (ECSS 5.4.2f.2), reported as a parity
                -- error, the pending character is not passed; before gotNull the search for the Null restarts
                if v.GotNull = '1' then
                    v.ParErr  := '1';
                    v.Halted  := '1';
                    v.Pending := None_s;
                else
                    v.Window := (others => '1');
                end if;
            else

                for i in 0 to Bits_c - 1 loop
                    if BitVld_v(i) = '1' and v.Halted = '0' then
                        stepBit(BitVal_v(i));
                    end if;
                end loop;

            end if;
        end if;

        r_next <= v;
    end process;

    Char_Valid    <= r.OutValid;
    Char_Kind     <= r.OutKind;
    Char_Data     <= r.OutData;
    Rx_GotNull    <= r.GotNull;
    Rx_ParityErr  <= r.ParErr;
    Rx_EscErr     <= r.EscErr;
    Rx_Disconnect <= r.Disc;

    p_seq : process (Clk) is
    begin
        if rising_edge(Clk) then
            r <= r_next;
            if Rst = '1' then
                r.PrevD     <= '0';
                r.PrevS     <= '0';
                r.FirstEdge <= '0';
                r.TimeCnt   <= 0;
                r.GotNull   <= '0';
                r.Halted    <= '0';
                r.Window    <= (others => '1');
                r.Phase     <= Parity_s;
                r.Pending   <= None_s;
                r.EscSeen   <= '0';
                r.OutValid  <= '0';
                r.ParErr    <= '0';
                r.EscErr    <= '0';
                r.Disc      <= '0';
            end if;
        end if;
    end process;

end architecture;
