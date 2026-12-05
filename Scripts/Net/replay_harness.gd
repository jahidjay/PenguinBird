extends SceneTree
## Headless replay-divergence test. Exit code 0 means a lossless winner exists.

const SEEDS := 20
const TICKS := 3600 ## One minute of play per seed.
const ROLLBACK_DEPTH := 120
const ROLLBACK_EVERY := 30
const TUNINGS := {
	"default": [900, 420, 300, 150, 300, 152],
	"retuned": [910, 425, 305, 155, 300, 152], # Values that are not multiples of 16 units.
}

var config: Array = []

func _initialize() -> void:
	var crc_ok := StateCodec.crc32("123456789".to_ascii_buffer()) == 0xCBF43926
	print("CRC32 self-test: ", "PASS" if crc_ok else "FAIL")
	print("Float control drift after 60s: %.3f px" % _float_drift())
	print("tuning   mode     bytes  codec_us  rollbacks  bad_crc  diverged_seeds")
	var winner := -1
	for mode in 3:
		var clean := true
		for tuning: String in TUNINGS:
			config = TUNINGS[tuning]
			var r := _bench(mode)
			clean = clean and r.bad == 0
			print("%-8s %-8s %5d  %8.2f  %9d  %7d  %d/%d" % [tuning, StateCodec.NAMES[mode],
					StateCodec.size_of(mode), r.us, r.checks, r.bad, r.seeds, SEEDS])
		if clean and (winner < 0 or StateCodec.size_of(mode) < StateCodec.size_of(winner)):
			winner = mode
	print("WINNER: ", StateCodec.NAMES[winner] if winner >= 0 else "none")
	quit(0 if crc_ok and winner >= 0 else 1)

func _bench(mode: int) -> Dictionary:
	var r := {us = 0.0, checks = 0, bad = 0, seeds = 0}
	var codec_calls := 0
	var codec_time := 0
	for run in SEEDS:
		var gold := _record(run + 1)
		var sim := _new_sim(run + 1)
		var bad_before: int = r.bad
		for t in TICKS:
			sim.save()
			_step(sim, t, gold.inputs[t])
			if t >= ROLLBACK_DEPTH and t % ROLLBACK_EVERY == 0:
				var from := t + 1 - ROLLBACK_DEPTH
				var started := Time.get_ticks_usec()
				sim.state = StateCodec.decode(StateCodec.encode(sim.saved(from), mode), mode)
				codec_time += Time.get_ticks_usec() - started
				codec_calls += 1
				for i in range(from, t + 1):
					sim.save()
					_step(sim, i, gold.inputs[i])
				r.checks += 1
				if StateCodec.checksum(sim.state) != gold.crcs[t]:
					r.bad += 1
		if r.bad > bad_before:
			r.seeds += 1
	r.us = float(codec_time) / maxi(codec_calls, 1)
	return r

## Plays one run with a simple autopilot and records inputs and checksums.
func _record(run_seed: int) -> Dictionary:
	var sim := _new_sim(run_seed)
	var inputs := PackedInt32Array()
	var crcs := PackedInt64Array()
	inputs.resize(TICKS)
	crcs.resize(TICKS)
	for t in TICKS:
		var bits := 0
		for p in 2:
			var k := 0 if sim.pipe_x(0) > (NetSim.BIRD_X[p] - 60) * NetSim.FP else 1
			if sim.state[NetSim.P1_Y + p * 2] > (sim.gap_y(k) + 12) * NetSim.FP:
				bits |= NetSim.FLAP << (p * 8)
		inputs[t] = bits
		_step(sim, t, bits)
		crcs[t] = StateCodec.checksum(sim.state)
	return {inputs = inputs, crcs = crcs}

func _step(sim: NetSim, t: int, bits: int) -> void:
	sim.step_tick(t, bits & 0xFF, bits >> 8, 0) # Mask 0 keeps birds alive for the full run.

func _new_sim(run_seed: int) -> NetSim:
	var cfg := PackedInt64Array(config)
	cfg.append(run_seed * 7919)
	return NetSim.new(cfg)

## The old approach: float physics with an uneven frame delta vs a steady 60Hz.
func _float_drift() -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	return absf(_float_run(func() -> float: return 1.0 / 60.0) - _float_run(func() -> float: return rng.randf_range(0.008, 0.034)))

func _float_run(next_delta: Callable) -> float:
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
