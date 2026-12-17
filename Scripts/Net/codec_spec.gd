class_name CodecSpec extends RefCounted
## Support file for Phase 1 (prepared before recording).
## Byte layouts for the three snapshot serializers, field pack/unpack helpers and CRC32 table.
## The encode / decode / CRC32 functions are written live in state_codec.gd (4 lines).

enum { RAW64, PACK32, QUANT16 }
const NAMES := ["RAW64", "PACK32", "QUANT16"]
## Bytes per field, in SimRules order:
## TICK, P1_Y, P1_VY, P2_Y, P2_VY, PIPE_PHASE, PRNG, STATUS
const WIDTHS := [
	[8, 8, 8, 8, 8, 8, 8, 8],
	[4, 4, 4, 4, 4, 4, 4, 4],
	[4, 2, 2, 2, 2, 2, 4, 4],
]
## RAW64: 8 x 8 B = 64 B, the whole budget. PACK32: 8 x 4 B = 32 B; every field fits
## (Y at most 430 x 256 = 110,080; PRNG is 31 bits). QUANT16: 2-byte motion = 22 B.
## Low bits dropped from motion fields. QUANT16 keeps 1/16 px instead of 1/256 px,
## so Y (6,880 max) and the pipe phase (-8,000 min) fit in a signed 16-bit field.
const SHIFTS := [0, 0, 4]
const CRC_POLY := 0xEDB88320 ## IEEE 802.3 CRC32 polynomial in its bit-reversed (LSB-first) form.

static var crc_table := PackedInt64Array()

## Builds the 256-entry CRC32 lookup table once, when the class loads,
## so crc32() in state_codec.gd is one table lookup per byte.
static func _static_init() -> void:
	for n in 256:
		var c := n
		for _bit in 8:
			c = (c >> 1) ^ CRC_POLY if c & 1 else c >> 1
		crc_table.append(c)

static func size_of(mode: int) -> int:
	return [64, 32, 22][mode]

## True for the five motion fields (P1_Y .. PIPE_PHASE) that QUANT16 may shift.
static func is_motion(field: int) -> bool:
	return field >= SimRules.P1_Y and field <= SimRules.PIPE_PHASE

## Packs all 8 state fields for `mode`, dropping `motion_shift` low bits on motion fields.
static func pack(s: PackedInt64Array, mode: int, motion_shift: int) -> PackedByteArray:
	var out := PackedByteArray()
	for i in SimRules.SIZE:
		put(out, WIDTHS[mode][i], s[i] >> (motion_shift if is_motion(i) else 0))
	return out

## Unpacks all 8 state fields for `mode`, shifting motion fields back left by `motion_shift`.
static func unpack(bytes: PackedByteArray, mode: int, motion_shift: int) -> PackedInt64Array:
	var s := PackedInt64Array()
	var at := 0
	for i in SimRules.SIZE:
		var w: int = WIDTHS[mode][i]
		s.append(take(bytes, at, w) << (motion_shift if is_motion(i) else 0))
		at += w
	return s

## Folds `bytes` through the IEEE 802.3 CRC32 table starting from `crc`.
static func fold_crc(bytes: PackedByteArray, crc: int) -> int:
	for b in bytes:
		crc = crc_table[(crc ^ b) & 0xFF] ^ (crc >> 8)
	return crc

## Full-precision CRC32 over RAW64 bytes, so a lossy codec can never hide its own drift.
static func checksum(s: PackedInt64Array) -> int:
	return fold_crc(pack(s, RAW64, 0), 0xFFFFFFFF) ^ 0xFFFFFFFF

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
