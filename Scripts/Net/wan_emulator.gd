class_name WanEmulator extends Node
## Support file for Phase 2 (prepared before recording). Phase 4 rewrites _pack / _unpack live.
## PacketPeerUDP wrapper that adds latency, jitter, reordering and burst loss on send,
## and measures upload KB/s. One computer can now behave like a bad internet link.

signal packet_received(packet: PackedInt64Array)

const UDP_IP_OVERHEAD := 28 ## Bytes of IPv4 + UDP header on every packet.

@export var emulate := true
@export var base_rtt_ms := 120.0 ## A typical cross-country home connection.
@export var jitter_ms := 35.0 ## Bigger than the 16.7 ms send interval, so packets reorder.
@export_range(0.0, 100.0) var packet_loss_percent := 3.0 ## Bad Wi-Fi.
@export_group("Burst Loss")
@export var burst_enabled := false
@export_range(1.0, 50.0) var burst_loss_percent := 10.0 ## Average loss while bursts are on.
@export_range(2.0, 30.0) var burst_mean_packets := 5.0 ## Mean burst length: longer than a 4-input window.

var sent := 0
var dropped := 0
var bytes_sent := 0 ## Payload plus 28 bytes of UDP/IP header per packet.
var stale_rejected := 0 ## Arrived after a newer packet, so ignored (Phase 4).
var malformed := 0 ## Could not be decoded.
var upload_kbps := 0.0 ## Measured over the last second.

var _udp := PacketPeerUDP.new()
var _queue: Array[Dictionary] = []
var _peer_ip := ""
var _peer_port := 0
var _in_burst := false
var _window_bytes := 0
var _window_start := 0
var _seq := 0
var _newest := -1

func _ready() -> void:
	process_physics_priority = -10 # Deliver packets before the controller ticks.


func _exit_tree() -> void:
	_udp.close()

func host(port: int) -> Error:
	return _udp.bind(port)


func join(ip: String, port: int) -> Error:
	var err := _udp.bind(0)
	if err == OK:
		_set_peer(ip, port)
	return err


func send(packet: PackedInt64Array) -> void:
	if _peer_port == 0:
		return
	sent += 1
	var bytes := _pack(packet)
	bytes_sent += bytes.size() + UDP_IP_OVERHEAD
	_window_bytes += bytes.size() + UDP_IP_OVERHEAD
	if emulate and _should_drop():
		dropped += 1
		return
	if not emulate:
		_udp.put_packet(bytes)
		return
	var one_way := base_rtt_ms * 0.5 + randf_range(-jitter_ms, jitter_ms) * 0.5
	_queue.append({ "due": Time.get_ticks_msec() + maxf(one_way, 0.0), "bytes": bytes })


func _physics_process(_delta: float) -> void:
	_flush_due_packets()
	var now := Time.get_ticks_msec()
	if now - _window_start >= 1000:
		upload_kbps = _window_bytes / float(now - _window_start) # Bytes per ms equals KB/s.
		_window_bytes = 0
		_window_start = now
	while _udp.get_available_packet_count() > 0:
		var bytes := _udp.get_packet()
		var ip := _udp.get_packet_ip()
		var port := _udp.get_packet_port()
		if _peer_port == 0:
			_set_peer(ip, port) # Host locks onto the first peer.
		elif port != _peer_port or ip != _peer_ip:
			continue
		_unpack(bytes)


## ---- Wire format. Phase 4 rewrites these two functions with binary MatchCodec frames. ----
func _pack(packet: PackedInt64Array) -> PackedByteArray:
	return var_to_bytes(packet)


func _unpack(bytes: PackedByteArray) -> void:
	var value: Variant = bytes_to_var(bytes)
	if value is PackedInt64Array:
		packet_received.emit(value)
	else:
		malformed += 1
## ---- End of wire format. ----

func _next_seq() -> int:
	_seq = (_seq + 1) & 0xFFFF
	return _seq

func _deliver_frame(frame: Dictionary, is_newer: Callable) -> void:
	if frame.is_empty():
		malformed += 1
	elif _newest >= 0 and not is_newer.call(frame.seq, _newest):
		stale_rejected += 1
	else:
		_newest = frame.seq
		packet_received.emit(frame.values)

## Each due packet leaves independently, so jitter produces real reordering.
func _flush_due_packets() -> void:
	var now := Time.get_ticks_msec()
	var waiting: Array[Dictionary] = []
	for item in _queue:
		if item.due <= now:
			_udp.put_packet(item.bytes)
		else:
			waiting.append(item)
	_queue = waiting

## Random loss plus a two-state burst model averaging burst_loss_percent.
func _should_drop() -> bool:
	if burst_enabled:
		var loss := burst_loss_percent / 100.0
		var enter_chance := loss / (burst_mean_packets * (1.0 - loss))
		_in_burst = randf() >= 1.0 / burst_mean_packets if _in_burst else randf() < enter_chance
		if _in_burst:
			return true
	return randf() * 100.0 < packet_loss_percent

func _set_peer(ip: String, port: int) -> void:
	_peer_ip = ip
	_peer_port = port
	_udp.set_dest_address(ip, port)
