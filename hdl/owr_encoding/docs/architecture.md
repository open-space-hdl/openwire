# owr_encoding: Architecture and Design Description

## 1. Block diagram

![Block diagram of owr_encoding: transmitter (EN-1) with bit timer, enable control and encoder, receiver (EN-2) with
synchroniser, bit recovery, decoder and disconnect timer, and port loopback (EN-3)](img/owr_encoding_arch.drawio.svg)

## 2. Sample groups

The Encoding layer exchanges data and strobe with the line as groups of samples. A transmit group holds
`TxSamples_g` (N) samples, a receive group `RxSamples_g` (M) samples of data and strobe; sample 0 is the earliest.
The sample period is the clock period divided by N (transmit) or M (receive). A group is produced and taken in every
clock cycle; the front end that serialises and deserialises the groups runs its sample clocks as phase-aligned integer
multiples of `LinkClk`, so the groups are synchronous to `LinkClk`.

A sample is a line level, not a SpaceWire bit: a bit lasts an integer number of sample periods (the divider), so the
same group interface carries the initial rate of 10 Mb/s and every run rate. With N = M = 1 a group is the line signal
itself and the layer behaves as a single-rate sampling codec.

| Samples per cycle | Front end |
| --- | --- |
| 1 | None: the transmit sample drives the output buffer, the receive sample is the asynchronous input |
| 2 | DDR registers of the I/O |
| 4 to 10 | Serialisers and deserialisers of the I/O, or `owr_front_end` in fabric flip-flops |

## 3. Transmitter (EN-1, `owr_encoding_tx`)

### 3.1 Bit timer

`DivCnt` holds the number of transmit samples until the next bit boundary. In a cycle the bit boundaries fall on the
samples `p0 = DivCnt` and `p1 = p0 + Div`, as far as they are below N. `Div` is the bit period in samples:
`InitDiv_g` when `TxRun` = '0', `max(ceil(N/2), Cfg_RunDiv)` when `TxRun` = '1' (for N = 1 a run divider of 0 is
treated as 1). Because `Div` is at least `ceil(N/2)`, a cycle contains at most two bit boundaries. The divider is
taken at the first boundary of a cycle and holds for the rest of the cycle, so a rate change takes effect at a bit
boundary. At the end of the cycle `DivCnt` becomes the distance from the end of the group to the next boundary:
`p_last + Div - N` after a boundary, `DivCnt - N` without one.

The positions and the kinds of the boundaries of a cycle (bit, start, reset step) are computed first, from the
registers, `TxEnable` and the divider alone: once the transmitter is active every boundary is a bit, and before that
only the reset steps change data and strobe. The boundary that takes a character follows from the number of bits left
of the current character (`Remain`): the first bit boundary with no bit left. The bit timer and the character
acknowledge therefore have no path through the encoder, which keeps the paths from the Data Link layer short with
eight samples per cycle.

### 3.2 Encoder and serialiser

At every bit boundary with no bit left (`Remain` = 0) the transmitter takes the presented character (`Char_Ack` = '1'),
encodes it into up to 14 bits (table in the owr_pkg architecture) with the parity bit computed from `Acc`, the XOR of
the data or control bits of the previous character, and stores the XOR of the new character's bits in `Acc`. Every bit
boundary shifts one bit out. The Data-Strobe encoder sets data to the bit and toggles strobe when the bit equals the
current data value, so exactly one of the two signals changes per bit. The bit step runs once per boundary, so at most
twice per cycle; a character has at least four bits, so at most one character is taken per cycle and the Data Link
layer sees an acknowledge at most every second cycle.

The transmit group is filled from the levels before and after each boundary: samples below `p0` carry the levels of
the previous bit, samples from `p0` the levels after the first boundary, samples from `p1` the levels after the second.
The group register drives `Smp_DOut` and `Smp_SOut`.

### 3.3 Enable, first Null and controlled reset

| Condition | Behaviour |
| --- | --- |
| Reset | Data and strobe '0' in all samples, inactive; with both at '1' strobe is reset in the first and data in the second cycle of the reset |
| `TxEnable` = '1', inactive, data = strobe = '0', bit boundary | Active; `Acc` = '0'; the first character is taken at the next boundary, at least one bit period after the last reset transition |
| First character after activation | A Null is encoded regardless of the presented character (ECSS 5.4.5); the presented character is acknowledged only if it is a Null |
| `TxEnable` = '0', or '1' while inactive with data or strobe at '1' | Inactive; at each bit boundary strobe is reset if it is '1', otherwise data if it is '1' (ECSS 5.4.4d), each at the sample of its boundary; with the initial rate outside Run the delay between the two is 100 ns. A `TxEnable` that returns before the end of the reset waits for it |

The link state machine enables the transmitter only from Started, after at least 6.4 us in ErrorReset, so data and
strobe are '0' when it is enabled; the restart during the reset matters only for other users of the block.

## 4. Receiver (EN-2, `owr_encoding_rx`)

### 4.1 Synchroniser and bit recovery

`olo_intf_sync` with `SyncTmr_g` = true synchronises the 2M data and strobe samples (`SyncStages_g` stages in three
chains and a majority voter, the latency of a single chain). With M = 1 its input is the asynchronous line; with a
front end its input is the deserialiser output, synchronous to `LinkClk`, and the synchroniser adds resolution time
behind the capture flip-flops of the I/O.

The last sample of the previous group is kept in `PrevD`, `PrevS` and acts as sample -1. Sample k has an edge when data
or strobe differs from sample k - 1, and a bit when data XOR strobe differs from sample k - 1, with the value of data
at sample k. A simultaneous change of both signals between two samples is an edge but no bit (ECSS 5.4.4f: no lock-up;
the lost bits cause a parity error later).

