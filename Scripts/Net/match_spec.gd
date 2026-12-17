class_name MatchSpec extends RefCounted
## Support file for Phase 4 (prepared before recording).
## Frame layout and unsigned varint / header helpers for varint.gd (3 lines) and match_codec.gd (5 lines).
##   byte 0      MAGIC
##   bytes 1-2   seq, uint16 little-endian (wraps 65535 -> 0)
##   byte 3      value count
##   bytes 4+    one zigzag varint per value

const MAGIC := 0x50 ## 'P'. Cheaply rejects stray traffic on the port (old builds, scans).
const HEADER := 4 ## magic 1 + seq 2 + count 1.
const MAX_VALUES := 32 ## Biggest real frame is a snapshot: 9 header + 8 state = 17 values.

## Appends an unsigned 64-bit integer in 7-bit base-128 blocks (logical right shift caps at 10 bytes).
static func put_uvarint(out: PackedByteArray, z: int) -> void:
	while z & ~0x7F != 0:
		out.append((z & 0x7F) | 0x80)
		z = (z >> 7) & 0x01FFFFFFFFFFFFFF
	out.append(z)

## Reads at most 10 base-128 bytes starting at `at`; returns [unsigned_z, next_at] or [] if malformed.
static func get_uvarint(bytes: PackedByteArray, at: int) -> Array:
	var z := 0
	for shift in range(0, 70, 7):
		if at >= bytes.size():
			return []
		z |= (bytes[at] & 0x7F) << shift
		at += 1
		if bytes[at - 1] < 0x80:
			return [z, at]
	return []

## Undoes zigzag mapping on a [z, next_at] pair from get_uvarint().
static func unzigzag(r: Array) -> Array:
	if r.is_empty():
		return []
	var z: int = r[0]
	return [((z >> 1) & 0x7FFFFFFFFFFFFFFF) ^ -(z & 1), r[1]]

## Builds the 4-byte frame header and writes every value through `writer`.
static func pack_frame(seq: int, values: PackedInt64Array, writer: Callable) -> PackedByteArray:
	var out := PackedByteArray([MAGIC, seq & 0xFF, (seq >> 8) & 0xFF, values.size()])
	for v in values:
		writer.call(out, v)
	return out

## Checks the 4-byte header and reads `count` values through `reader` (canonical check lives in MatchCodec).
static func unpack_frame(bytes: PackedByteArray, reader: Callable) -> Dictionary:
	if bytes.size() < HEADER or bytes[0] != MAGIC or bytes[3] > MAX_VALUES:
		return {}
	var values := PackedInt64Array()
	var at := HEADER
	for _i in bytes[3]:
		var r: Array = reader.call(bytes, at)
		if r.is_empty():
			return {}
		values.append(r[0])
		at = r[1]
	return {seq = bytes.decode_u16(1), values = values}
