---------------------------------------------------------------------------------------------------
-- Copyright (c) 2026 by Julian Schneider
-- Authors: Julian Schneider
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Description
---------------------------------------------------------------------------------------------------
-- Constants of the generic front end owr_front_end: the receive latency for the generic RxLatency_g of
-- owr_core.
--
-- Documentation: hdl/owr_front_end/docs/architecture.md

---------------------------------------------------------------------------------------------------
-- Package Header
---------------------------------------------------------------------------------------------------
package owr_front_end_pkg is

    -- Receive latency of owr_front_end in LinkClk cycles beyond a direct asynchronous input (whole cycles, the
    -- fraction of a cycle stays within the tolerance of the disconnect time): the value of RxLatency_g of owr_core
    -- for RxSamples_g samples per cycle
    function frontEndRxLatency (rxSamples : positive) return natural;

end package;

---------------------------------------------------------------------------------------------------
-- Package Body
---------------------------------------------------------------------------------------------------
package body owr_front_end_pkg is

    function frontEndRxLatency (rxSamples : positive) return natural is
    begin
        if rxSamples <= 2 then
            return 4;
        elsif rxSamples <= 5 then
            return 3;
        end if;
        return 2;
    end function;

end package body;
