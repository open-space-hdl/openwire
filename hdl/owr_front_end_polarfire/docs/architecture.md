# owr_front_end_polarfire: Architecture and Design Description

## 1. Structure

![Block diagram of owr_front_end_polarfire: transmit register, transmit gearing OWR_PF_TX, transmit clock
conditioning circuit OWR_PF_TX_CCC with clock training, start logic, reset synchroniser and the DDR input
registers OWR_PF_RX](img/owr_front_end_polarfire_arch.drawio.svg)

## 2. IOD components

`tcl/owr_iod.tcl` creates three Libero SoC components from the official Microchip cores (downloaded by
`download_core` when they are not in the vault):

| Component | Core | Configuration |
| --- | --- | --- |
| `OWR_PF_TX_CCC` | `PF_IOD_TX_CCC` 1.0.131 | Data rate 800 Mb/s, ratio 4, no forwarded clock; PLL from the 50 MHz reference: output 0 the high-speed I/O clock (400 MHz), output 1 `LinkClk` (100 MHz, global); CoreBclkSclkAlign trains the phase of the high-speed I/O clock against `LinkClk` after the lock and pulses `HS_IO_CLK_PAUSE` |
| `OWR_PF_TX` | `PF_IOD_GENERIC_TX` 2.0.117 | `TX_DDRX_B`, ratio 4, two differential outputs, one data bus of eight bits per output (`L0_TXD_DATA` data, `L1_TXD_DATA` strobe), a lane controller and the clock-training IOD that returns `CLK_ALIGN_IOD_RX` to the CCC |
| `OWR_PF_RX` | `PF_IO` 2.0.106 | Differential input, DDR registered (`QR` rising edge, `QF` falling edge) on `LinkClk` |

The script is the only source of the components; the generated files are not part of the repository. Its variables
`owr_pf_data_rate` (default 800) and `owr_pf_ref_freq` (default 50) set the transmit sample rate and the reference
clock; the high-speed I/O clock must be an integer multiple of the reference. Other data rates than the default, for
example 1200 Mb/s (`LinkClk` 150 MHz), are settings of the script whose timing is not verified.

## 3. Start

`Rst` powers the PLL down (`POWERDOWN_N`, from `olo_base_reset_gen` in `RefClk`) and holds the transmit gearing in
reset through `ARST_N` (the lock). After the lock the clock training runs and ends with `CLK_TRAIN_DONE`. A second
`olo_base_reset_gen` in `LinkClk` holds the start logic in reset while `Rst` is set, the PLL is not locked or the
training is not done; after its release a counter waits `SettleCycles_g` cycles and sets `Stat_Ready`, in
simulation 13.1 us after the end of the reset. A loss of lock or a reset clears `Stat_Ready` at once (asynchronous
reset input of the reset generator). The transmit register sends zeros until `Stat_Ready`, so data and strobe stay '0'
from the reset to the first group of the core (FE-PF-04).

## 4. Sample order and latency

Transmit: sample k of a group is fabric bit k of its pin; bit 0 leaves first. Receive: the rising-edge sample (`QR`)
of a `LinkClk` cycle is sample 0, the falling-edge sample (`QF`) sample 1. Measured in TC-FP-01 at `LinkClk` 100 MHz:
a group leaves the pins 35.27 ns after the `LinkClk` edge that presents it to the adapter; a line sample reaches the
group four receive samples after its sampling edge, so `RxLatency_g` = 1. Both latencies are the same after every
start (TC-FP-02, TC-FP-03).

## 5. Clocks and reset

| Clock | Source | Use |
| --- | --- | --- |
| `RefClk` | Clock input of the device | CCC reference |
| High-speed I/O clock | CCC, four times `LinkClk`, phase trained against `LinkClk` | Transmit serialisers |
| `LinkClk` | CCC, global clock | Transmit gearing, receive DDR registers, start logic, `owr_core` |

## 6. Ports

| Signal | Width | Direction | Description |
| --- | --- | --- | --- |
| `SettleCycles_g` | generic | | Cycles from the end of the clock training to `Stat_Ready` (1 to 1024, default 16) |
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
the core. The configuration memory of PolarFire devices is not volatile. The reset generators use triplicated
synchronisers; the start counter and the transmit register rely on the TMR of the synthesis tool.