The bits of a group are decoded in their order. The receiver decodes at most three bits per cycle: with M up to 3
every sample is a candidate position; with M above 3 the positions of the first three bit transitions are selected
first. A fourth transition in a group sets a parity error event (receive error) and halts the receiver like any other
error: the far end is faster than the receiver decodes, and the parity check of a later character would not detect
every loss.

### 4.2 Null detection and decoding

![Null detection and decoding of the receiver: Searching, decoding (Flag_s, Bits_s, Parity_s) and
Halted](img/owr_encoding_rx_fsm.drawio.svg)

The per-bit step below runs for every decoded bit of a cycle, in order. Before gotNull every bit is shifted into the
9-bit `Window`; the Null sequence of ECSS Figure 5-18 asserts gotNull and leaves the decoder after the parity bit of
the next character, so the following bits of the same cycle are already decoded. In `Flag_s` the parity check combines
the stored parity bit, the data-control flag and `PrevAcc` (XOR of the bits of the previous character). A complete
character becomes the pending character; it is released at the data-control flag of the next character if that parity
check passes:

| Pending | ESC seen before | Output |
| --- | --- | --- |
| ESC | no | none, ESC seen |
| ESC | yes | ESC error |
| FCT | yes | Null |
| Data | yes | Broadcast code with the data |
| EOP or EEP | yes | ESC error |
| FCT, data, EOP, EEP | no | The character |

Data-control flags are at least four bits apart, so at most one flag, one released character and one error event fall
into a cycle of three bits: the outputs stay one-cycle events, one per cycle. A parity error drops the pending
character. Every error (parity, ESC, disconnect, more than three transitions) sets `Halted`: no further character or
error until `RxEnable` is de-asserted, which resets the whole receiver including gotNull.

### 4.3 Disconnect

The first edge after `RxEnable` arms the timer (ECSS 5.4.8b); an edge at any sample of a group restarts it. The timer
counts clock cycles. `DisconnectCycles_g` is computed in `owr_encoding` from the nominal 850 ns minus the latency of
the synchroniser and the edge detector and minus `RxLatency_g`, the latency of the front end from the line to the
receive group, so that the disconnect is reported between 727 ns and 1 us after the last edge on the line;
elaboration fails when the clock frequency and the latency do not allow this.

## 5. Port loopback (EN-3, `owr_encoding`)

With `Cfg_Loopback` = '1' the receiver inputs are the transmit samples instead of `Smp_DIn`, `Smp_SIn`: receive sample
j is transmit sample `floor(j * N / M)` (the same sample for N = M, repeated samples for N < M, every (N / M)-th sample
for N > M). The loopback lies before the synchroniser. The outputs keep driving the line.

## 6. Ports of `owr_encoding`

| Signal | Width | Direction | Description |
| --- | --- | --- | --- |
| `Clk`, `Rst` | 1 | In | `LinkClk` and its synchronous reset |
| `TxEnable`, `RxEnable` | 1 | In | Transmit Enable and Receive Enable of the link state machine |
| `TxRun` | 1 | In | '1' in the Run state: run divider |
| `Cfg_RunDiv` | 8 | In | Bit period in Run in transmit sample periods (link speed) |
| `Cfg_Loopback` | 1 | In | Port loopback |
| `TxChar_Kind`, `TxChar_Data` | 3, 8 | In | Presented character (always valid) |
| `TxChar_Ack` | 1 | Out | Character taken |
| `RxChar_Valid`, `RxChar_Kind`, `RxChar_Data` | 1, 3, 8 | Out | Received character or control code (one-cycle event) |
| `Rx_GotNull` | 1 | Out | gotNull level |
| `Rx_ParityErr`, `Rx_EscErr`, `Rx_Disconnect` | 1 | Out | Error events |
| `Smp_DOut`, `Smp_SOut` | N | Out | Transmit samples of data and strobe, sample 0 first |
| `Smp_DIn`, `Smp_SIn` | M | In | Receive samples of data and strobe, sample 0 first (asynchronous for M = 1) |

## 7. Generics

| Generic | Default | Range | Description |
| --- | --- | --- | --- |
| `ClkFreq_g` | 100.0e6 | See the specification | Frequency of `LinkClk` in Hz |
| `TxSamples_g` | 1 | 1 to 10 | N |
| `RxSamples_g` | 1 | 1 to 10 | M |
| `RxLatency_g` | 0 | 0 to 15 | Front-end receive latency in clock cycles |
| `SyncStages_g` | 2 | 2 to 4 | Synchroniser stages |

Constants: `InitDiv_c` = `round(N * ClkFreq_g / 10 MHz)` (at most 255), `RunDivMin_c` = `ceil(N / 2)`, the bits per
cycle `min(N, 2)` (transmitter) and `min(M, 3)` (receiver).

## 8. Timing

| Item | Value |
| --- | --- |
| Transmit bit period | `InitDiv` or `max(ceil(N/2), Cfg_RunDiv)` transmit sample periods; maximum rate = clock frequency (N = 1) or N / `ceil(N/2)` times the clock frequency |
| Receive latency | Front end + synchroniser + 1 cycle to the bit; a character is passed two bits after its last bit (parity check of the next character) |
| Minimum edge separation at the receiver | One receive sample period plus the flip-flop window; with M > 3 at least one third of a clock period |
| Disconnect | 850 ns nominal, 727 ns to 1 us from the line |
