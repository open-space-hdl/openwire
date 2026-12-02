# owr_front_end_versal: Specification

## 1. Overview

`owr_front_end_versal` (FE-2) connects the sample-group ports of `owr_core` (`TxSamples_g` = `RxSamples_g` = 2) to
LVDS data and strobe pins of an AMD Versal device. The output DDR register (ODDRE1) of each output pin sends two
samples per `LinkClk` cycle, the input DDR register (IDDRE1) of each input pin takes two samples per cycle. The
primitives belong to the I/O logic of the XPIO and HDIO banks; they are instantiated in RTL and need no IP
generation. `LinkClk` is the clock of the registers; the design that integrates the adapter generates it.

Rates with `LinkClk` = 125 MHz (250 MS/s, the limit of the I/O logic): transmit up to 250 Mb/s (run divider 1),
receive with bit transitions at least 1.2 receive sample periods (4.8 ns) apart.

## 2. Behaviour of the I/O logic

Characterised from the AMD documentation: Versal Adaptive SoC SelectIO Resources Architecture Manual (AM010),
Versal Adaptive SoC Design Guide (UG1273), Versal AI Core Series Data Sheet (DS957) and the Versal libraries guides.

| Item | Behaviour | Consequence for the adapter |
| --- | --- | --- |
| Serialisers | Versal has no ISERDES and OSERDES primitives; serialisation with more than two bits per clock is reserved for the XPHY, which is accessible only through AMD IP | Two samples per cycle with the double data rate registers |
| I/O logic performance (DS957, Table 1) | TX DDR and RX DDR up to 250 Mb/s at VCCINT 0.88 V and 0.80 V, 200 Mb/s at 0.725 V and 0.70 V | `LinkClk` up to 125 MHz (100 MHz at the low voltages) |
| ODDRE1 | SAME_EDGE mode: both data inputs are presented on the rising clock edge; D1 is sent after the rising edge, D2 after the falling edge; SR is an asynchronous reset to SRVAL | Sample 0 on D1, sample 1 on D2; SRVAL '0' |
| IDDRE1 | SAME_EDGE_PIPELINED mode: Q1 (rising-edge sample) and Q2 (falling-edge sample of the same period) are presented together on the rising edge, one cycle later than in SAME_EDGE; R is an asynchronous reset | Sample 0 from Q1, sample 1 from Q2 |
| LVDS15 (DS957) | VODIFF 247 to 454 mV, VOCM 1.0 to 1.32 V, VCCO 1.5 V | Compatible with the LVDS of ECSS 5.3.6; fail-safe biasing of the inputs on the board (ECSS 5.3.6.2.5) |

## 3. Requirements

| ID | Requirement | ECSS |
| --- | --- | --- |
| FE-VE-01 | The adapter shall drive data and strobe as LVDS outputs through ODDRE1 registers and receive data and strobe as LVDS inputs through IDDRE1 registers, two samples per `LinkClk` cycle in each direction, sample 0 first in time. | 5.3.6, 6.4.1, 6.4.2 |
| FE-VE-02 | The adapter shall take and deliver a group in every `LinkClk` cycle with a constant latency; the receive latency in `LinkClk` cycles is the value of `RxLatency_g` of the core. | 5.4.8, 6.4 |
| FE-VE-03 | Data and strobe shall be '0' during a reset of the adapter. | 5.4.4b |

## 4. Configuration

| Parameter | Value | Where |
| --- | --- | --- |
| Device | Versal devices with XPIO or HDIO banks; the primitives exist also in UltraScale and UltraScale+ devices | Constraints of the integrating design |
| I/O standard | LVDS15 in XPIO banks (or the LVDS standard of the bank) | Constraints of the integrating design |
| `LinkClk` | Up to 125 MHz | Clock generation of the integrating design |

| `SimDevice_g` | `SIM_DEVICE` of ODDRE1, default `VERSAL_AI_CORE` (the simulation model; `ULTRASCALE_PLUS` and the other values of the unisim library for other families) | Generic of the adapter |

Integration: `owr_core` with `TxSamples_g` = `RxSamples_g` = 2, `LinkClkFreq_g` = the frequency of `LinkClk`,
`RxLatency_g` = 1 (verification report); `Rst` of the adapter from `olo_base_reset_gen` in `LinkClk`; the inputs are
asynchronous (false path from the pins to the IDDRE1 registers); data and strobe pins of one direction in one bank.
`synth/owr_front_end_versal_top.vhd` shows the connection.
