# owr_encoding: Specification

## 1. Overview

`owr_encoding` is the Encoding layer of OpenWire (ECSS-E-ST-50-12C Rev.1 clause 5.4). It encodes the characters and
control codes of the Data Link layer into symbols with odd parity, serialises them and drives the data and strobe
signals; in the other direction it samples the data and strobe signals, recovers the bit stream, detects the first
Null and decodes the characters, and reports parity errors, ESC errors and disconnects.

The data and strobe signals are exchanged as groups of line samples: `TxSamples_g` transmit samples and
`RxSamples_g` receive samples per clock cycle, sample 0 first in time. With one sample per cycle the samples are the
single-ended line signals; with several samples per cycle a front end (`owr_front_end` or a front-end adapter of the
target) serialises and deserialises them at a multiple of the clock.

| Block | Entity | Function |
| --- | --- | --- |
| EN-1 | `owr_encoding_tx` | Transmitter: encoding, parity, serialisation, Data-Strobe encoding into sample groups, first Null, controlled reset, bit rate |
| EN-2 | `owr_encoding_rx` | Receiver: sampling Data-Strobe decoder on sample groups, de-serialisation, Null detection, decoding, parity, ESC and disconnect errors |
| EN-3 | `owr_encoding` | Port loopback and the connection of EN-1 and EN-2 |

All blocks run in `LinkClk`. With one receive sample per cycle the data and strobe inputs are asynchronous to
`LinkClk`; with several they come from a front end, synchronous to `LinkClk`.

## 2. Requirements

### 2.1 Interfaces

| ID | Requirement | ECSS |
| --- | --- | --- |
| EN-IF-01 | The Encoding layer shall take one character or control code (Null, FCT, data character, EOP, EEP, broadcast code) from the Data Link layer at the end of every transmitted character while Transmit Enable is asserted, and acknowledge it with a one-cycle pulse. | 5.2.4a.1, b, 5.5.2b, 6.3.1.2 |
| EN-IF-02 | The Encoding layer shall pass every received character and control code to the Data Link layer as a one-cycle event with its kind and data, and report parity errors, ESC errors and disconnects as one-cycle events and gotNull as a level. | 5.2.4a.2, 5.4.2f, 5.5.2c, 6.3.2.2, 6.3.2.4 to 6.3.2.6 |
| EN-IF-03 | The Encoding layer shall be controlled by the Transmit Enable and Receive Enable flags: Transmit Enable enables the transmitter and resets it when de-asserted, Receive Enable enables the receiver and resets it when de-asserted. | 5.4.2e, 6.3.1.3, 6.3.2.3 |
| EN-IF-04 | The Encoding layer shall drive data and strobe as groups of `TxSamples_g` transmit samples and receive data and strobe as groups of `RxSamples_g` receive samples per clock cycle, sample 0 first in time; with one sample per cycle the groups are the single-ended data and strobe signals of the line drivers and receivers of the target. | 5.2.4d, 5.2.8f, g, 6.4.1, 6.4.2 |
| EN-IF-05 | The Encoding layer shall produce a transmit group from flip-flops and take a receive group in every clock cycle, without handshake. | 6.4.1, 6.4.2 |

### 2.2 Transmitter (EN-1)

| ID | Requirement | ECSS |
| --- | --- | --- |
| EN-TX-01 | A data character shall be encoded as parity bit, data-control flag '0' and the eight data bits least significant bit first. | 5.4.3.1 |
| EN-TX-02 | A control character shall be encoded as parity bit, data-control flag '1' and the two-bit control type (FCT 0b00, EOP 0b10, EEP 0b01, ESC 0b11), least significant bit first. | 5.4.3.2 |
| EN-TX-03 | A Null shall be encoded as ESC followed by FCT, a broadcast code as ESC followed by a data character carrying the broadcast code. | 5.4.3.3 |
| EN-TX-04 | Every parity bit shall make the number of ones odd over the data or control bits of the previous character, the parity bit and the data-control flag. | 5.4.3.4 |
| EN-TX-05 | Characters shall be serialised in the order they are taken and Data-Strobe encoded: data follows the bit, strobe changes when the bit equals the previous bit. | 5.4.2a, 5.4.4a |
| EN-TX-06 | Data and strobe shall be zero after reset. The first character after Transmit Enable is asserted shall be a Null whose first bit is a zero parity bit, so that the first transition is on the strobe line. | 5.4.4b, 5.4.5 |
| EN-TX-07 | When Transmit Enable is de-asserted, the transmitter shall stop sending characters and reset strobe and data one at a time: the signal that is '1' first at the next bit boundary (strobe before data), the other one bit period of the initial rate later, so that data and strobe never change together. A reset with data and strobe at '1' shall reset strobe one clock cycle before data. Transmit Enable asserted again before the end of the reset shall complete the reset first; the first transition of the restart shall follow the last reset transition by at least one bit period. | 5.4.4c, d, e |
| EN-TX-08 | The bit period shall be an integer number of transmit sample periods (clock period / `TxSamples_g`). Outside the Run state it shall be the initial divider, computed from `TxSamples_g` times the clock frequency for 10 Mb/s +/- 1 Mb/s; in the Run state it shall be the run divider of the link speed parameter (1 to 255 sample periods), values below `ceil(TxSamples_g / 2)` treated as `ceil(TxSamples_g / 2)`. A new divider shall take effect at a bit boundary. | 5.4.10.1, 5.4.10.2, 5.4.10.4a, 5.4.11 |
| EN-TX-09 | The maximum transmit data signalling rate shall be the clock frequency for one transmit sample per cycle and `TxSamples_g` times the clock frequency divided by `ceil(TxSamples_g / 2)` otherwise. | 5.4.10.3 |
| EN-TX-10 | Every transition of data or strobe shall be placed at the transmit sample of its bit boundary; the transmitter shall place at most two bit boundaries and take at most one character per clock cycle. | 5.4.4a, 5.4.10.3 |

