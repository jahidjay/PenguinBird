@abstract class_name TransportKit extends SceneTree
## Support file for Phase 2 (prepared before recording).
## Seeded virtual WAN for the packet-policy benchmark: 2 endpoints, 120 ms RTT,
## 35 ms jitter, 3% loss, optional burst loss, sequence numbers that wrap.
## Written live in transport_bench.gd: window() = how many inputs each packet repeats,
## and accept() = what the receiver does with an arriving packet.
## PacketCodec and AckTracker (also written live) are loaded at run time.

enum { BARE, SLIDING, ADAPTIVE, ACKED }
const POLICIES := ["BareSingleTick", "SlidingWindow4", "Adaptive30Hz", "AckedWindow32"]
const SEEDS := 20 ## 20 seeded runs per policy, so one lucky loss pattern can't decide.
const TICKS := 3600 ## 60 s of play at 60 Hz.
const DRAIN := 60 ## 1 s extra after the last input, so late packets can still land.
const ADAPTIVE_MAX := 8 ## Adaptive30Hz grows its window 2 -> 8 on loss.
const FIRST_SEQ := 65000 ## Forces the uint16 wrap during every run.
const RTT_MS := 120.0 ## A typical cross-country home connection.
const JITTER_MS := 35.0 ## Larger than the 16.7 ms send interval, so packets really reorder.
const BASE_LOSS := 0.03 ## 3%: bad Wi-Fi.
const BURST_LOSS := 0.10 ## 10% average loss, arriving in bursts.
const BURST_MEAN_TICKS := 5.0 ## Bursts last ~5 packets: longer than SlidingWindow4 can cover.
const MAX_KBPS := 15.0 ## Upload budget per player.
const MAX_DROP_PCT := 0.5 ## At most 1 input in 200 may be lost for good.
const UDP_IP_OVERHEAD := 28 ## IPv4 header 20 B + UDP header 8 B, counted on every packet.

var rng := RandomNumberGenerator.new()
var codec: Variant ## PacketCodec script (written live).
var tracker: Variant ## AckTracker script (written live).

## Written live in transport_bench.gd (5 lines): window() and accept().
@abstract func window(me: Dictionary, t: int, policy: int) -> int
@abstract func accept(me: Dictionary, p: Dictionary) -> void

## AckedWindow32 size: everything from the oldest unconfirmed input up to t, capped at 32.
func acked_window(me: Dictionary, t: int) -> int:
	while me.oldest < t and me.covered[me.oldest] == 1:
		me.oldest += 1
	return clampi(t - me.oldest + 1, 1, 32)

## Marks every input mask carried by packet `seq` as received and counts any stale out-of-order tick.
func record_inputs(me: Dictionary, seq: int, masks: PackedByteArray) -> void:
	var tick: int = (seq - FIRST_SEQ) & 0xFFFF
	if tick <= me.newest:
		me.stale += 1
	me.newest = tick
	for i in mini(masks.size(), tick + 1):
		me.got[tick - i] = 1

