@abstract class_name AuthorityBase extends RefCounted
## Support file for Phase 3 (prepared before recording, used from Phase 3 on).
## Host-owned match rules: packet header, mode-switch requests and kill flags.
## Written live in net_authority.gd (4 lines): mode_at(), schedule_switch(), judge_hits().

const HEADER := 9 ## type, match, old mode, mode, switch tick, kill 1, kill 2, wanted, burst
const SWITCH_LEAD_TICKS := 30 ## 500 ms: more than one RTT, so the client hears about a switch in time.
const SWITCH_COOLDOWN_TICKS := 60 ## 1 s: mashing 1/2/3 can't flood switches.

var wanted: int
var kills := [-1, -1] ## Tick each bird was judged dead, or -1.

var _old_mode: int
var _mode: int
var _switch_tick := 0
var _request := 0
var _peer_request := 0
var _rewind := InputLog.NEVER

@abstract func mode_at(t: int) -> int
@abstract func schedule_switch(tick: int) -> void
@abstract func judge_hits(sim: NetSim, from_tick: int, to_tick: int) -> int

func _init(start_mode: int) -> void:
	wanted = start_mode
	_old_mode = start_mode
	_mode = start_mode

func kill_bit(p: int, t: int) -> int:
	return NetSim.KILL if kills[p] == t else 0

func request_mode(new_mode: int) -> void:
	wanted = new_mode
	_request += 1

func take_rewind() -> int:
	var t := _rewind
	_rewind = InputLog.NEVER
	return t

## Schedules a mode change `lead` ticks in the future once `cooldown` ticks have elapsed.
func try_switch(tick: int, cooldown: int, lead: int) -> void:
	if wanted != _mode and tick >= _switch_tick + cooldown:
		_old_mode = _mode
		_mode = wanted
		_switch_tick = tick + lead

## Tests saved confirmed snapshots across `from_tick .. to_tick` when `mode_fn` selects LAG_COMP.
func judge_range(sim: NetSim, from_tick: int, to_tick: int, mode_fn: Callable) -> int:
	for t in range(from_tick, to_tick):
		var hits := sim.hit_mask(sim.saved(t)) if mode_fn.call(t) == NetcodeController.LAG_COMP else 0
		for p in 2:
			if hits & (1 << p) and kills[p] < 0:
				kills[p] = t
				_rewind = mini(_rewind, t)
	return maxi(from_tick, to_tick)

func header(type: int, match_id: int, burst: bool) -> PackedInt64Array:
	return [type, match_id, _old_mode, _mode, _switch_tick, kills[0], kills[1], (_request << 2) | wanted, int(burst)]

## Applies the peer's header. Returns the earliest tick needing re-simulation.
func read_header(p: PackedInt64Array, is_host: bool) -> int:
	if is_host:
		if p[7] >> 2 > _peer_request: # Sequenced, so a reordered packet can't undo a switch.
			_peer_request = p[7] >> 2
			wanted = clampi(p[7] & 3, 0, 2)
		return InputLog.NEVER
	var rewind := InputLog.NEVER
	if p[4] > _switch_tick:
		_old_mode = clampi(p[2], 0, 2)
		_mode = clampi(p[3], 0, 2)
		_switch_tick = p[4]
		rewind = _switch_tick
	for i in 2:
		if p[5 + i] >= 0 and kills[i] < 0:
			kills[i] = p[5 + i]
			rewind = mini(rewind, kills[i])
	return rewind
