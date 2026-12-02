# owr_front_end_versal: Architecture and Design Description

## 1. Structure

```text
                     owr_front_end_versal
               +-------------------------------------------------+
Smp_DOut(1:0) -+-> ODDRE1 (D1 = sample 0, D2 = sample 1) -> OBUFDS -+--> Spw_DOutP/N
Smp_SOut(1:0) -+-> ODDRE1                                -> OBUFDS -+--> Spw_SOutP/N
Smp_DIn(1:0)  <-+-- IDDRE1 (Q1 = sample 0, Q2 = sample 1) <- IBUFDS <-+--- Spw_DInP/N
Smp_SIn(1:0)  <-+-- IDDRE1                                <- IBUFDS <-+--- Spw_SInP/N
Clk, Rst      --+-> C of all registers, asynchronous resets          |
               +-------------------------------------------------+
```

## 2. Transmit

Each output has an ODDRE1 in SAME_EDGE mode clocked by `Clk`: D1 carries sample 0 and is sent after the rising edge,
D2 carries sample 1 and is sent after the falling edge. The sample group from the core comes from flip-flops in
`Clk`. `Rst` drives the asynchronous reset SR (SRVAL '0'), so data and strobe are '0' during a reset (ECSS 5.4.4b).
OBUFDS drives the LVDS pair.

## 3. Receive

IBUFDS receives each LVDS pair. Each input has an IDDRE1 in SAME_EDGE_PIPELINED mode clocked by `Clk` (CB with the
local inversion of the same clock): Q1, the sample of the rising edge, is sample 0, Q2, the sample of the following
falling edge, is sample 1, both presented together on a rising edge. The core synchronises the group in its
triplicated synchroniser. `Rst` drives the asynchronous reset R.

## 4. Clocks and reset

| Clock | Source | Use |
| --- | --- | --- |
| `Clk` (`LinkClk`) | Clock generation of the integrating design, global buffer | ODDRE1, IDDRE1, `owr_core` |

`Rst` is the reset of `LinkClk` (synchronous release, for example from `olo_base_reset_gen`).

## 5. Ports

| Signal | Width | Direction | Description |
| --- | --- | --- | --- |
| `Clk`, `Rst` | 1 | In | `LinkClk` and its reset |
| `Smp_DOut`, `Smp_SOut` | 2 | In | Transmit samples of the core |
| `Smp_DIn`, `Smp_SIn` | 2 | Out | Receive samples for the core |
| `Spw_DOutP`, `Spw_DOutN`, `Spw_SOutP`, `Spw_SOutN` | 1 | Out | LVDS outputs |
| `Spw_DInP`, `Spw_DInN`, `Spw_SInP`, `Spw_SInN` | 1 | In | LVDS inputs |

## 6. Protection

The I/O logic registers and the buffers are vendor primitives without triplication. An upset in them changes one
sample: a short glitch on the line, handled by the error detection and recovery of the link. Configuration memory
upsets are handled by the scrubbing of the device configuration.
