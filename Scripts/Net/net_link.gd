class_name NetLink extends RefCounted
## Support file for Phase 3 (prepared before recording, used from Phase 3 on).
## Builds and reads match packets. Every packet repeats unacknowledged inputs.

enum { PKT_TICK = 10, PKT_SNAP = 11 }

var _c: NetcodeController


func _init(controller: NetcodeController) -> void:
	_c = controller


func send(match_id: int, judged: int, snapshot_every: int) -> void:
	var burst := _c.wan.burst_enabled
	var packet := _c.rules.header(PKT_TICK, match_id, burst)
	packet.append_array(_c.inputs.encode())
	_c.wan.send(packet)
	if _c.is_host and _c.tick > 0 and judged > 0 and _c.tick % snapshot_every == 0:
		var snapshot := _c.rules.header(PKT_SNAP, match_id, burst)
		snapshot.append_array(_c.sim.saved(mini(judged, _c.tick - 1)))
		_c.wan.send(snapshot)


## Applies a packet's header and inputs. Returns the earliest tick to re-simulate.
func read(p: PackedInt64Array) -> int:
	var h := AuthorityBase.HEADER
	var rewind := _c.rules.read_header(p, _c.is_host)
	if not _c.is_host:
		_c.wan.burst_enabled = p[8] == 1
	if p[0] == PKT_TICK and p.size() == h + 4:
		rewind = mini(rewind, _c.inputs.decode(p[h], p[h + 1], p[h + 2], p[h + 3], _c.tick))
	return rewind


func is_snapshot(p: PackedInt64Array) -> bool:
	return p[0] == PKT_SNAP and p.size() == AuthorityBase.HEADER + NetSim.SIZE and not _c.is_host


## Client only: a confirmed tick that differs from the host is a real desync.
func check_snapshot(snapshot: PackedInt64Array) -> int:
	var t: int = snapshot[NetSim.TICK]
	if t < 0 or t >= _c.inputs.confirmed or t >= _c.tick or _c.tick - t >= NetSim.RING - 1:
		return InputLog.NEVER
	if _c.sim.saved(t) == snapshot:
		return InputLog.NEVER
	_c.stats.desyncs += 1
	_c.sim.ring[t & (NetSim.RING - 1)] = snapshot
	return t
