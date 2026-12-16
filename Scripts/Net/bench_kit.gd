class_name BenchKit extends RefCounted
## Support file for Phase 1 (prepared before recording).
## Settings, autopilot recorder, float control run and result printing for
## replay_harness.gd. The rewind / re-simulate / CRC compare loop is written live.

const SEEDS := 20 ## 20 different pipe layouts, so the PRNG path is really exercised.
const TICKS := 3600 ## One minute of play per seed at 60 Hz.
const DEPTH := 120 ## Rewind depth in ticks (2 s). Must stay below the 128-tick ring.
const EVERY := 30 ## Rewind every 30 ticks (0.5 s): 116 rewinds per seed.
const TUNINGS := {
	"default": [900, 420, 300, 150, 300, 152], # The solo game's feel. Per tick: 64, 1792, 1280, 640 units.
	"retuned": [910, 425, 305, 155, 300, 152], # Gravity 65 units: not a multiple of 16, so QUANT16 can't pass by luck.
}

static var _crc_ok := false
static var _clean := [true, true, true]
static var _started := 0

## Runs every codec on every tuning through `bench` and returns the exit code.
static func run(crc32: Callable, bench: Callable) -> int:
	header(crc32)
	for mode in 3:
		for tuning: String in TUNINGS:
			report(mode, tuning, bench.call(mode, TUNINGS[tuning]))
	return verdict()

## Builds the NetSim config for one seed: tuning + a seed that is unique per run
## (7919 is a prime, so seeds are spread out).
static func cfg(tuning: Array, run: int) -> PackedInt64Array:
	var c := PackedInt64Array(tuning)
	c.append((run + 1) * 7919)
	return c

## One tick with both inputs packed in one int. Mask 0 keeps birds alive all run.
static func step(sim: SimRules, t: int, bits: int) -> void:
	sim.step_tick(t, bits & 0xFF, bits >> 8, 0)

## Input recorder: plays one run with a simple autopilot and stores the inputs
## and the CRC32 of every tick. This is the "gold" timeline to compare against.
static func record(sim: SimRules, checksum: Callable) -> Dictionary:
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
		crcs[t] = checksum.call(sim.state)
	return {inputs = inputs, crcs = crcs}

## Prints the CRC32 self-test and the float control result, then the table header.
static func header(crc32: Callable) -> void:
	_started = Time.get_ticks_msec()
	_crc_ok = crc32.call("123456789".to_ascii_buffer()) == 0xCBF43926
	print("CRC32 self-test (\"123456789\" -> CBF43926): ", "PASS" if _crc_ok else "FAIL")
	print("Float control drift after 60s: %.3f px" % _float_drift())
	print("tuning   mode     bytes  bad_crc")

static func report(mode: int, tuning: String, bad: int) -> void:
	_clean[mode] = _clean[mode] and bad == 0
	print("%-8s %-8s %5d  %7d" % [tuning, CodecSpec.NAMES[mode], CodecSpec.size_of(mode), bad])

## Winner = smallest codec with 0 bad CRCs on every tuning and within 64 bytes.
## Returns the process exit code: 0 PASS, 1 FAIL.
static func verdict() -> int:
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
