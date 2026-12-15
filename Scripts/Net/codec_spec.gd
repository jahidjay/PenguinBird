class_name CodecSpec extends RefCounted
## Support file for Phase 1 (prepared before recording).
## Byte layouts for the three snapshot serializers and raw byte helpers.
## The encode / decode / CRC32 logic is written live in state_codec.gd.

enum { RAW64, PACK32, QUANT16 }
const NAMES := ["RAW64", "PACK32", "QUANT16"]
## Bytes per field, in SimRules order:
## TICK, P1_Y, P1_VY, P2_Y, P2_VY, PIPE_PHASE, PRNG, STATUS
const WIDTHS := [
	[8, 8, 8, 8, 8, 8, 8, 8],
	[4, 4, 4, 4, 4, 4, 4, 4],
	[4, 2, 2, 2, 2, 2, 4, 4],
]
## Low bits dropped from motion fields. QUANT16 keeps 1/16 px instead of 1/256 px.
const SHIFTS := [0, 0, 4]

static var crc_table := PackedInt64Array()

static func size_of(mode: int) -> int:
	return [64, 32, 22][mode]

## True for the five motion fields (P1_Y .. PIPE_PHASE) that QUANT16 may shift.
static func is_motion(field: int) -> bool:
	return field >= SimRules.P1_Y and field <= SimRules.PIPE_PHASE

## Byte offset of `field` inside a `mode` snapshot.
static func offset_of(mode: int, field: int) -> int:
	var at := 0
	for i in field:
		at += WIDTHS[mode][i]
	return at

## Appends `value` to `out` as a signed little-endian int of `width` bytes.
static func put(out: PackedByteArray, width: int, value: int) -> void:
	var at := out.size()
	out.resize(at + width)
	match width:
		8: out.encode_s64(at, value)
		4: out.encode_s32(at, value)
		_: out.encode_s16(at, value)

## Reads a signed little-endian int of `width` bytes at `at`.
static func take(bytes: PackedByteArray, at: int, width: int) -> int:
	match width:
		8: return bytes.decode_s64(at)
		4: return bytes.decode_s32(at)
		_: return bytes.decode_s16(at)
