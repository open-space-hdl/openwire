---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Testbench of owr_core on the PolarFire front-end adapter (FE-3) with the PolarFire simulation
-- library: link start at the initial rate, packets at the fastest rates of both cores, a line cut.
--
-- Documentation: hdl/owr_front_end_polarfire/docs/verification_plan.md

---------------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;
    use ieee.numeric_std.all;

library uvvm_util;
    context uvvm_util.uvvm_util_context;

library uvvm_vvc_framework;
    use uvvm_vvc_framework.ti_vvc_framework_support_pkg.all;

library bitvis_vip_axilite;
    context bitvis_vip_axilite.vvc_context;

library bitvis_vip_axistream;
    context bitvis_vip_axistream.vvc_context;

library vunit_lib;
    context vunit_lib.vunit_run_context;

library work;
    use work.owr_pkg.all;
    use work.owr_regs_pkg.all;
    use work.owr_tb_pkg.all;
    use work.owr_core_tb_pkg.all;

---------------------------------------------------------------------------------------------------
-- Entity
---------------------------------------------------------------------------------------------------
entity owr_front_end_polarfire_core_tb is
    generic (
        runner_cfg : string
    );
end entity;

---------------------------------------------------------------------------------------------------
-- Architecture
---------------------------------------------------------------------------------------------------
architecture sim of owr_front_end_polarfire_core_tb is

    constant A_c : natural := 0;
    constant B_c : natural := 1;

    -- Run dividers: A in transmit samples of 1.25 ns (4: 200 Mb/s, 8: 100 Mb/s); B in cycles of 2.5 ns (3: 133 Mb/s,
    -- the fastest rate that the two receive samples of A at 100 MHz decode: at least 6 ns)
    constant DivAFast_c : natural := 4;
    constant DivASlow_c : natural := 8;
    constant DivB_c     : natural := 3;

    signal Rst      : std_logic := '1';
    signal ReadyA   : std_logic;
    signal UserClkA : std_logic;
    signal UserClkB : std_logic;
    signal Cut      : std_logic := '0';
    signal Arm      : std_logic := '0';
    signal BitMin   : time;
    signal BitMax   : time;
    signal BitCount : natural;

