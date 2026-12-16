extends SceneTree
## Support file for Phase 2 (prepared before recording).
## Quick checks to run after each live file is written:
##   sh tools/run_godot.sh phase2_checks acks
##   sh tools/run_godot.sh phase2_checks codec
## Uses load() so this file has no errors before the live files exist.

var _fails := 0

func _initialize() -> void:
	var which := OS.get_cmdline_user_args()
	if _missing(which, {"acks": ["ack_tracker"], "codec": ["packet_codec"]}):
		return
	if which.is_empty() or "acks" in which:
		_check_acks(load("res://Scripts/Net/ack_tracker.gd"))
	if which.is_empty() or "codec" in which:
		_check_codec(load("res://Scripts/Net/packet_codec.gd"))
	print("CHECKS: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)

func _check_acks(t: Variant) -> void:
	_expect("is_newer(0, 65535): 0 is newer across the wrap", t.is_newer(0, 65535))
	_expect("is_newer(65535, 0) is false", not t.is_newer(65535, 0))
	_expect("is_newer(5, 5) is false (duplicate)", not t.is_newer(5, 5))
	var a: Variant = t.new()
	a.ack = 65533
	_expect("receive(65534) newest -> true", a.receive(65534))
	_expect("receive(1) jumps the wrap -> true, ack = 1", a.receive(1) and a.ack == 1)
	_expect("receive(65535) late -> false, but recorded in ack_bits", not a.receive(65535))
	_expect("receive(1) duplicate -> false", not a.receive(1))
	_expect("confirms(65535): late packet is acknowledged", t.confirms(a.ack, a.ack_bits, 65535))
	_expect("confirms(0): never arrived, not acknowledged", not t.confirms(a.ack, a.ack_bits, 0))
	print("  ack=%d  ack_bits=%s" % [a.ack, String.num_int64(a.ack_bits, 2).lpad(8, "0")])

func _check_codec(c: Variant) -> void:
	var bytes: PackedByteArray = c.encode(65535, 7, 0xF0000001, PackedByteArray([1, 0, 1]))
	_expect("header 9 B + 3 masks = 12 bytes (got %d)" % bytes.size(), bytes.size() == 12)
	var p: Dictionary = c.decode(bytes)
	_expect("round trip seq/ack/ack_bits/masks", not p.is_empty() and p.seq == 65535 and p.ack == 7
			and p.ack_bits == 0xF0000001 and p.masks == PackedByteArray([1, 0, 1]))
	_expect("too short -> rejected", c.decode(PackedByteArray([1, 2, 3])).is_empty())
	var lying := bytes.duplicate()
	lying[8] = 5
	_expect("count says 5 but only 3 masks -> rejected", c.decode(lying).is_empty())
	var zero := bytes.slice(0, 9)
	zero[8] = 0
	_expect("0 masks -> rejected", c.decode(zero).is_empty())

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
