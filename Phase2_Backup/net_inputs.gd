class_name NetInputs extends RefCounted
## 128-tick input history for both players, with redundant loss-proof encoding.

const NEVER := 1 << 62
const WINDOW := 62 # Ticks of input carried by every packet.

var confirmed := 0 ## First tick whose remote input is still unknown.
var next_local := 0
var peer_ack := 0

var me: int
var _log: Array[PackedInt64Array] = [PackedInt64Array(), PackedInt64Array()]


func _init(local_player: int) -> void:
	me = local_player
	for entries in _log:
		entries.resize(NetSim.RING)
		entries.fill(-1)


## Returns 0 or 1, or -1 when the input for tick t is unknown.
func at(p: int, t: int) -> int:
	var entry := _log[p][t & NetSim.RING_MASK]
	return entry & 1 if entry >> 1 == t else -1


func predicted(p: int, t: int) -> int:
	return maxi(at(p, t), 0)


## Fills local input up to target. Returns true if target was newly written.
func write_local(target: int, flap: bool) -> bool:
	var wrote := next_local <= target
	while next_local <= target:
		var bit := int(flap and next_local == target)
		_log[me][next_local & NetSim.RING_MASK] = (next_local << 1) | bit
		next_local += 1
	return wrote


## Sends every input the peer has not acknowledged: [start, count, bits, ack].
func encode() -> PackedInt64Array:
	var count := mini(next_local - peer_ack, WINDOW)
	var bits := 0
	for i in count:
		bits |= predicted(me, peer_ack + i) << i
	return [peer_ack, count, bits, confirmed]


## Stores remote inputs. Returns the earliest tick needing re-simulation.
func decode(start: int, count: int, bits: int, ack: int, now: int) -> int:
	var other := 1 - me
	var rewind := NEVER
	peer_ack = clampi(ack, peer_ack, next_local)
	for i in clampi(count, 0, WINDOW):
		var t := start + i
		if t < confirmed or t >= confirmed + NetSim.RING or at(other, t) != -1:
			continue
		var flap := (bits >> i) & 1
		_log[other][t & NetSim.RING_MASK] = (t << 1) | flap
		if flap == 1 and t < now:
			rewind = mini(rewind, t)
	var first_new := confirmed
	while at(other, confirmed) != -1:
		confirmed += 1
	return mini(rewind, first_new) if confirmed > first_new else rewind
