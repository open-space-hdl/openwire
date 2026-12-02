# owr_front_end: Specification

## 1. Overview

`owr_front_end` (FE-1) connects the sample-group ports of `owr_core` to single-ended data and strobe signals for the
I/O buffers of the target. It serialises the `TxSamples_g` transmit samples of every `LinkClk` cycle at the transmit
sample clock and deserialises the inputs at the receive sample clock into groups of `RxSamples_g` samples. It is
technology independent: shift registers and Open Logic crossings in fabric flip-flops. The sample clocks are
phase-aligned integer multiples of `LinkClk` from one PLL of the integrating design.

The front end is used with two or more samples per cycle; with one sample per cycle the core drives and samples the
line itself.

## 2. Requirements

### 2.1 Interfaces

| ID | Requirement | ECSS |
| --- | --- | --- |
| FE-IF-01 | The front end shall serialise the `TxSamples_g` transmit samples of every `LinkClk` cycle onto the single-ended data and strobe outputs at the transmit sample clock (`TxSamples_g` times `LinkClk`), sample 0 first, from flip-flops. | 5.2.8f, 6.4.1 |
| FE-IF-02 | The front end shall sample the data and strobe inputs at the receive sample clock (`RxSamples_g` times `LinkClk`) through a triplicated synchroniser and deliver `RxSamples_g` samples per `LinkClk` cycle, sample 0 the earliest. | 5.2.8g, 6.4.2 |
| FE-IF-03 | After reset the front end shall take and deliver a group in every `LinkClk` cycle, without gap or repetition, with a constant latency in both directions; it shall indicate this with `Stat_Ready`. | 6.4 |

### 2.2 Reset

| ID | Requirement | ECSS |
| --- | --- | --- |
| FE-RS-01 | Data and strobe outputs shall be '0' from reset until the first transmit group of the core; a reset shall restart both directions, and the receive group shall be '0' until the first samples of the line arrive. | 5.4.4b |

### 2.3 Configuration

| ID | Requirement | ECSS |
| --- | --- | --- |
| FE-CF-01 | The elaboration shall stop when `TxSamples_g` or `RxSamples_g` is outside 2 to 10. | none |

## 3. Error conditions

| Condition | Detection | Response |
| --- | --- | --- |
| Sample clocks not phase aligned or not the integer multiple | Not detectable by the front end | Integration constraint (section 4); groups would be lost or repeated |
| Glitch or upset in a synchroniser chain | Majority voter of the triplicated synchroniser | Masked |
| Upset in a shift register of the serialiser or deserialiser | Not detected | One wrong sample: a short glitch on the line, detected by the receiver of the far end or of the core as a line error |

## 4. Configuration parameters

| Generic | Default | Range | Description |
| --- | --- | --- | --- |
| `TxSamples_g` | 4 | 2 to 10 | Transmit samples per `LinkClk` cycle; the transmit sample clock is this multiple of `LinkClk` |
| `RxSamples_g` | 4 | 2 to 10 | Receive samples per `LinkClk` cycle; the receive sample clock is this multiple of `LinkClk` |
| `SyncStages_g` | 2 | 2 to 4 | Synchroniser stages of the inputs in the receive sample clock |

Integration constraints: the sample clocks and `LinkClk` come from one PLL, phase aligned, with the exact integer
ratios; the inputs are asynchronous (`set_false_path` from `Spw_DIn`, `Spw_SIn`); the output flip-flops are placed in
the I/O blocks; the receive latency measured in TC-FE-02 is the value of `RxLatency_g` of the core.
