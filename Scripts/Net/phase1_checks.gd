extends SceneTree
## Support file for Phase 1 (prepared before recording).
## Quick checks to run after each live file is written:
##   godot --headless --path . -s res://Scripts/Net/phase1_checks.gd -- sim
##   godot --headless --path . -s res://Scripts/Net/phase1_checks.gd -- codec
## Uses load() so this file has no errors before the live files exist.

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
	var a: SimRules = sim_script.new(BenchKit.cfg(BenchKit.TUNINGS.default, 0))
	var b: SimRules = sim_script.new(BenchKit.cfg(BenchKit.TUNINGS.default, 0))
	for t in 600:
		var bits := SimRules.FLAP if t % 60 == 0 else 0
		a.call("save")
		a.step_tick(t, bits, bits, 0)
		b.step_tick(t, bits, bits, 0)
	_expect("same inputs -> identical state after 600 ticks", a.state == b.state)
	var at_600 := a.state.duplicate()
	a.load_tick(500)
	_expect("load_tick(500) restores tick 500", a.state[SimRules.TICK] == 500)
	for t in range(500, 600):
		var bits := SimRules.FLAP if t % 60 == 0 else 0
		a.step_tick(t, bits, bits, 0)
	_expect("rewind 100 ticks + re-simulate -> same state", a.state == at_600)
	var c: SimRules = sim_script.new(BenchKit.cfg(BenchKit.TUNINGS.default, 1))
	_expect("different seed -> different pipe gap (PRNG lives in state)", c.gap_y(0) != a.gap_y(0))
	print("  sample state: y=%d px  vy=%d  prng=%d" % [a.state[SimRules.P1_Y] / SimRules.FP,
			a.state[SimRules.P1_VY], a.state[SimRules.PRNG]])

func _check_codec(codec: Script) -> void:
	var crc: int = codec.call("crc32", "123456789".to_ascii_buffer())
	_expect("CRC32(\"123456789\") == CBF43926 (got %X)" % crc, crc == 0xCBF43926)
	var s := PackedInt64Array([600, 51213, -1792, 48001, 333, -20017, 1234567, 9])
	for mode in 3:
		var bytes: PackedByteArray = codec.call("encode", s, mode)
		var back: PackedInt64Array = codec.call("decode", bytes, mode)
		_expect("%s encodes to %d bytes" % [CodecSpec.NAMES[mode], CodecSpec.size_of(mode)],
				bytes.size() == CodecSpec.size_of(mode))
		var exact := back == s
		print("    %s round trip exact: %s" % [CodecSpec.NAMES[mode], exact])
		_expect("%s round trip %s" % [CodecSpec.NAMES[mode], "lossy (expected)" if mode == 2 else "exact"],
				exact != (mode == 2))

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
