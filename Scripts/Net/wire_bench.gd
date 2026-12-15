extends SceneTree
## Support file for Phase 4 (prepared before recording). Run live on camera.
## Headless Phase 4 gate: MatchCodec tests, then live rollback matches over real UDP.
## MatchCodec is written live, so it is loaded at run time.

const SECONDS := 20
const BASE_PORT := 17950
const MAX_KBPS := 15.0
const MAX_DELAY_MS := 50.0
const MAX_SNAP_PX := 12.0
const FUZZ := 20000
const NETWORKS := ["normal", "burst", "release"] ## release: emulation off, like the zip.

var _index := -1
var _host: NetcodeController
var _client: NetcodeController
var _frames := 0
var _started_ms := 0
var _ok := true
var codec: Variant ## MatchCodec script (written live).
const MAGIC := 0x50

func _initialize() -> void:
	codec = load("res://Scripts/Net/match_codec.gd")
	_ok = _codec_tests() and _live_path_is_binary()
	print("network  up_KB/s  stale  malformed  delay_ms  snap_px  phantom  desync  crc    result")
	physics_frame.connect(_on_physics)
	_next_run.call_deferred() # The root node is ready after _initialize.

func _codec_tests() -> bool:
	var edges: PackedInt64Array = [0, -1, 1, 63, -64, 64, 300, 1 << 31, -(1 << 62), 1 << 62, 0x7FFFFFFFFFFFFFFF, -0x7FFFFFFFFFFFFFFF - 1]
	var f: Dictionary = codec.decode(codec.encode(65535, edges))
	var ok: bool = not f.is_empty() and f.seq == 65535 and f.values == edges
	var good: PackedByteArray = codec.encode(7, [10, 1, -1])
	var trailing := good.duplicate()
	trailing.append(0)
	var padded := PackedByteArray([MAGIC, 7, 0, 1, 0x80, 0x00]) # 0 written in 2 bytes.
	for bad in [PackedByteArray(), good.slice(0, good.size() - 1), trailing, padded,
			PackedByteArray([0x51, 7, 0, 0]), PackedByteArray([MAGIC, 0, 0, 33])]:
		ok = ok and codec.decode(bad).is_empty()
	print("Codec round trip and malformed tests: ", "PASS" if ok else "FAIL")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var accepted := 0
	for _i in FUZZ:
		var junk := PackedByteArray()
		for _b in rng.randi_range(0, 40):
			junk.append(rng.randi() & 0xFF)
		if rng.randf() < 0.5 and junk.size() > 3:
			junk[0] = MAGIC
			junk[3] = junk[3] % 8
		var d: Dictionary = codec.decode(junk)
		if not d.is_empty():
			accepted += 1
			ok = ok and codec.encode(d.seq, d.values) == junk
	print("Fuzz: %d random frames, %d decoded, all canonical: %s" % [FUZZ, accepted, "PASS" if ok else "FAIL"])
	return ok

func _live_path_is_binary() -> bool:
	var src := FileAccess.get_file_as_string("res://Scripts/Net/wan_emulator.gd")
	var ok := not src.is_empty() and not src.contains("var_to_bytes") and not src.contains("bytes_to_var")
	print("Live path free of var_to_bytes: ", "PASS" if ok else "FAIL")
	return ok

func _next_run() -> void:
	_index += 1
	if _index >= NETWORKS.size():
		print("RESULT: ", "PASS" if _ok else "FAIL")
		quit(0 if _ok else 1)
		return
	_host = _make_peer()
	_client = _make_peer()
	_host.wan.host(BASE_PORT + _index)
	_client.wan.join("127.0.0.1", BASE_PORT + _index)
	var cfg: PackedInt64Array = [900, 420, 300, 150, 300, 152, 7919 + _index, NetcodeController.ROLLBACK]
	_host.begin(1, true, cfg)
	_client.begin(1, false, cfg)
	_frames = 0
	_started_ms = Time.get_ticks_msec()

func _make_peer() -> NetcodeController:
	var peer := NetcodeController.new()
	var wan := WanEmulator.new()
	wan.name = "WanEmulator"
	wan.burst_enabled = _index == 1
	wan.emulate = _index != 2
	peer.add_child(wan)
	root.add_child(peer)
	return peer

func _on_physics() -> void:
	if _host == null or not _host.running:
		return
	_frames += 1
	for peer: NetcodeController in [_host, _client]:
		var me := peer.inputs.me
		var k := 0 if peer.sim.pipe_x(0) > (NetSim.BIRD_X[me] - 60) * NetSim.FP else 1
		if peer.sim.state[NetSim.P1_Y + me * 2] > (peer.sim.gap_y(k) + 12) * NetSim.FP:
			peer.press_flap()
	if _frames >= SECONDS * 60:
		_finish()

func _finish() -> void:
	var seconds := (Time.get_ticks_msec() - _started_ms) / 1000.0
	var kbps := maxi(_host.wan.bytes_sent, _client.wan.bytes_sent) / seconds / 1000.0
	var stale := _host.wan.stale_rejected + _client.wan.stale_rejected
	var bad := _host.wan.malformed + _client.wan.malformed
	var delay := maxf(_host.stats.delay_ms, _client.stats.delay_ms)
	var snap := maxf(_host.stats.max_snap_px, _client.stats.max_snap_px)
	var phantoms := _host.stats.phantoms + _client.stats.phantoms
	var desyncs := _host.stats.desyncs + _client.stats.desyncs
	var t := mini(mini(_host.inputs.confirmed, _client.inputs.confirmed), mini(_host.tick, _client.tick)) - 1
	var crc_ok := StateCodec.checksum(_host.sim.saved(t)) == StateCodec.checksum(_client.sim.saved(t))
	var ok := kbps <= MAX_KBPS and bad == 0 and delay <= MAX_DELAY_MS and snap <= MAX_SNAP_PX \
			and phantoms == 0 and desyncs == 0 and crc_ok
	_ok = _ok and ok
	print("%-8s %7.2f  %5d  %9d  %8.1f  %7.1f  %7d  %6d  %-5s  %s" % [NETWORKS[_index],
			kbps, stale, bad, delay, snap, phantoms, desyncs, "match" if crc_ok else "DIFF", "PASS" if ok else "FAIL"])
	if _index == 0:
		_print_sizes()
	for peer: NetcodeController in [_host, _client]:
		peer.running = false
		peer.queue_free()
	_host = null
	_client = null
	_next_run.call_deferred()

## Old var_to_bytes size vs the new frame, for the two real packet types.
func _print_sizes() -> void:
	var tick := _host.rules.header(NetLink.PKT_TICK, 1, false)
	tick.append_array(_host.inputs.encode())
	var snap := _host.rules.header(NetLink.PKT_SNAP, 1, false)
	snap.append_array(_host.sim.saved(_host.tick - 1))
	for p: PackedInt64Array in [tick, snap]:
		print("  %s packet: var_to_bytes %d B, MatchCodec %d B" % ["TICK" if p == tick else "SNAP",
				var_to_bytes(p).size(), codec.encode(0, p).size()])
