@abstract class_name AckBase extends RefCounted
## Support file for Phase 2 (prepared before recording).
## Holds the 16-bit sequence state and 32-bit history helpers for ack_tracker.gd (4 lines).

var ack := 0 ## Newest 16-bit sequence number received.
var ack_bits := 0 ## Bit n set = packet (ack - n - 1) also arrived (covers 32 prior packets = 533 ms).

@abstract func receive(seq: int) -> bool

## Shifts the 32-bit history forward to a newer sequence `seq`, sets the bit for old `ack`, returns true.
func step_ack(seq: int) -> bool:
	var shift := (seq - ack) & 0xFFFF
	ack_bits = 0 if shift > 32 else ((ack_bits << shift) | (1 << (shift - 1))) & 0xFFFFFFFF
	ack = seq
	return true

## Records an out-of-order late packet in `ack_bits` (if within 32) and returns false (not newer).
func mark_behind(seq: int) -> bool:
	var behind := (ack - seq) & 0xFFFF
	if behind >= 1 and behind <= 32:
		ack_bits |= 1 << (behind - 1)
	return false

## Tests bit `dist` in the 33-bit confirmation window (bit 0 = peer_ack itself, bits 1..32 = peer_bits).
static func has_bit(peer_bits: int, dist: int) -> bool:
	return ((((peer_bits << 1) | 1) >> mini(dist, 33)) & 1) == 1
