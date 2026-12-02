# owr_front_end: Architecture and Design Description

## 1. Block diagram

The transmit path crosses the group from `LinkClk` into the transmit sample clock and serialises it; the receive path
synchronises the inputs in the receive sample clock, deserialises them and crosses the group into `LinkClk`.

```text
            LinkClk                 |  TxSmpClk (N x LinkClk)
Smp_DOut, --> olo_base_cc_n2xn ---->|--> olo_base_wconv_xn2n --> output register --> Spw_DOut, Spw_SOut
Smp_SOut      (2N bits)             |    (2N to 2 bits)
                                    |
            LinkClk                 |  RxSmpClk (M x LinkClk)
Smp_DIn,  <-- register <-- olo_base_cc_xn2n <--|-- olo_base_wconv_n2xn <-- olo_intf_sync <-- Spw_DIn, Spw_SIn
Smp_SIn                (2M bits)               |   (2 to 2M bits)          (TMR)
```

## 2. Transmit path

The transmit group is packed into a vector of 2N bits with sample k in bits 2k (data) and 2k + 1 (strobe).
`olo_base_cc_n2xn` (`SyncTmr_g` = true) carries it into `TxSmpClk`, one group per `LinkClk` cycle with `In_Valid` = '1'.
`olo_base_wconv_xn2n` emits the low two bits first, so sample 0 leaves first; it takes the next group in the cycle of
its last output, so the samples follow each other without gap. The output register loads only valid samples and keeps
'0' after reset until the first group arrives (FE-RS-01).

## 3. Receive path

`olo_intf_sync` (`SyncTmr_g` = true, `SyncStages_g` stages) synchronises data and strobe in `RxSmpClk`.
`olo_base_wconv_n2xn` collects M consecutive samples, the first sample in the low bits, and `olo_base_cc_xn2n`
(`SyncTmr_g` = true) carries the group into `LinkClk`. The output register of the group holds zeros until the first
group is valid. The core synchronises the group once more (`owr_encoding_rx`), which adds resolution time and keeps
the receive path of the core identical for every front end.

## 4. Clocks and reset

| Clock | Frequency | Source |
| --- | --- | --- |
| `Clk` (`LinkClk`) | f | PLL of the integrating design |
| `TxSmpClk` | N x f, phase aligned with `Clk` | same PLL |
| `RxSmpClk` | M x f, phase aligned with `Clk` | same PLL |

`Rst` is synchronous to `Clk`. The crossings carry it into the sample clocks (`olo_base_cc_reset` inside
`olo_base_cc_n2xn` and `olo_base_cc_xn2n`), so a reset of `Clk` restarts both directions. `Stat_Ready` is set when the
first transmit group has been taken and the first receive group delivered after the reset; the integrator can hold the
core in reset until then. The Open Logic crossings require different clock frequencies, so N and M are at least 2.

## 5. Ports

| Signal | Width | Direction | Description |
| --- | --- | --- | --- |
| `Clk`, `Rst` | 1 | In | `LinkClk` and its synchronous reset |
| `TxSmpClk`, `RxSmpClk` | 1 | In | Sample clocks |
| `Smp_DOut`, `Smp_SOut` | N | In | Transmit samples of the core, sample 0 first |
| `Smp_DIn`, `Smp_SIn` | M | Out | Receive samples for the core, sample 0 first |
| `Spw_DOut`, `Spw_SOut` | 1 | Out | Data and strobe to the line driver (`TxSmpClk`) |
| `Spw_DIn`, `Spw_SIn` | 1 | In | Data and strobe from the line receiver (asynchronous) |
| `Stat_Ready` | 1 | Out | Groups flow in both directions (`Clk`) |

## 6. Timing

| Item | Value |
| --- | --- |
| Transmit latency | Constant after `Stat_Ready`: crossing and serialiser, measured in TC-FE-01 |
| Receive latency | Constant after `Stat_Ready`: synchroniser, deserialiser and crossing; in whole `LinkClk` cycles beyond a direct asynchronous input 4 for two receive samples, 3 for three to five, 2 for six to ten (`owr_front_end_pkg.frontEndRxLatency`, the value for `RxLatency_g` of the core, checked in TC-FE-02) |
| Sample rate | N x f (transmit), M x f (receive), limited by the fabric flip-flops and the I/O buffers of the target |

## 7. Protection

The synchronisers of the inputs and of the crossings are triplicated with a majority voter; all other registers rely on
the TMR of the synthesis tool. An upset in a shift register changes one sample: a short glitch on the line, handled by
the error detection and recovery of the link.
