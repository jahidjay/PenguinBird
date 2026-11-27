class_name NetAuthority extends RefCounted
## Host-owned match rules: synchronized mode switches and lag-compensated kills.

const HEADER := 9 # type, match, old mode, mode, switch tick, kill 1, kill 2, wanted, burst
const SWITCH_LEAD_TICKS := 30 # Gives the client time to hear about a switch.
const SWITCH_COOLDOWN_TICKS := 60

var wanted: int
var kills := [-1, -1]

var _old_mode: int
var _mode: int
var _switch_tick := 0
var _request := 0
var _peer_request := 0
var _rewind := NetInputs.NEVER


func _init(start_mode: int) -> void:
	wanted = start_mode
	_old_mode = start_mode
	_mode = start_mode


func mode_at(t: int) -> int:
	return _mode if t >= _switch_tick else _old_mode


func kill_bit(p: int, t: int) -> int:
	return NetSim.KILL if kills[p] == t else 0


func request_mode(new_mode: int) -> void:
	wanted = new_mode
	_request += 1


func schedule_switch(tick: int) -> void:
	if wanted != _mode and tick >= _switch_tick + SWITCH_COOLDOWN_TICKS:
		_old_mode = _mode
		_mode = wanted
		_switch_tick = tick + SWITCH_LEAD_TICKS


## Rewinds hitboxes to each confirmed tick and issues kill verdicts.
func judge_hits(sim: NetSim, from_tick: int, to_tick: int) -> int:
	for t in range(from_tick, to_tick):
		if mode_at(t) != NetcodeController.LAG_COMP:
			continue
		var hits := sim.hit_mask(sim.saved(t))
		for p in 2:
			if hits & (1 << p) and kills[p] < 0:
				kills[p] = t
				_rewind = mini(_rewind, t)
	return maxi(from_tick, to_tick)


func take_rewind() -> int:
	var t := _rewind
	_rewind = NetInputs.NEVER
	return t


func header(type: int, match_id: int, burst: bool) -> PackedInt64Array:
	return [type, match_id, _old_mode, _mode, _switch_tick, kills[0], kills[1], (_request << 2) | wanted, int(burst)]


## Applies the peer's header. Returns the earliest tick needing re-simulation.
func read_header(p: PackedInt64Array, is_host: bool) -> int:
	if is_host:
		if p[7] >> 2 > _peer_request: # Sequenced, so a reordered packet can't undo a switch.
			_peer_request = p[7] >> 2
			wanted = clampi(p[7] & 3, 0, 2)
		return NetInputs.NEVER
	var rewind := NetInputs.NEVER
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
