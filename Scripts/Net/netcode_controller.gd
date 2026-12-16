class_name NetcodeController extends Node
## Support file for Phase 3 (prepared before recording, used from Phase 3 on).
## Runs a match: one 60 Hz tick loop, three netcode modes, rollback on late inputs.
## The decisions are written live and loaded at run time:
##   net_rollback.gd  predict / rewind / re-simulate
##   net_inputs.gd    merge the peer's redundant input window
##   net_authority.gd host-scheduled mode switches and lag-compensated kills

signal match_over(p1_score: int, p2_score: int)

enum { LOCKSTEP, ROLLBACK, LAG_COMP }
const MODE_NAMES := ["InputDelayLockstep", "PredictionRollback", "LagCompensatedHitbox"]

## Video/testing only. Off: no HUD, no emulated lag, hotkeys off, rollback mode.
@export var debug_tools := true
@export_enum("InputDelayLockstep", "PredictionRollback", "LagCompensatedHitbox") var mode := 1
@export var input_delay_ticks := 3 ## Lockstep: input scheduled 50 ms ahead to hide part of the network wait.
@export var max_rollback_ticks := 20 ## 333 ms of prediction: covers a 120 ms RTT plus a burst.
@export var snapshot_every_ticks := 6 ## Host sends a CRC-checked snapshot 10 times a second.
@export var smoothing_px_per_tick := 4.0 ## On-screen correction speed: well under the 12 px snap gate.
@export_group("Simulation")
@export var gravity := 900
@export var flap_speed := 420
@export var max_fall := 300
@export var pipe_speed := 150
@export var pipe_spacing := 300
@export var pipe_gap := 152

var sim: NetSim
var inputs: InputLog
var rules: AuthorityBase
var stats := NetTelemetry.new()
var running := false
var is_host := false
var tick := 0

var _link := NetLink.new(self)
var _rollback: Variant ## NetRollback script (static functions).
var _match := 0
var _judged := 0
var _rewind_to := InputLog.NEVER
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

## True once the Phase 3 live files exist, so the Phase 2 lobby can run before them.
static func live_ready() -> bool:
	for f in ["net_rollback", "net_inputs", "net_authority"]:
		if not ResourceLoader.exists("res://Scripts/Net/%s.gd" % f):
			return false
	return true

func begin(match_id: int, host_peer: bool, cfg: PackedInt64Array) -> void:
	_rollback = load("res://Scripts/Net/net_rollback.gd")
	sim = NetSim.new(cfg)
	inputs = load("res://Scripts/Net/net_inputs.gd").new(0 if host_peer else 1)
	rules = load("res://Scripts/Net/net_authority.gd").new(cfg[7])
	stats = NetTelemetry.new()
	_match = match_id
	is_host = host_peer
	tick = 0
	_judged = 0
	_rewind_to = InputLog.NEVER
	_pending_us = 0
	_shown_mode = -1
	_over = false
	running = true

## Input for player p on tick t: known or predicted ("no flap"), plus any host KILL verdict.
func input_for(p: int, t: int) -> int:
	return inputs.predicted(p, t) | rules.kill_bit(p, t)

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
	if _rollback.can_advance(self, active):
		_rollback.advance(self)
		tick += 1
	stats.ease_error(smoothing_px_per_tick)
	_link.send(_match, _judged, snapshot_every_ticks)
	_check_match_over()

func _apply_rewind() -> void:
	_rollback.apply_rewind(self, _rewind_to)
	_rewind_to = InputLog.NEVER

func _on_packet(p: PackedInt64Array) -> void:
	if not running or p.size() < AuthorityBase.HEADER or p[1] != _match:
		return
	_rewind_to = mini(_rewind_to, _link.read(p))
	if _link.is_snapshot(p):
		_apply_rewind()
		_rewind_to = _link.check_snapshot(p.slice(AuthorityBase.HEADER))

func _check_match_over() -> void:
	var t := mini(inputs.confirmed, tick) - 1
	if _over or t < 0 or tick - t >= NetSim.RING:
		return
	var s := sim.saved(t)
	if sim.is_dead(0, s) and sim.is_dead(1, s):
		_over = true
		match_over.emit(sim.score(0, s), sim.score(1, s))
