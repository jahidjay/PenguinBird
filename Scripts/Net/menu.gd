extends Node
## Support file for Phases 2-4 (prepared before recording).
## Main menu and UDP lobby: connects two peers and starts them together.
## Phase 2 shows the lobby; the match itself runs once the Phase 3 live files exist.

enum { PKT_HELLO = 1, PKT_WELCOME, PKT_START, PKT_ACK }

@export_file("*.tscn") var single_player_scene := "res://Scenes/main.tscn"
@export var port := 7777 ## Any free port above 1024; the host binds it, the client uses a random one.
@export var default_ip := "127.0.0.1"
@export var start_lead_ms := 3000 ## 3 s countdown: plenty of time for START to arrive even after resends.
@export var resend_ms := 150 ## Just over one 120 ms round trip, so a lost HELLO/START is retried quickly.

var _is_host := false
var _connected := false
var _starting := false
var _match := 0
var _seq := 0
var _sent_at := {}
var _accepted_seq := -1
var _config := PackedInt64Array()
var _begin_at := -1
var _next_send := 0

@onready var ctl: NetcodeController = $NetcodeController
@onready var _main: Control = $UI/MainPanel
@onready var _lobby: Control = $UI/LobbyPanel
@onready var _status: Label = $UI/LobbyPanel/Status
@onready var _ip: LineEdit = $UI/LobbyPanel/Ip
@onready var _host_btn: Button = $UI/LobbyPanel/Host
@onready var _join_btn: Button = $UI/LobbyPanel/Join
@onready var _start_btn: Button = $UI/LobbyPanel/StartMatch


func _ready() -> void:
	_ip.text = default_ip
	$UI/MainPanel/Start.pressed.connect(func() -> void: get_tree().change_scene_to_file(single_player_scene))
	$UI/MainPanel/Multiplayer.pressed.connect(func() -> void: _main.hide(); _lobby.show())
	$UI/LobbyPanel/Back.pressed.connect(get_tree().reload_current_scene)
	_host_btn.pressed.connect(host_match)
	_join_btn.pressed.connect(join_match)
	_start_btn.pressed.connect(start_match)
	ctl.wan.packet_received.connect(_on_packet)
	ctl.match_over.connect(_on_match_over)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().reload_current_scene()


func host_match() -> void:
	_is_host = ctl.wan.host(port) == OK
	_open(_is_host, "Waiting for second player to join...")


func join_match() -> void:
	_open(ctl.wan.join(_ip.text.strip_edges(), port) == OK, "Connecting...")


func start_match() -> void:
	_match += 1
	_config = ctl.make_config()
	_sent_at.clear()
	_starting = true
	_next_send = 0
	_start_btn.disabled = true


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now >= _next_send:
		_next_send = now + resend_ms
		if not _is_host and not _connected and _host_btn.disabled:
			ctl.wan.send([PKT_HELLO])
		elif _starting:
			_seq += 1
			_sent_at[_seq] = now
			var packet: PackedInt64Array = [PKT_START, _match, _seq]
			packet.append_array(_config)
			ctl.wan.send(packet)
	if _begin_at >= 0:
		_status.text = "Starting in %d..." % ceili((_begin_at - now) / 1000.0)
		if now >= _begin_at:
			_begin_at = -1
			if not NetcodeController.live_ready():
				_status.text = "Match %d: both peers started together.\n(The match loop is written in Phase 3.)" % _match
				_start_btn.disabled = not _is_host
				return
			_lobby.hide()
			ctl.begin(_match, _is_host, _config)


func _on_packet(p: PackedInt64Array) -> void:
	if p.is_empty():
		return
	match p[0]:
		PKT_HELLO when _is_host:
			ctl.wan.send([PKT_WELCOME])
			if not _connected:
				_connected = true
				_status.text = "Player 2 Connected!"
				_start_btn.disabled = false
		PKT_WELCOME when not _is_host and not _connected:
			_connected = true
			_status.text = "Connected! Waiting for host to start..."
		PKT_START when not _is_host and p.size() == 11:
			if p[1] > _match:
				_match = p[1]
				_accepted_seq = p[2]
				_config = p.slice(3)
				_begin_at = Time.get_ticks_msec() + start_lead_ms
			if p[1] == _match:
				ctl.wan.send([PKT_ACK, _match, _accepted_seq])
		PKT_ACK when _is_host and _starting and p.size() == 3 and p[1] == _match:
			if _sent_at.has(p[2]):
				var sent: int = _sent_at[p[2]]
				var rtt := Time.get_ticks_msec() - sent
				_begin_at = sent + (rtt >> 1) + start_lead_ms # Align with the client's clock.
				_starting = false


func _on_match_over(p1_score: int, p2_score: int) -> void:
	var result := "Draw!" if p1_score == p2_score else "P%d Wins!" % (1 if p1_score > p2_score else 2)
	_status.text = "%s  %d : %d\n%s" % [result, p1_score, p2_score, "Start a rematch?" if _is_host else "Waiting for host..."]
	_start_btn.disabled = not _is_host
	_lobby.show()


func _open(opened: bool, message: String) -> void:
	_status.text = message if opened else "Could not open UDP port %d." % port
	if not opened:
		return
	_host_btn.disabled = true
	_join_btn.disabled = true
	_ip.editable = false
