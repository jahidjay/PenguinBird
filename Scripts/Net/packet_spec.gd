class_name PacketSpec extends RefCounted
## Support file for Phase 2 (prepared before recording).
## Explicit 9-byte binary packet layout and byte helpers for packet_codec.gd (4 lines).

const HEADER := 9 ## seq u16 (2 B) + ack u16 (2 B) + ack_bits u32 (4 B) + count u8 (1 B).
const MAX_HISTORY := 32 ## At most 32 ticks (533 ms) of input masks per packet, matching 32-bit ack_bits.

## True when `count` is 1..32 and the packet length equals HEADER + count.
static func in_bounds(count: int, total_bytes: int) -> bool:
	return count >= 1 and count <= MAX_HISTORY and total_bytes == HEADER + count

## Writes the 9-byte little-endian header followed by `masks`.
static func pack_packet(seq: int, ack: int, ack_bits: int, masks: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(HEADER)
	out.encode_u16(0, seq & 0xFFFF)
	out.encode_u16(2, ack & 0xFFFF)
	out.encode_u32(4, ack_bits & 0xFFFFFFFF)
	out[8] = masks.size()
	out.append_array(masks)
	return out

## Reads the 9-byte little-endian header and slices the trailing input masks.
static func unpack_packet(b: PackedByteArray) -> Dictionary:
	return {seq = b.decode_u16(0), ack = b.decode_u16(2), ack_bits = b.decode_u32(4), masks = b.slice(HEADER)}