### 2.3 Receiver (EN-2)

| ID | Requirement | ECSS |
| --- | --- | --- |
| EN-RX-01 | All data and strobe samples shall pass a triplicated synchroniser clocked by the clock; a bit shall be recovered on every change of data XOR strobe between two consecutive samples, also between the last sample of a group and the first sample of the next, with the value of data. A simultaneous transition of data and strobe between two samples shall not lock up the receiver. | 5.4.4f, 5.4.2b |
| EN-RX-02 | While Receive Enable is asserted and before gotNull, the receiver shall search the bit stream for the sequence 011101000 (parity, flag and type of an ESC, of an FCT, and the parity bit of the next character) and assert gotNull when it is found. gotNull shall only be cleared when Receive Enable is de-asserted. | 5.4.6 |
| EN-RX-03 | After gotNull the receiver shall decode every character, combine ESC with the next character into a Null or a broadcast code, and pass characters and control codes to the Data Link layer in the order received. | 5.4.2b, d, 5.4.3 |
| EN-RX-04 | While gotNull is asserted a parity error shall be detected when the parity over the previous data or control bits, the parity bit and the data-control flag is not odd. A character shall only be passed when the parity bit of the next character has been checked without error. | 5.4.2c, 5.4.7 |
| EN-RX-05 | While gotNull is asserted an ESC followed by ESC, EOP or EEP shall produce an ESC error. | 5.4.9 |
| EN-RX-06 | Disconnect detection shall be enabled by the first edge on data or strobe after Receive Enable is asserted; a disconnect shall be reported when no edge occurred at the line for more than 727 ns and at most 1 us, the receive latency of the front end (`RxLatency_g` clock cycles) included. | 5.4.8 |
| EN-RX-07 | After an error the receiver shall pass no further character and report no further error until Receive Enable is de-asserted. | 5.4.2c |
| EN-RX-08 | The receiver shall decode a far-end data signalling rate with consecutive bit transitions at least 1.2 receive sample periods apart and, with more than three receive samples per cycle, at least one third of a clock period apart, down to the minimum rate allowed by the disconnect time. | 5.3.7.2j, 5.4.10.2, 5.4.10.3, 5.4.10.4a |
| EN-RX-09 | While gotNull is asserted, more than three bit transitions in one receive group shall be a receive error, reported as a parity error event, and EN-RX-07 shall apply; before gotNull the search for the first Null shall restart. | 5.4.2c, 5.4.2f, 5.4.6 |
| EN-RX-10 | The receiver shall decode up to three recovered bits per clock cycle in their order with the behaviour of EN-RX-02 to EN-RX-07, and pass at most one character or error event per clock cycle. | 5.4.2b, 5.4.3, 5.4.6 |

### 2.4 Port loopback (EN-3)

| ID | Requirement | ECSS |
| --- | --- | --- |
| EN-LB-01 | When the loopback is enabled, the receiver shall receive the transmit samples of the own transmitter instead of the inputs: receive sample `j` of a cycle is transmit sample `floor(j * TxSamples_g / RxSamples_g)`. | 5.6.10f |

## 3. Error conditions

| Condition | Detection | Response |
| --- | --- | --- |
| Parity not odd | EN-2 at the data-control flag of a character | Parity error event; the character before is not passed; receiver halted until Receive Enable is de-asserted |
| ESC followed by ESC, EOP or EEP | EN-2 when the second character has been checked | ESC error event; receiver halted |
| No edge for the disconnect time | EN-2 timer, after the first edge | Disconnect event; receiver halted |
| Simultaneous transition | Not detectable as such: two bits are lost | Parity error of a later character |
| More than three bit transitions in one receive group | EN-2 bit recovery | Parity error event (receive error); the pending character is not passed; receiver halted |

## 4. Configuration parameters

| Generic | Default | Range | Description |
| --- | --- | --- | --- |
| `ClkFreq_g` | 100.0e6 | See CORE-CF-02 | Frequency of `LinkClk` in Hz; `TxSamples_g` times it gives 10 Mb/s +/- 10 % with an integer divider of at most 255 (elaboration stops otherwise), `RxSamples_g` times it is at least 13.2 MHz |
| `TxSamples_g` | 1 | 1 to 10 | Transmit samples per clock cycle |
| `RxSamples_g` | 1 | 1 to 10 | Receive samples per clock cycle |
| `RxLatency_g` | 0 | 0 to 15 | Clock cycles from the line to the receive group in the front end; subtracted from the disconnect timer |
| `SyncStages_g` | 2 | 2 to 4 | Synchroniser stages of the receive samples |

## 5. Interpretation of the standard

| Clause | Interpretation |
| --- | --- |
| 5.4.4e | The delay between the reset of strobe and data is one bit period of the initial rate (100 ns), which lies between the fastest bit period and 500 ns |
| 5.4.2c, 5.4.3.4b | The parity bit of character n+1 covers the data bits of character n; character n is therefore passed only after the parity of character n+1 is checked (two bits later) |
| 5.4.9 | An ESC error is reported when the character after the ESC has been checked by the parity of the following character, in the order of the stream |
| 5.4.2f.2 | More bit transitions in one receive group than the receiver decodes in a cycle are a receive error in a received symbol; they are reported as a parity error, the receive error the Data Link layer already handles |
| 5.4.10.2 | With `TxSamples_g` times the clock frequency above 510 MHz the slowest run rate (run divider 255) is above 2 Mb/s; the port then has a minimum data signalling rate of more than 2 Mb/s and at most 10 Mb/s + 10 % (5.4.10.2b), stated in the user guide |
