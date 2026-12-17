@abstract class_name InputLog extends RefCounted
## Support file for Phase 3 (prepared before recording, used from Phase 3 on).
## 128-tick input history for both players. Each entry is (tick << 1) | flap, so a
## stale slot from 128 ticks ago can never be mistaken for the current tick.
## Written live in net_inputs.gd (4 lines): decode(), which merges the window and triggers rewinds.

const NEVER := 1 << 62 ## "No rewind": bigger than any real tick.
const WINDOW := 62 ## Ticks of input carried by every packet (fits one 64-bit int).

var confirmed := 0 ## First tick whose remote input is still unknown.
var prev_confirmed := 0 ## Value of `confirmed` before the latest merge_window() call.
var next_local := 0
var peer_ack := 0 ## First local tick the peer has not confirmed.
var me: int
var _log: Array[PackedInt64Array] = [PackedInt64Array(), PackedInt64Array()]

## Stores the peer's inputs. Returns the earliest tick that must be re-simulated.
@abstract func decode(start: int, count: int, bits: int, ack: int, now: int) -> int

func _init(local_player: int) -> void:
	me = local_player
	for entries in _log:
		entries.resize(NetSim.RING)
		entries.fill(-1)

## Returns 0 or 1, or -1 when the input for tick t is unknown.
func at(p: int, t: int) -> int:
	var entry := _log[p][t & (NetSim.RING - 1)]
	return entry & 1 if entry >> 1 == t else -1

## Unknown input is predicted as "no flap" (the most common input by far).
func predicted(p: int, t: int) -> int:
	return maxi(at(p, t), 0)

func store(p: int, t: int, flap: int) -> void:
	_log[p][t & (NetSim.RING - 1)] = (t << 1) | flap

## Stores newly arrived remote inputs, advances `confirmed`, and returns the earliest mispredicted flap tick.
func merge_window(start: int, count: int, bits: int, ack: int, now: int) -> int:
	var other := 1 - me
	var rewind := NEVER
	prev_confirmed = confirmed
	peer_ack = clampi(ack, peer_ack, next_local)
	for i in clampi(count, 0, WINDOW):
		var t := start + i
		if t < confirmed or t >= confirmed + NetSim.RING or at(other, t) != -1:
			continue
		var flap := (bits >> i) & 1
		store(other, t, flap)
		if flap == 1 and t < now:
			rewind = mini(rewind, t)
	while at(other, confirmed) != -1:
		confirmed += 1
	return rewind

## Fills local input up to target. Returns true if target was newly written.
func write_local(target: int, flap: bool) -> bool:
	var wrote := next_local <= target
	while next_local <= target:
		store(me, next_local, int(flap and next_local == target))
		next_local += 1
	return wrote

## Sends every input the peer has not acknowledged: [start, count, bits, ack].
func encode() -> PackedInt64Array:
	var count := mini(next_local - peer_ack, WINDOW)
	var bits := 0
	for i in count:
		bits |= predicted(me, peer_ack + i) << i
	return [peer_ack, count, bits, confirmed]
