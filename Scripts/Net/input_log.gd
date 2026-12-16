@abstract class_name InputLog extends RefCounted
## Support file for Phase 3 (prepared before recording, used from Phase 3 on).
## 128-tick input history for both players. Each entry is (tick << 1) | flap, so a
## stale slot from 128 ticks ago can never be mistaken for the current tick.
## Written live in net_inputs.gd: decode(), which merges the peer's redundant window.

const NEVER := 1 << 62 ## "No rewind": bigger than any real tick.
const WINDOW := 62 ## Ticks of input carried by every packet (fits one 64-bit int).

var confirmed := 0 ## First tick whose remote input is still unknown.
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
