class_name NetcodeHud extends PanelContainer
## Support file for Phase 3 (prepared before recording, used from Phase 3 on).
## Corner telemetry overlay with pass/fail colors against the benchmark targets.

@export var controller: NetcodeController
@export var target_delay_ms := 50.0
@export var target_snap_px := 12.0
@export var target_upload_kbps := 15.0
@export var pass_color := Color("7CFC8A")
@export var fail_color := Color("FF7A7A")

@onready var _stats: RichTextLabel = $Rows/Stats
@onready var _burst: CheckButton = $Rows/Burst


func _ready() -> void:
	_burst.toggled.connect(func(on: bool) -> void: controller.wan.burst_enabled = on)
	hide()


func _process(_delta: float) -> void:
	visible = controller.running and controller.debug_tools
	if not visible:
		return
	_burst.disabled = not controller.is_host
	_burst.set_pressed_no_signal(controller.wan.burst_enabled)
	var s := controller.stats
	var active := controller.rules.mode_at(controller.tick)
	_stats.text = "[b]%d %s[/b]\nDelay %s  Snap %s (raw %.0f)\nPhantom %s  Desync %s  Up %s" % [
		active + 1,
		NetcodeController.MODE_NAMES[active],
		_paint("%.0fms" % s.delay_ms, s.delay_ms <= target_delay_ms),
		_paint("%.0fpx" % s.max_snap_px, s.max_snap_px <= target_snap_px),
		s.max_raw_error_px,
		_paint(str(s.phantoms), s.phantoms == 0),
		_paint(str(s.desyncs), s.desyncs == 0),
		_paint("%.1fKB/s" % controller.wan.upload_kbps, controller.wan.upload_kbps <= target_upload_kbps),
	]


func _paint(text: String, passed: bool) -> String:
	var color := pass_color if passed else fail_color
	return "[color=#%s]%s[/color]" % [color.to_html(false), text]
