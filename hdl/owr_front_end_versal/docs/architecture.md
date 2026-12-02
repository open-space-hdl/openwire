# owr_front_end_versal: Architecture and Design Description

## 1. Structure

```text
                  owr_front_end_versal
               +-------------------------------------------------------------+
Smp_DOut/SOut -+-> order map -> TX data (8 per pin) --+                      |
               |                                      |  owr_aiow (wizard):  +--> Spw_DOutP/N, Spw_SOutP/N (LVDS15)
Smp_DIn/SIn  <-+-- order map <- Data_to_fabric (P) <--+  XPHY + XPLL         +<-- Spw_DInP/N, Spw_SInP/N (LVDS15)
               |                                      |                      +<-- RefClk
LinkClk      <-+-------------- fifo_rd_clk (BUFG) <---+                      |
Stat_Ready   <-+-- start sequence (PHY_RDEN, FIFO_RDEN, intf_rdy, lock)      |
Rst          --+-> olo_base_reset_gen (SyncTmr_g) -> wizard reset            |
               +-------------------------------------------------------------+
```

## 2. Wizard

`tcl/owr_aiow.tcl` creates the Advanced IO Wizard instance `owr_aiow`: asynchronous application, bus direction TX + RX,
custom clock data recovery, serialisation factor 8, four differential LVDS15 pins (transmit data and strobe, receive
data and strobe) in one bank, the XPLL inside the core. The script sets the interface speed and the XPLL input
frequency so that `fifo_rd_clk` = 2 x XPLL clock / 8 equals `LinkClk` and the receive bitslices sample at eight times
`LinkClk`. The script and the parameters it sets are the only source of the wizard; the generated files are not part of
the repository.

## 3. Start sequence

A small state machine in `LinkClk` with a recovery state (`when others`) and the reset from `olo_base_reset_gen`:

| State | Action | Exit |
| --- | --- | --- |
| Reset | Wizard reset, `PHY_RDEN` = '0', `FIFO_RDEN` = '0', outputs '0' | Reset released |
| WaitReady | Wait for the XPLL lock and `intf_rdy` | Both set |
| Enable | `PHY_RDEN` = '1' | `FIFO_EMPTY` = '0' |
| Run | `FIFO_RDEN` = '1' in every cycle, `Stat_Ready` = '1', transmit data written in every cycle | Loss of lock or reset: Reset |

Write and read clocks of the XPHY FIFO come from the same XPLL in the ratio of the serialisation factor, so after the
start the FIFO neither fills nor empties; the state machine keeps reading in every cycle.

## 4. Sample order

The wizard presents the bits of a `fifo_rd_clk` cycle per bitslice in the order of the XPHY; the order map of the
adapter assigns them to sample 0 (earliest) to sample 7 in both directions. The order is fixed by the generated wrapper
and verified at the pins (TC-FV-01). The delay lines of the bitslices keep their reset value: the oversampling
receiver needs no centring of the samples.

## 5. Clocks and reset

| Clock | Source | Use |
| --- | --- | --- |
| `RefClk` | Clock-capable pin of the bank | XPLL reference |
| XPLL clock | XPLL | Capture and serialisation in the XPHY |
| `LinkClk` | `fifo_rd_clk` of the XPLL through a global buffer | Output of the adapter, clock of `owr_core` |

`Rst` is asynchronous; `olo_base_reset_gen` (`SyncTmr_g` = true) brings it into `LinkClk` and stretches it for the
wizard reset.

## 6. Ports

| Signal | Width | Direction | Description |
| --- | --- | --- | --- |
| `Rst` | 1 | In | Asynchronous reset |
| `RefClk` | 1 | In | XPLL reference clock |
| `LinkClk` | 1 | Out | Port clock for `owr_core` |
| `Stat_Ready` | 1 | Out | Groups flow (`LinkClk`) |
| `Smp_DOut`, `Smp_SOut` | 8 | In | Transmit samples of the core |
| `Smp_DIn`, `Smp_SIn` | 8 | Out | Receive samples for the core |
| `Spw_DOutP`, `Spw_DOutN`, `Spw_SOutP`, `Spw_SOutN` | 1 | Out | LVDS15 outputs |
| `Spw_DInP`, `Spw_DInN`, `Spw_SInP`, `Spw_SInN` | 1 | In | LVDS15 inputs |

## 7. Protection

The XPHY, its FIFO and the XPLL are vendor blocks without triplication. An upset in them changes samples (a short
glitch on the line, handled by the error detection and recovery of the link) or stops the clock (loss of lock: reset of
the core, link restart). Configuration memory upsets are handled by the scrubbing of the device configuration. The
start sequence and the order map rely on the TMR of the synthesis tool; the start sequence has a recovery state.
