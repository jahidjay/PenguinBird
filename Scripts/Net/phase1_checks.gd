extends SceneTree
## Phase 1 CLI verification checks (referenced by Metadata.rtf Steps 3 & 4):
##   sh tools/run_godot.sh phase1_checks sim
##   sh tools/run_godot.sh phase1_checks codec

var _fails := 0

func _initialize() -> void:
	var which := OS.get_cmdline_user_args()
	if _missing(which, {"sim": ["net_sim"], "codec": ["state_codec"]}):
		return
	if which.is_empty() or "sim" in which:
		_check_sim(load("res://Scripts/Net/net_sim.gd"))
	if which.is_empty() or "codec" in which:
		_check_codec(load("res://Scripts/Net/state_codec.gd"))
	print("CHECKS: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)

func _check_sim(sim_script: Script) -> void:
	var a: Variant = sim_script.new(7919)
	var b: Variant = sim_script.new(7919)
	for t in 600:
		var flap := 1 if t % 60 == 0 else 0
		a.save()
		a.step_tick(t, flap)
		b.step_tick(t, flap)
	_expect("same inputs -> identical state after 600 ticks", a.state == b.state)
	var at_600: PackedInt64Array = a.state.duplicate()
	a.load_tick(500)
	_expect("load_tick(500) restores tick 500", a.state[0] == 500)
	for t in range(500, 600):
		var flap := 1 if t % 60 == 0 else 0
		a.step_tick(t, flap)
	_expect("rewind 100 ticks + re-simulate -> same state", a.state == at_600)
	var c: Variant = sim_script.new(15838)
	_expect("different seed -> different pipe gap (PRNG lives in state)", c.gap_y() != a.gap_y())
	print("  sample state: y=%d px  vy=%d  prng=%d" % [a.state[2] / 256, a.state[3], a.state[1]])

func _check_codec(codec: Variant) -> void:
	var crc: int = codec.crc32("123456789".to_ascii_buffer())
	_expect("CRC32(\"123456789\") == CBF43926 (got %X)" % crc, crc == 0xCBF43926)
	var s := PackedInt64Array([600, 1234567, 51213, -1792, -20017, 32])
	var names := ["RAW64", "PACK32", "QUANT16"]
	var sizes := [48, 24, 16]
	for mode in 3:
		var bytes: PackedByteArray = codec.encode(s, mode)
		var back: PackedInt64Array = codec.decode(bytes, mode)
		_expect("%s encodes to %d bytes" % [names[mode], sizes[mode]], bytes.size() == sizes[mode])
		var exact := back == s
		print("    %s round trip exact: %s" % [names[mode], exact])
		_expect("%s round trip %s" % [names[mode], "lossy (expected)" if mode == 2 else "exact"], exact != (mode == 2))

func _expect(label: String, ok: bool) -> void:
	print("  [%s] %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_fails += 1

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
