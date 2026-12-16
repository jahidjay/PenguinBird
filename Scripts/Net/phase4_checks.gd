extends SceneTree
## Support file for Phase 4 (prepared before recording).
## Quick checks to run after each live step:
##   sh tools/run_godot.sh phase4_checks varint
##   sh tools/run_godot.sh phase4_checks codec
##   sh tools/run_godot.sh phase4_checks wan
## Uses load() so this file has no errors before the live files exist.

var _fails := 0

func _initialize() -> void:
	var which := OS.get_cmdline_user_args()
	if _missing(which, {"varint": ["varint"], "codec": ["varint", "match_codec"], "wan": ["varint", "match_codec"]}):
		return
	if which.is_empty() or "varint" in which:
		_check_varint(load("res://Scripts/Net/varint.gd"))
	if which.is_empty() or "codec" in which:
		_check_codec(load("res://Scripts/Net/match_codec.gd"))
	if which.is_empty() or "wan" in which:
		_check_wan()
	print("CHECKS: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)

func _check_varint(v: Variant) -> void:
	for pair: Array in [[0, 1], [-1, 1], [63, 1], [-64, 1], [64, 2], [300, 2], [-(1 << 62), 9],
			[0x7FFFFFFFFFFFFFFF, 10], [-0x7FFFFFFFFFFFFFFF - 1, 10]]:
		var out := PackedByteArray()
		v.write(out, pair[0])
		var back: Array = v.read(out, 0)
		_expect("%d -> %d byte(s), reads back exactly" % [pair[0], pair[1]],
				out.size() == pair[1] and back.size() == 2 and back[0] == pair[0] and back[1] == out.size())
	_expect("truncated varint (0x80 then nothing) -> []", v.read(PackedByteArray([0x80]), 0).is_empty())
	var eleven := PackedByteArray()
	eleven.resize(11)
	eleven.fill(0xFF)
	_expect("11 continuation bytes -> [] (no endless loop)", v.read(eleven, 0).is_empty())

func _check_codec(c: Variant) -> void:
	var values := PackedInt64Array([10, 1, 0, -1, 1234567, -5])
	var bytes: PackedByteArray = c.encode(65535, values)
	print("  frame: %d bytes vs var_to_bytes %d bytes" % [bytes.size(), var_to_bytes(values).size()])
	var f: Dictionary = c.decode(bytes)
	_expect("round trip seq 65535 + values", not f.is_empty() and f.seq == 65535 and f.values == values)
	var trailing := bytes.duplicate()
	trailing.append(0)
	_expect("trailing byte -> rejected", c.decode(trailing).is_empty())
	_expect("cut short -> rejected", c.decode(bytes.slice(0, bytes.size() - 1)).is_empty())
	_expect("padded varint (0 written as 80 00) -> rejected (non-canonical)",
			c.decode(PackedByteArray([0x50, 7, 0, 1, 0x80, 0x00])).is_empty())
	_expect("wrong magic -> rejected", c.decode(PackedByteArray([0x51, 7, 0, 0])).is_empty())
	_expect("count 33 > 32 -> rejected", c.decode(PackedByteArray([0x50, 0, 0, 33])).is_empty())

func _check_wan() -> void:
	var src := FileAccess.get_file_as_string("res://Scripts/Net/wan_emulator.gd")
	_expect("wan_emulator.gd has no var_to_bytes / bytes_to_var", not src.contains("var_to_bytes") and not src.contains("bytes_to_var"))
	var wan := WanEmulator.new()
	var got: Array[PackedInt64Array] = []
	wan.packet_received.connect(func(p: PackedInt64Array) -> void: got.append(p))
	var codec: Variant = load("res://Scripts/Net/match_codec.gd")
	for seq in [65534, 65535, 0, 65535, 1, 1]: # 65535 late and 1 duplicated.
		wan.call("_unpack", codec.encode(seq, [seq]))
	wan.call("_unpack", PackedByteArray([1, 2, 3]))
	_expect("accepted 65534, 65535, 0, 1 across the wrap (got %d)" % got.size(), got.size() == 4)
	_expect("stale_rejected = 2 (late 65535 + duplicate 1), got %d" % wan.stale_rejected, wan.stale_rejected == 2)
	_expect("malformed = 1", wan.malformed == 1)
	wan.free()

func _expect(label: String, ok: bool) -> void:
	print("  [%s] %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_fails += 1

## Fails clearly (exit code 1) when a live file for the selected checks isn't written yet.
func _missing(which: PackedStringArray, needs: Dictionary) -> bool:
	var gone: Array[String] = []
	for group: String in needs:
		if which.is_empty() or group in which:
			for f: String in needs[group]:
				if not ResourceLoader.exists("res://Scripts/Net/%s.gd" % f) and not f in gone:
					gone.append(f)
	for f in gone:
		print("  [FAIL] Scripts/Net/%s.gd is not written yet" % f)
	if gone.is_empty():
		return false
	print("CHECKS: FAIL (%d live file(s) missing)" % gone.size())
	quit(1)
	return true
