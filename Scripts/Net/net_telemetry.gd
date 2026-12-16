class_name NetTelemetry extends RefCounted
## Support file for Phase 3 (prepared before recording, used from Phase 3 on).
## Benchmark counters shown by the HUD. Timing metrics reset on each mode switch.

var delay_ms := 0.0 ## Average input-to-action delay.
var max_snap_px := 0.0 ## Largest on-screen correction in one tick.
var max_raw_error_px := 0.0 ## Largest rollback error before smoothing.
var phantoms := 0 ## Deaths shown locally, then undone by a rollback.
var desyncs := 0 ## Confirmed states that differed from the host.
var visual_error := [0.0, 0.0] ## Eased px offset applied by the view.

var _delay_samples := 0
var _press_us := PackedInt64Array()


func _init() -> void:
	_press_us.resize(NetSim.RING)


func reset_mode() -> void:
	delay_ms = 0.0
	_delay_samples = 0
	max_snap_px = 0.0
	max_raw_error_px = 0.0


func mark_press(t: int, usec: int) -> void:
	_press_us[t & (NetSim.RING - 1)] = usec


## Called when tick t simulates. Only the first simulation of a press counts.
func mark_action(t: int) -> void:
	var pressed := _press_us[t & (NetSim.RING - 1)]
	if pressed > 0:
		_press_us[t & (NetSim.RING - 1)] = 0
		_delay_samples += 1
		delay_ms += ((Time.get_ticks_usec() - pressed) / 1000.0 - delay_ms) / _delay_samples


func record_rewind(before: PackedInt64Array, sim: NetSim) -> void:
	for p in 2:
		var i := NetSim.P1_Y + p * 2
		var error: float = (before[i] - sim.state[i]) / float(NetSim.FP)
		visual_error[p] += error
		max_raw_error_px = maxf(max_raw_error_px, absf(error))
		if sim.is_dead(p, before) and not sim.is_dead(p):
			phantoms += 1


func ease_error(step: float) -> void:
	for p in 2:
		max_snap_px = maxf(max_snap_px, minf(absf(visual_error[p]), step))
		visual_error[p] = move_toward(visual_error[p], 0.0, step)
