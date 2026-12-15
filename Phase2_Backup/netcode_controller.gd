class_name NetcodeController extends Node
## Runs a match: one tick loop, three netcode modes, rollback on late inputs.

signal match_over(p1_score: int, p2_score: int)

enum { LOCKSTEP, ROLLBACK, LAG_COMP }
const MODE_NAMES := ["InputDelayLockstep", "PredictionRollback", "LagCompensatedHitbox"]

## Video/testing only. Off: no HUD, no emulated lag, hotkeys off, rollback mode.
@export var debug_tools := true
@export_enum("InputDelayLockstep", "PredictionRollback", "LagCompensatedHitbox") var mode := 1
@export var input_delay_ticks := 3
@export var max_rollback_ticks := 20
@export var snapshot_every_ticks := 6
@export var smoothing_px_per_tick := 4.0
@export_group("Simulation")
@export var gravity := 900
@export var flap_speed := 420
@export var max_fall := 300
@export var pipe_speed := 150
@export var pipe_spacing := 300
@export var pipe_gap := 152

var sim: NetSim
var inputs: NetInputs
var rules: NetAuthority
var stats := NetTelemetry.new()
var running := false
var is_host := false
var tick := 0

var _link := NetLink.new(self)
var _match := 0
var _judged := 0
var _rewind_to := NetInputs.NEVER
var _pending_us := 0
var _shown_mode := -1
var _over := false

@onready var wan: WanEmulator = $WanEmulator

func _ready() -> void:
	wan.packet_received.connect(_on_packet)
	if not debug_tools:
		wan.emulate = false
		mode = ROLLBACK

func make_config() -> PackedInt64Array:
	return [gravity, flap_speed, max_fall, pipe_speed, pipe_spacing, pipe_gap, randi(), mode]

func begin(match_id: int, host_peer: bool, cfg: PackedInt64Array) -> void:
	sim = NetSim.new(cfg)
	inputs = NetInputs.new(0 if host_peer else 1)
	rules = NetAuthority.new(cfg[7])
	stats = NetTelemetry.new()
	_match = match_id
	is_host = host_peer
	tick = 0
	_judged = 0
	_rewind_to = NetInputs.NEVER
	_pending_us = 0
	_shown_mode = -1
	_over = false
	running = true

func press_flap() -> void:
	if running and _pending_us == 0:
		_pending_us = Time.get_ticks_usec()

func _unhandled_input(event: InputEvent) -> void:
	if not running:
		return
	if event.is_action_pressed("jump", false):
		press_flap()
	elif event is InputEventKey and event.pressed and not event.echo:
		if debug_tools and event.keycode >= KEY_1 and event.keycode <= KEY_3:
			rules.request_mode(event.keycode - KEY_1)

func _physics_process(_delta: float) -> void:
	if not running:
		return
	_apply_rewind()
	if is_host:
		rules.schedule_switch(tick)
		_judged = rules.judge_hits(sim, _judged, mini(inputs.confirmed, tick))
		_rewind_to = mini(_rewind_to, rules.take_rewind())
		_apply_rewind()
	var active := rules.mode_at(tick)
	if active != _shown_mode:
		_shown_mode = active
		stats.reset_mode()
	var target := tick + (input_delay_ticks if active == LOCKSTEP else 0)
	if inputs.write_local(target, _pending_us > 0) and _pending_us > 0:
		stats.mark_press(target, _pending_us)
		_pending_us = 0
	if tick < inputs.confirmed + (0 if active == LOCKSTEP else max_rollback_ticks):
		_advance()
		tick += 1
	stats.ease_error(smoothing_px_per_tick)
	_link.send(_match, _judged, snapshot_every_ticks)
	_check_match_over()

## Steps one tick. Unknown remote input is predicted as "no flap".
func _advance() -> void:
	var t: int = sim.state[NetSim.TICK]
	sim.save()
	var p1 := inputs.predicted(0, t) | rules.kill_bit(0, t)
	var p2 := inputs.predicted(1, t) | rules.kill_bit(1, t)
	# A predicted remote bird can't die: only confirmed input may kill it.
	var known := 3 if t < inputs.confirmed else 1 << inputs.me
	sim.step_tick(t, p1, p2, 0 if rules.mode_at(t) == LAG_COMP else known)
	stats.mark_action(t)

## Restores the earliest changed tick and re-simulates up to the present.
func _apply_rewind() -> void:
	if _rewind_to < tick:
		var before := sim.state.duplicate()
		sim.load_tick(_rewind_to)
		while sim.state[NetSim.TICK] < tick:
			_advance()
		stats.record_rewind(before, sim)
	_rewind_to = NetInputs.NEVER

func _on_packet(p: PackedInt64Array) -> void:
	if not running or p.size() < NetAuthority.HEADER or p[1] != _match:
		return
	_rewind_to = mini(_rewind_to, _link.read(p))
	if _link.is_snapshot(p):
		_apply_rewind()
		_rewind_to = _link.check_snapshot(p.slice(NetAuthority.HEADER))

func _check_match_over() -> void:
	var t := mini(inputs.confirmed, tick) - 1
	if _over or t < 0 or tick - t >= NetSim.RING:
		return
	var s := sim.saved(t)
	if sim.is_dead(0, s) and sim.is_dead(1, s):
		_over = true
		match_over.emit(sim.score(0, s), sim.score(1, s))
