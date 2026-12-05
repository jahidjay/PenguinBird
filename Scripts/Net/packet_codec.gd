class_name PacketCodec extends RefCounted
## Explicit binary packet: seq, ack, ack_bits, history_count, then input masks.

const HEADER := 9
const MAX_HISTORY := 32
const UDP_IP_OVERHEAD := 28

static func encode(seq: int, ack: int, ack_bits: int, masks: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(HEADER)
	out.encode_u16(0, seq & 0xFFFF)
	out.encode_u16(2, ack & 0xFFFF)
	out.encode_u32(4, ack_bits & 0xFFFFFFFF)
	out[8] = masks.size()
	# ponytail: append_array avoids byte-by-byte GDScript loop
	out.append_array(masks)
	return out

## Returns an empty Dictionary for a malformed packet.
static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < HEADER:
		return {}
	var count := bytes[8]
	if count < 1 or count > MAX_HISTORY or bytes.size() != HEADER + count:
		return {}
	return {
		seq = bytes.decode_u16(0),
		ack = bytes.decode_u16(2),
		ack_bits = bytes.decode_u32(4),
		masks = bytes.slice(HEADER),
	}
