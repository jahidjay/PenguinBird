@abstract class_name BenchKit extends SceneTree
## Support file for Phase 1 (prepared before recording).
## Settings, autopilot recorder, float control run and result printing for
## replay_harness.gd (4 lines), which implements rewind_ok() live.

const SEEDS := 20 ## 20 different pipe layouts, so the PRNG path is really exercised.
const TICKS := 3600 ## One minute of play per seed at 60 Hz.
const DEPTH := 120 ## Rewind depth in ticks (2 s). Must stay below the 128-tick ring.
const EVERY := 30 ## Rewind every 30 ticks (0.5 s): 116 rewinds per seed.
const TUNINGS := {
	"default": [900, 420, 300, 150, 300, 152], # The solo game's feel. Per tick: 64, 1792, 1280, 640 units.
	"retuned": [910, 425, 305, 155, 300, 152], # Gravity 65 units: not a multiple of 16, so QUANT16 can't pass by luck.
}

var _sim_script: Script
var _codec_script: Variant
var _crc_ok := false
var _clean := [true, true, true]
var _started := 0

## Written live in replay_harness.gd: encode+decode snapshot at `from`, replay to `to`, check CRC.
@abstract func rewind_ok(sim: SimRules, mode: int, from: int, to: int, gold: Dictionary) -> bool

func _initialize() -> void:
	_sim_script = load("res://Scripts/Net/net_sim.gd")
	_codec_script = load("res://Scripts/Net/state_codec.gd")
	_header()
	for mode in 3:
		for tuning: String in TUNINGS:
			_report(mode, tuning, _run_case(mode, TUNINGS[tuning]))
	quit(_verdict())

func _run_case(mode: int, tuning: Array) -> int:
	var bad := 0
	for run in SEEDS:
		var gold := record(_sim_script.new(cfg(tuning, run)), CodecSpec.checksum)
		var sim: SimRules = _sim_script.new(cfg(tuning, run))
		for t in TICKS:
			sim.save()
			step(sim, t, gold.inputs[t])
			if t >= DEPTH and t % EVERY == 0:
				if not rewind_ok(sim, mode, t + 1 - DEPTH, t, gold):
					bad += 1
	return bad

## Re-simulates `from .. to` (saving each tick) and returns the full-precision CRC32.
func replay_crc(sim: SimRules, from: int, to: int, inputs: PackedInt32Array) -> int:
	for i in range(from, to + 1):
		sim.save()
		step(sim, i, inputs[i])
	return CodecSpec.checksum(sim.state)

## Builds the NetSim config for one seed: tuning + a seed that is unique per run (7919 is prime).
static func cfg(tuning: Array, run: int) -> PackedInt64Array:
	var c := PackedInt64Array(tuning)
	c.append((run + 1) * 7919)
	return c

## One tick with both inputs packed in one int. Mask 0 keeps birds alive all run.
static func step(sim: SimRules, t: int, bits: int) -> void:
	sim.step_tick(t, bits & 0xFF, bits >> 8, 0)

## Input recorder: plays one run with a simple autopilot and stores every input and CRC32.
static func record(sim: SimRules, checksum_fn: Callable) -> Dictionary:
	var inputs := PackedInt32Array()
	var crcs := PackedInt64Array()
	inputs.resize(TICKS)
	crcs.resize(TICKS)
	for t in TICKS:
		var bits := 0
		for p in 2:
			var k := 0 if sim.pipe_x(0) > (SimRules.BIRD_X[p] - 60) * SimRules.FP else 1
			if sim.state[SimRules.P1_Y + p * 2] > (sim.gap_y(k) + 12) * SimRules.FP:
				bits |= SimRules.FLAP << (p * 8)
		inputs[t] = bits
		step(sim, t, bits)
		crcs[t] = checksum_fn.call(sim.state)
	return {inputs = inputs, crcs = crcs}

func _header() -> void:
	_started = Time.get_ticks_msec()
	_crc_ok = _codec_script.crc32("123456789".to_ascii_buffer()) == 0xCBF43926
	print("CRC32 self-test (\"123456789\" -> CBF43926): ", "PASS" if _crc_ok else "FAIL")
	print("Float control drift after 60s: %.3f px" % _float_drift())
	print("tuning   mode     bytes  bad_crc")

func _report(mode: int, tuning: String, bad: int) -> void:
	_clean[mode] = _clean[mode] and bad == 0
	print("%-8s %-8s %5d  %7d" % [tuning, CodecSpec.NAMES[mode], CodecSpec.size_of(mode), bad])

func _verdict() -> int:
	var winner := -1
	for mode in 3:
		if _clean[mode] and CodecSpec.size_of(mode) <= 64:
			if winner < 0 or CodecSpec.size_of(mode) < CodecSpec.size_of(winner):
				winner = mode
	print("WINNER: ", CodecSpec.NAMES[winner] if winner >= 0 else "none")
	print("Runtime: %.1f s" % ((Time.get_ticks_msec() - _started) / 1000.0))
	var passed := _crc_ok and winner >= 0
	print("RESULT: ", "PASS" if passed else "FAIL")
	return 0 if passed else 1

## The old approach: float physics with an uneven frame delta vs a steady 60Hz.
static func _float_drift() -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var steady := _float_run(func() -> float: return 1.0 / 60.0)
	var uneven := _float_run(func() -> float: return rng.randf_range(0.008, 0.034))
	return absf(steady - uneven)

static func _float_run(next_delta: Callable) -> float:
	var y := 200.0
	var vy := -420.0
	var clock := 0.0
	var next_flap := 0.5
	while clock < 60.0:
		var dt: float = next_delta.call()
		clock += dt
		if clock >= next_flap:
			next_flap += 0.5
			vy = -420.0
		vy = minf(vy + 900.0 * dt, 300.0)
		y += vy * dt
	return y
