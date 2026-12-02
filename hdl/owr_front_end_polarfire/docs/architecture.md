# owr_front_end_polarfire: Architecture and Design Description

## 1. Structure

```text
                  owr_front_end_polarfire
               +--------------------------------------------------------------+
Smp_DOut/SOut -+-> order map -> TX_DATA (8 per pin) -> IOD TX_DDRX_B, ratio 4 -+--> Spw_DOutP/N, Spw_SOutP/N (LVDS)
               |                                       ^ HS_IO_CLK            |
               |                                 CCC --+-- TX fabric clock ---+--> LinkClk
Smp_DIn/SIn  <-+-- order map <- DDR input registers (PF_IO, LinkClk) <--------+<-- Spw_DInP/N, Spw_SInP/N (LVDS)
Stat_Ready   <-+-- start sequence (lock, HS_IO_CLK_PAUSE, ARST_N)             |<-- RefClk
Rst          --+-> olo_base_reset_gen (SyncTmr_g)                             |
               +--------------------------------------------------------------+
```

## 2. IOD components

`tcl/owr_iod.tcl` creates the Libero components: the IOD generic transmit interface (`TX_DDRX_B`, no forwarded clock,
ratio 4, two differential outputs) with its CCC, and two differential inputs with DDR registers (`PF_IO`). The script is
the only source of the components; the generated files are not part of the repository.

## 3. Start sequence

A state machine in `LinkClk` with a recovery state (`when others`) and the reset from `olo_base_reset_gen`:

| State | Action | Exit |
| --- | --- | --- |
| Reset | `ARST_N` active, outputs '0' | Reset released |
| WaitLock | Wait for the CCC lock | Locked |
| Pause | Toggle `HS_IO_CLK_PAUSE`, then wait 16 cycles (the IOD accepts transmit data 5 to 10 cycles after the pause) | Count reached |
| Run | `Stat_Ready` = '1', transmit groups written in every cycle | Loss of lock or reset: Reset |

The receive DDR registers run on `LinkClk` and need no start; their samples are passed from the first cycle, the core
is held in reset until `Stat_Ready`.

## 4. Sample order

Transmit: the eight fabric bits of a pin are mapped so that sample 0 leaves first. Receive: the rising-edge sample of
a `LinkClk` cycle is sample 0, the falling-edge sample is sample 1. Both maps are verified at the pins (TC-FP-01).

## 5. Clocks and reset

| Clock | Source | Use |
| --- | --- | --- |
| `RefClk` | Clock input of the device | CCC reference |
| High-speed I/O clock | CCC, four times `LinkClk` | Transmit serialisers |
| `LinkClk` | CCC, global clock | Transmit gearing, receive DDR registers, `owr_core` |

## 6. Ports

| Signal | Width | Direction | Description |
| --- | --- | --- | --- |
| `Rst` | 1 | In | Asynchronous reset |
| `RefClk` | 1 | In | CCC reference clock |
| `LinkClk` | 1 | Out | Port clock for `owr_core` |
| `Stat_Ready` | 1 | Out | Groups flow (`LinkClk`) |
| `Smp_DOut`, `Smp_SOut` | 8 | In | Transmit samples of the core |
| `Smp_DIn`, `Smp_SIn` | 2 | Out | Receive samples for the core |
| `Spw_DOutP`, `Spw_DOutN`, `Spw_SOutP`, `Spw_SOutN` | 1 | Out | LVDS outputs |
| `Spw_DInP`, `Spw_DInN`, `Spw_SInP`, `Spw_SInN` | 1 | In | LVDS inputs |

## 7. Protection

The IOD and the CCC are vendor blocks without triplication. An upset in the gearing or the DDR registers changes
samples (a short glitch on the line, handled by the error detection and recovery of the link); a loss of lock resets
the core. The configuration memory of PolarFire devices is not volatile. The start sequence and the order maps rely on
the TMR of the synthesis tool; the start sequence has a recovery state.
