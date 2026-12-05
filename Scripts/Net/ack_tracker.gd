class_name AckTracker extends RefCounted
## Wrap-safe uint16 sequence tracking with a 32-bit history of received packets.

var ack := 0
var ack_bits := 0
var _started := false

## True when a is newer than b, including across the 65535 to 0 wrap.
static func is_newer(a: int, b: int) -> bool:
	var diff := (a - b) & 0xFFFF
	return diff != 0 and diff < 0x8000

## Records a packet. Returns true only when it is the newest seen so far.
func receive(seq: int) -> bool:
	if not _started:
		_started = true
		ack = seq
		return true
	if is_newer(seq, ack):
		var shift := (seq - ack) & 0xFFFF
		ack_bits = 0 if shift > 32 else ((ack_bits << shift) | (1 << (shift - 1))) & 0xFFFFFFFF
		ack = seq
		return true
	var behind := (ack - seq) & 0xFFFF
	if behind >= 1 and behind <= 32:
		ack_bits |= 1 << (behind - 1)
	return false

## True when a peer's ack and ack_bits confirm that seq arrived.
static func confirms(peer_ack: int, peer_bits: int, seq: int) -> bool:
	var behind := (peer_ack - seq) & 0xFFFF
	return behind == 0 or (behind <= 32 and ((peer_bits >> (behind - 1)) & 1) == 1)