func _initialize() -> void:
	codec = load("res://Scripts/Net/packet_codec.gd")
	tracker = load("res://Scripts/Net/ack_tracker.gd")
	var started := Time.get_ticks_msec()
	var units := _unit_tests()
	print("Wrap and codec tests: ", "PASS" if units else "FAIL")
	var udp := _udp_loopback()
	print("Real UDP loopback: ", "PASS" if udp else "FAIL")
	print("policy           network  KB/s   drop%   stale  result")
	var winner := -1
	for policy in POLICIES.size():
		var clean := true
		for burst in [false, true]:
			var r := _bench(policy, burst)
			var ok: bool = r.kbps <= MAX_KBPS and r.drop < MAX_DROP_PCT and r.stale == 0
			clean = clean and ok
			print("%-16s %-8s %5.2f  %6.3f  %5d  %s" % [POLICIES[policy], "burst" if burst else "normal",
					r.kbps, r.drop, r.stale, "PASS" if ok else "FAIL"])
		if clean and winner < 0:
			winner = policy
	print("WINNER: ", POLICIES[winner] if winner >= 0 else "none")
	print("Runtime: %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	var passed := units and udp and winner >= 0
	print("RESULT: ", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)

func _bench(policy: int, burst: bool) -> Dictionary:
	var bytes := 0
	var missing := 0
	var stale := 0
	for run in SEEDS:
		rng.seed = hash([policy, burst, run])
		var r := _run(policy, burst)
		bytes += r.bytes
		missing += r.missing
		stale += r.stale
	return {
		kbps = bytes / 2.0 / (SEEDS * (TICKS + DRAIN) / 60.0) / 1000.0,
		drop = 100.0 * missing / (2.0 * SEEDS * TICKS),
		stale = stale,
	}

func _run(policy: int, burst: bool) -> Dictionary:
	var ends := [_endpoint(), _endpoint()]
	var flight: Array[Dictionary] = []
	var in_burst := false
	var bytes := 0
	for t in TICKS + DRAIN:
		if burst:
			var enter := BURST_LOSS / (BURST_MEAN_TICKS * (1.0 - BURST_LOSS))
			in_burst = rng.randf() >= 1.0 / BURST_MEAN_TICKS if in_burst else rng.randf() < enter
		var now := t * 1000.0 / 60.0
		_deliver(flight, now, ends)
		if policy == ADAPTIVE and t % 2 == 0:
			continue # 30 Hz: every other tick.
		for side in 2:
			var packet := _build(ends[side], t, policy)
			bytes += packet.size() + UDP_IP_OVERHEAD
			if not in_burst and rng.randf() >= BASE_LOSS:
				var delay := RTT_MS * 0.5 + rng.randf_range(-JITTER_MS, JITTER_MS) * 0.5
				flight.append({due = now + delay, to = 1 - side, bytes = packet})
	_deliver(flight, INF, ends)
	var missing := 0
	for e: Dictionary in ends:
		for t in TICKS:
			missing += 1 - e.got[t]
	return {bytes = bytes, missing = missing, stale = ends[0].stale + ends[1].stale}

## One player's records. `oldest` = first own tick the peer has not confirmed yet.
func _endpoint() -> Dictionary:
	var got := PackedByteArray()
	got.resize(TICKS + DRAIN)
	var acks: Variant = tracker.new()
	acks.ack = (FIRST_SEQ - 1) & 0xFFFF # Seed: the packet "before" the first one.
	return {acks = acks, got = got, newest = -1, stale = 0, history = 2, clean = 0, sent = [],
			counts = got.duplicate(), covered = got.duplicate(), oldest = 0}

func _build(me: Dictionary, t: int, policy: int) -> PackedByteArray:
	var count := window(me, t, policy)
	var masks := PackedByteArray()
	for i in mini(count, t + 1):
		masks.append((t - i) & 1) # Input of tick t - i (pattern is irrelevant, arrival is measured).
	me.counts[t] = masks.size()
	me.sent.append((FIRST_SEQ + t) & 0xFFFF)
	return codec.encode(FIRST_SEQ + t, me.acks.ack, me.acks.ack_bits, masks)

func _deliver(flight: Array[Dictionary], now: float, ends: Array) -> void:
	var waiting: Array[Dictionary] = []
	for item in flight:
		if item.due > now:
			waiting.append(item)
			continue
		var me: Dictionary = ends[item.to]
		var p: Dictionary = codec.decode(item.bytes)
		_adapt(me, p)
		_mark_covered(me, p)
		accept(me, p)
	flight.assign(waiting)

## Adaptive30Hz: grow the window on a confirmed loss, shrink after 2 s without one.
func _adapt(me: Dictionary, p: Dictionary) -> void:
	var lost := false
	while me.sent.size() > 0 and ((p.ack - int(me.sent[0])) & 0xFFFF) < 0x8000 and ((p.ack - int(me.sent[0])) & 0xFFFF) >= 8:
		lost = lost or not tracker.confirms(p.ack, p.ack_bits, me.sent[0])
		me.sent.pop_front()
	me.clean = 0 if lost else me.clean + 1
	if lost:
		me.history = mini(me.history + 2, ADAPTIVE_MAX)
	elif me.clean >= 120:
		me.clean = 0
		me.history = maxi(me.history - 2, 2)

## Every packet the peer confirms marks the inputs it carried as delivered.
func _mark_covered(me: Dictionary, p: Dictionary) -> void:
	for behind in 33:
		var seq: int = (p.ack - behind) & 0xFFFF
		var tick := (seq - FIRST_SEQ) & 0xFFFF
		if tick < me.counts.size() and me.counts[tick] > 0 and tracker.confirms(p.ack, p.ack_bits, seq):
			for i in me.counts[tick]:
				me.covered[tick - i] = 1

func _unit_tests() -> bool:
	var ok: bool = tracker.is_newer(0, 65535) and not tracker.is_newer(65535, 0)
	var a: Variant = tracker.new()
	a.ack = 65533
	ok = ok and a.receive(65534) and a.receive(1) and not a.receive(65535) and not a.receive(1)
	ok = ok and tracker.confirms(a.ack, a.ack_bits, 65535) and not tracker.confirms(a.ack, a.ack_bits, 0)
	var p: Dictionary = codec.decode(codec.encode(65535, 7, 0xF0000001, PackedByteArray([1, 0, 1])))
	ok = ok and p.seq == 65535 and p.ack == 7 and p.ack_bits == 0xF0000001 and p.masks.size() == 3
	return ok and codec.decode(PackedByteArray([1, 2, 3])).is_empty()

func _udp_loopback() -> bool:
	var rx := PacketPeerUDP.new()
	var tx := PacketPeerUDP.new()
	if rx.bind(17891, "127.0.0.1") != OK:
		return false
	tx.set_dest_address("127.0.0.1", 17891)
	var sent: PackedByteArray = codec.encode(65535, 12, 3, PackedByteArray([1, 0, 1, 1]))
	tx.put_packet(sent)
	for _try in 100:
		if rx.get_available_packet_count() > 0:
			break
		OS.delay_msec(5)
	var got := rx.get_packet() if rx.get_available_packet_count() > 0 else PackedByteArray()
	rx.close()
	tx.close()
	return got == sent
