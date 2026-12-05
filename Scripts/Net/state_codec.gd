class_name StateCodec extends RefCounted
## Three ways to serialize a NetSim snapshot, plus a CRC32 checksum.

enum { RAW64, PACK32, QUANT16 }
const NAMES := ["RAW64", "PACK32", "QUANT16"]
const WIDTHS := [
	[8, 8, 8, 8, 8, 8, 8, 8],
	[4, 4, 4, 4, 4, 4, 4, 4],
	[4, 2, 2, 2, 2, 2, 4, 4],
]
const SHIFTS := [0, 0, 4] ## QUANT16 drops 4 bits of position and velocity.

static var _crc_table := PackedInt64Array()

static func size_of(mode: int) -> int:
	# ponytail: table widths are constant, avoid per-call loop
	return [64, 32, 22][mode]

static func encode(s: PackedInt64Array, mode: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(size_of(mode))
	var at := 0
	for i in NetSim.SIZE:
		var width: int = WIDTHS[mode][i]
		var value: int = s[i] >> SHIFTS[mode] if _is_motion(i) else s[i]
		match width:
			8: out.encode_s64(at, value)
			4: out.encode_s32(at, value)
			2: out.encode_s16(at, value)
		at += width
	return out

static func decode(bytes: PackedByteArray, mode: int) -> PackedInt64Array:
	var s := PackedInt64Array()
	s.resize(NetSim.SIZE)
	var at := 0
	for i in NetSim.SIZE:
		var width: int = WIDTHS[mode][i]
		var value: int
		match width:
			8: value = bytes.decode_s64(at)
			4: value = bytes.decode_s32(at)
			_: value = bytes.decode_s16(at)
		s[i] = value << SHIFTS[mode] if _is_motion(i) else value
		at += width
	return s

static func checksum(s: PackedInt64Array) -> int:
	return crc32(encode(s, RAW64))

static func crc32(bytes: PackedByteArray) -> int:
	if _crc_table.is_empty():
		_build_table()
	var crc := 0xFFFFFFFF
	for b in bytes:
		crc = _crc_table[(crc ^ b) & 0xFF] ^ (crc >> 8)
	return crc ^ 0xFFFFFFFF

static func _is_motion(field: int) -> bool:
	return field >= NetSim.P1_Y and field <= NetSim.PIPE_PHASE

static func _build_table() -> void:
	_crc_table.resize(256)
	for n in 256:
		var c := n
		for _bit in 8:
			c = (c >> 1) ^ 0xEDB88320 if c & 1 else c >> 1
		_crc_table[n] = c
