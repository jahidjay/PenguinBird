@abstract class_name SimRules extends RefCounted
## Support file for Phase 1 (prepared before recording).
## Holds the match rules: state layout, tuning, collision and scoring.
## The deterministic core (step_tick, PRNG, 128-tick ring buffer) is written
## live in net_sim.gd, which extends this class.

enum { TICK, P1_Y, P1_VY, P2_Y, P2_VY, PIPE_PHASE, PRNG, STATUS, SIZE }

const FP := 256 ## Fixed point: 1 px = 256 units.
const FLAP := 1 ## Input bit: flap this tick.
const KILL := 2 ## Input bit: host verdict, bird dies this tick (used in Phase 3).
const BIRD_X := [96, 152]
const BIRD_HALF_W := 20
const BIRD_HALF_H := 14
const PIPE_HALF_W := 39
const PIPE_LEFT := -40
const FIRST_PIPE_X := 460
const GROUND_Y := 430
const GAP_MIN := 90
const GAP_MAX := 330

## STATUS bits: 0-1 dead flags, 2-15 P1 score, 16+ P2 score.
var state := PackedInt64Array()
var gravity: int ## Units per tick, per tick.
var flap_speed: int ## Units per tick.
var max_fall: int ## Units per tick.
var pipe_speed: int ## Units per tick.
var spacing: int ## Units between pipes.
var gap: int ## Pixels.

## Written live in net_sim.gd.
@abstract func step_tick(tick_index: int, p1_input: int, p2_input: int, collide_mask := 3) -> void
@abstract func next_random(r: int) -> int
@abstract func saved(tick_index: int) -> PackedInt64Array

## cfg = [gravity px/s2, flap px/s, max fall px/s, pipe px/s, spacing px, gap px, seed]
## Floats are used once here to convert per-second tuning into per-tick integers.
## After this, the simulation never touches a float.
func _init(cfg: PackedInt64Array) -> void:
	gravity = roundi(cfg[0] * FP / 3600.0)
	flap_speed = roundi(cfg[1] * FP / 60.0)
	max_fall = roundi(cfg[2] * FP / 60.0)
	pipe_speed = roundi(cfg[3] * FP / 60.0)
	spacing = cfg[4] * FP
	gap = cfg[5]
	state.resize(SIZE)
	state[P1_Y] = 200 * FP
	state[P2_Y] = 200 * FP
	state[P1_VY] = -flap_speed
	state[P2_VY] = -flap_speed
	state[PIPE_PHASE] = (PIPE_LEFT - FIRST_PIPE_X) * FP
	state[PRNG] = cfg[6] & 0x7fffffff

## Pre-sized ring storage, so saving a tick never allocates a new slot.
static func blank_ring(size: int) -> Array[PackedInt64Array]:
	var ring: Array[PackedInt64Array] = []
	ring.resize(size)
	return ring

func load_tick(tick_index: int) -> void:
	state = saved(tick_index).duplicate()

## Bitmask of living birds overlapping a pipe or the ground in snapshot `s`.
func hit_mask(s: PackedInt64Array) -> int:
	var mask := 0
	for p in 2:
		if not is_dead(p, s) and _bird_hits(p, s):
			mask |= 1 << p
	return mask

func is_dead(p: int, s := state) -> bool:
	return ((s[STATUS] >> p) & 1) == 1

func score(p: int, s := state) -> int:
	return (s[STATUS] >> 2) & 0x3fff if p == 0 else s[STATUS] >> 16

## Pipe k's center x in fixed point. Pipe 0 is the oldest one still on screen.
func pipe_x(k: int, s := state) -> int:
	return PIPE_LEFT * FP + k * spacing - s[PIPE_PHASE]

## Pipe k's gap center in pixels, derived from the PRNG state stored in `s`.
func gap_y(k: int, s := state) -> int:
	var r: int = s[PRNG]
	for i in k + 1:
		r = next_random(r)
	return GAP_MIN + (r >> 8) % (GAP_MAX - GAP_MIN + 1)

## Scrolls pipes, awards points, and rolls the PRNG when a pipe is recycled.
func move_pipes() -> void:
	state[PIPE_PHASE] += pipe_speed
	for p in 2:
		if is_dead(p):
			continue
		var bird_x: int = BIRD_X[p] * FP
		for k in 2:
			var x := pipe_x(k)
			if x <= bird_x and x + pipe_speed > bird_x:
				state[STATUS] += 4 if p == 0 else 1 << 16
	if state[PIPE_PHASE] >= 0:
		state[PIPE_PHASE] -= spacing
		state[PRNG] = next_random(state[PRNG])

func _bird_hits(p: int, s: PackedInt64Array) -> bool:
	var y: int = s[P1_Y + p * 2]
	if y + BIRD_HALF_H * FP >= GROUND_Y * FP:
		return true
	var bird_x: int = BIRD_X[p]
	for k in 2:
		if absi(pipe_x(k, s) - bird_x * FP) < (PIPE_HALF_W + BIRD_HALF_W) * FP:
			if absi(y - gap_y(k, s) * FP) > ((gap * FP) >> 1) - BIRD_HALF_H * FP:
				return true
	return false