begin

    test_runner_watchdog(runner, 50 ms);

    p_main : process is
        -- Packets in each direction at the fastest rates
        constant Packets_c : positive := 20;
        variable Data_v    : std_logic_vector(31 downto 0);

        procedure regWrite (
            core : natural;
            addr : natural;
            data : std_logic_vector(31 downto 0)) is
        begin
            axilite_write(AXILITE_VVCT, core, to_unsigned(addr, 8), data, "write 0x" & to_hstring(to_unsigned(addr, 8)));
            await_completion(AXILITE_VVCT, core, 100 us);
        end procedure;

        procedure regRead (
            core :     natural;
            addr :     natural;
            data : out std_logic_vector(31 downto 0)) is
            variable Cmd_v    : natural;
            variable Result_v : bitvis_vip_axilite.vvc_cmd_pkg.t_vvc_result;
        begin
            axilite_read(AXILITE_VVCT, core, to_unsigned(addr, 8), "read");
            Cmd_v := get_last_received_cmd_idx(AXILITE_VVCT, core);
            await_completion(AXILITE_VVCT, core, 100 us);
            fetch_result(AXILITE_VVCT, core, Cmd_v, Result_v, "fetch");
            data  := Result_v(31 downto 0);
        end procedure;

        procedure regCheck (
            core : natural;
            addr : natural;
            data : std_logic_vector(31 downto 0);
            msg  : string) is
        begin
            axilite_check(AXILITE_VVCT, core, to_unsigned(addr, 8), data, msg);
            await_completion(AXILITE_VVCT, core, 100 us);
        end procedure;

        -- Polls PORT_STATUS until the link state is reached
        procedure waitState (
            core    : natural;
            state   : LinkState_t;
            timeout : time;
            msg     : string) is
            variable End_v  : time;
            variable Data_v : std_logic_vector(31 downto 0);
        begin
            End_v := now + timeout;

            loop
                regRead(core, RegPortStatus_c, Data_v);
                exit when Data_v(2 downto 0) = state or now > End_v;
                wait for 1 us;
            end loop;

            check_value(Data_v(2 downto 0), state, error, msg & ": link state");
        end procedure;

        -- Packets of 0 to 300 bytes in both directions at the same time
        procedure sendPacketsBoth (
            n     : natural;
            first : natural) is
        begin

            for i in 0 to n - 1 loop
                axistream_transmit(AXISTREAM_VVCT, VvcATx_c, owrCountPacket((i * 61 + first) mod 301, i + first),
                                   "A to B");
                axistream_expect(AXISTREAM_VVCT, VvcBRx_c, owrCountPacket((i * 61 + first) mod 301, i + first),
                                 "A to B");
                axistream_transmit(AXISTREAM_VVCT, VvcBTx_c, owrCountPacket((i * 37 + first) mod 301, i + first + 7),
                                   "B to A");
                axistream_expect(AXISTREAM_VVCT, VvcARx_c, owrCountPacket((i * 37 + first) mod 301, i + first + 7),
                                 "B to A");
            end loop;

            await_completion(AXISTREAM_VVCT, VvcBRx_c, 20 ms, "A to B");
            await_completion(AXISTREAM_VVCT, VvcARx_c, 20 ms, "B to A");
        end procedure;

    -- Comment for the style checker: procedures above, statements below
    begin
        test_runner_setup(runner, runner_cfg);
        await_uvvm_initialization(VOID);
        disable_log_msg(ALL_MESSAGES);
        enable_log_msg(ID_SEQUENCER);
        enable_log_msg(ID_LOG_HDR);

        while test_suite loop

            Rst <= '1';
            wait for 2 us;
            Rst <= '0';
            await_value(ReadyA, '1', 0 ns, 100 us, error, "adapter of A ready");

            if run("test_core_link") then
                -- TC-FP-04
                regCheck(A_c, RegFrontEnd_c, x"00000208", "FRONT_END of A");
                -- Link start: A with LinkStart, B with AutoStart; the initial bit period of A at the pins
                regWrite(A_c, RegLinkSpeed_c, std_logic_vector(to_unsigned(DivAFast_c, 32)));
                regWrite(B_c, RegLinkSpeed_c, std_logic_vector(to_unsigned(DivB_c, 32)));
                regWrite(B_c, RegPortCtrl_c, x"00000038");
                Arm <= '1';
                regWrite(A_c, RegPortCtrl_c, x"00000034");
                Arm <= '0';
                waitState(A_c, StateRun_c, 200 us, "core A");
                waitState(B_c, StateRun_c, 50 us, "core B");
                check_value(BitCount > 0, error, "bit periods of A measured");
                check_value(BitMin >= 90 ns and BitMax <= 110 ns, error, "initial bit period of A at the pins " &
                            "between 90 and 110 ns (" & to_string(BitMin) & " to " & to_string(BitMax) & ")");
                -- A at 200 Mb/s, B at 133 Mb/s
                sendPacketsBoth(Packets_c, 0);
                regCheck(A_c, RegErrors_c, x"00000000", "no error at A, 200 Mb/s");
                regCheck(B_c, RegErrors_c, x"00000000", "no error at B, 200 Mb/s");
                -- A at 100 Mb/s
                regWrite(A_c, RegLinkSpeed_c, std_logic_vector(to_unsigned(DivASlow_c, 32)));
                sendPacketsBoth(10, 100);
                regCheck(A_c, RegErrors_c, x"00000000", "no error at A, 100 Mb/s");
                regCheck(B_c, RegErrors_c, x"00000000", "no error at B, 100 Mb/s");
                regCheck(A_c, RegLinkCounts_c, x"00000001", "one link start of A");
                -- Line cut: both cores detect the disconnect and start again
                Cut <= '1';
                wait for 3 us;
                regRead(A_c, RegErrors_c, Data_v);
                check_value(Data_v(ErrorsDisconnect_c), '1', error, "disconnect error at A");
                Cut <= '0';
                waitState(A_c, StateRun_c, 200 us, "A after the cut");
                waitState(B_c, StateRun_c, 50 us, "B after the cut");
                sendPacketsBoth(5, 200);
            end if;

        end loop;

        owrTestEnd(runner);
    end process;

    i_th : entity work.owr_front_end_polarfire_core_th
        port map (
            Rst      => Rst,
            ReadyA   => ReadyA,
            UserClkA => UserClkA,
            UserClkB => UserClkB,
            Cut      => Cut,
            Arm      => Arm,
            BitMin   => BitMin,
            BitMax   => BitMax,
            BitCount => BitCount
        );

end architecture;
