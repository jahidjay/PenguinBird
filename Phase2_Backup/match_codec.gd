class_name MatchCodec extends RefCounted
## Binary framing for live match packets, replacing var_to_bytes.
## Layout: magic (u8), seq (u16), count (u8), then count zigzag varints.

const MAGIC := 0x50 # "P"
const HEADER := 4
const MAX_VALUES := 32
const MAX_VARINT_BYTES := 10


static func encode(seq: int, values: PackedInt64Array) -> PackedByteArray:
	var out := PackedByteArray([MAGIC, 0, 0, values.size()])
	out.encode_u16(1, seq & 0xFFFF)
	for v in values:
		var z := (v << 1) ^ (v >> 63) # Zigzag: small negatives like -1 stay 1 byte.
		while true:
			var low := z & 0x7F
			z = (z >> 7) & 0x01FFFFFFFFFFFFFF # Logical shift, so the sign bit can't loop forever.
			if z == 0:
				out.append(low)
				break
			out.append(low | 0x80)
	return out


## Returns {seq, values}, or an empty Dictionary for anything malformed.
static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < HEADER or bytes[0] != MAGIC or bytes[3] > MAX_VALUES:
		return {}
	var values := PackedInt64Array()
	var at := HEADER
	for _i in bytes[3]:
		var z := 0
		var shift := 0
		while true:
			if at >= bytes.size() or shift >= MAX_VARINT_BYTES * 7:
				return {}
			var b := bytes[at]
			at += 1
			z |= (b & 0x7F) << shift
			shift += 7
			if b < 0x80:
				break
		values.append(((z >> 1) & 0x7FFFFFFFFFFFFFFF) ^ -(z & 1))
	var seq := bytes.decode_u16(1)
	# Canonical check: rejects trailing bytes and padded varints in one comparison.
	if encode(seq, values) != bytes:
		return {}
	return {seq = seq, values = values}
