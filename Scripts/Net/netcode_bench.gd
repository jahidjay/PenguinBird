extends SceneTree
## Support file for Phase 3 (prepared before recording). Run live on camera.
## Headless benchmark: two bot-played peers over real localhost UDP with WAN emulation.

const SECONDS := 20
const BASE_PORT := 17900
const MAX_DELAY_MS := 50.0
const MAX_SNAP_PX := 12.0

var _runs: Array[Dictionary] = []
var _index := -1
var _host: NetcodeController
var _client: NetcodeController
var _frames := 0
var _started_ms := 0
var _winner := ""

func _initialize() -> void:
	for mode in 3:
		for burst in [false, true]:
			_runs.append({mode = mode, burst = burst})
	print("mode                  network  delay_ms  ticks/s  snap_px  raw_px  phantom  desync  crc    result")
	physics_frame.connect(_on_physics)
	_next_run.call_deferred()

func _next_run() -> void:
	_index += 1
	if _index >= _runs.size():
		print("WINNER: ", _winner if _winner != "" else "none")
		print("RESULT: ", "PASS" if _winner != "" else "FAIL")
		quit(0 if _winner != "" else 1)
		return
	var run := _runs[_index]
	var port := BASE_PORT + _index
	_host = _make_peer(run.burst)
	_client = _make_peer(run.burst)
	_host.wan.host(port)
	_client.wan.join("127.0.0.1", port)
	var cfg: PackedInt64Array = [900, 420, 300, 150, 300, 152, 7919 + _index, run.mode]
	_host.begin(1, true, cfg)
	_client.begin(1, false, cfg)
	_frames = 0
	_started_ms = Time.get_ticks_msec()

func _make_peer(burst: bool) -> NetcodeController:
	var peer := NetcodeController.new()
	var wan := WanEmulator.new()
	wan.name = "WanEmulator"
	wan.burst_enabled = burst
	peer.add_child(wan)
	root.add_child(peer)
	return peer

func _on_physics() -> void:
	if _host == null or not _host.running:
		return
	_frames += 1
	for peer in [_host, _client]:
		_bot(peer)
	if _frames >= SECONDS * 60:
		_finish()

func _bot(peer: NetcodeController) -> void:
	var me := peer.inputs.me
	var k := 0 if peer.sim.pipe_x(0) > (NetSim.BIRD_X[me] - 60) * NetSim.FP else 1
	if peer.sim.state[NetSim.P1_Y + me * 2] > (peer.sim.gap_y(k) + 12) * NetSim.FP:
		peer.press_flap()

func _finish() -> void:
	var run := _runs[_index]
	var elapsed := (Time.get_ticks_msec() - _started_ms) / 1000.0
	var delay := maxf(_host.stats.delay_ms, _client.stats.delay_ms)
	var snap := maxf(_host.stats.max_snap_px, _client.stats.max_snap_px)
	var raw := maxf(_host.stats.max_raw_error_px, _client.stats.max_raw_error_px)
	var phantoms := _host.stats.phantoms + _client.stats.phantoms
	var desyncs := _host.stats.desyncs + _client.stats.desyncs
	var t := mini(mini(_host.inputs.confirmed, _client.inputs.confirmed), mini(_host.tick, _client.tick)) - 1
	var crc_ok := StateCodec.checksum(_host.sim.saved(t)) == StateCodec.checksum(_client.sim.saved(t))
	var ok := delay <= MAX_DELAY_MS and snap <= MAX_SNAP_PX and phantoms == 0 and desyncs == 0 and crc_ok
	run.ok = ok
	print("%-21s %-8s %8.1f  %7.1f  %7.1f  %6.1f  %7d  %6d  %-5s  %s" % [NetcodeController.MODE_NAMES[run.mode],
			"burst" if run.burst else "normal", delay, _host.tick / elapsed, snap, raw, phantoms, desyncs,
			"match" if crc_ok else "DIFF", "PASS" if ok else "FAIL"])
	if run.burst and ok and _runs[_index - 1].ok and _winner == "":
		_winner = NetcodeController.MODE_NAMES[run.mode]
	for peer in [_host, _client]:
		peer.running = false
		peer.queue_free()
	_host = null
	_client = null
	_next_run.call_deferred()
