class_name NetView extends Node2D
## Support file for Phase 3 (prepared before recording, used from Phase 3 on).
## Draws the shared 2-player arena from the controller's current sim state.

@export var background: Texture2D
@export var ground_texture: Texture2D
@export var pipe_texture: Texture2D
@export var bird_frames: Array[Texture2D] = []
@export_range(0.0, 1.0) var p2_hue_shift := 0.58
@export var ticks_per_wing_frame := 6
@export var controller: NetcodeController

var _ground_x := 0.0

@onready var _birds: Array[Sprite2D] = [$P1, $P2]
@onready var _tags: Array[Label] = [$P1/Tag, $P2/Tag]
@onready var _score: Label = $Score


func _ready() -> void:
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
uniform float hue;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 k = vec3(0.57735);
	float a = hue * TAU;
	COLOR = vec4(c.rgb * cos(a) + cross(k, c.rgb) * sin(a) + k * dot(k, c.rgb) * (1.0 - cos(a)), c.a);
}"""
	var hue_material := ShaderMaterial.new()
	hue_material.shader = shader
	hue_material.set_shader_parameter("hue", p2_hue_shift)
	_birds[1].material = hue_material
	_set_match_visible(false)


func _process(delta: float) -> void:
	var sim := controller.sim
	var live := controller.running and sim != null
	_set_match_visible(live)
	if live and not (sim.is_dead(0) and sim.is_dead(1)):
		_ground_x = fposmod(_ground_x - controller.pipe_speed * delta, ground_texture.get_width())
	if live:
		_update_birds(sim)
		_score.text = "P1  %d : %d  P2" % [sim.score(0), sim.score(1)]
	queue_redraw()


func _draw() -> void:
	draw_texture(background, Vector2(151, 127) - background.get_size() * 0.5)
	if controller.running and controller.sim != null:
		_draw_pipes(controller.sim)
	var ground_top := 427.0
	draw_texture(ground_texture, Vector2(_ground_x - ground_texture.get_width(), ground_top))
	draw_texture(ground_texture, Vector2(_ground_x, ground_top))


func _draw_pipes(sim: NetSim) -> void:
	var size := pipe_texture.get_size()
	for k in 3:
		var x := sim.pipe_x(k) / float(NetSim.FP) - size.x * 0.5
		if x > 288.0:
			continue
		var center := float(sim.gap_y(k))
		var half_gap := sim.gap * 0.5
		draw_texture(pipe_texture, Vector2(x, center + half_gap))
		draw_set_transform(Vector2(x + size.x, center - half_gap), PI) # Flip the top pipe.
		draw_texture(pipe_texture, Vector2.ZERO)
		draw_set_transform(Vector2.ZERO)


func _update_birds(sim: NetSim) -> void:
	for p in 2:
		var bird := _birds[p]
		var y: float = sim.state[NetSim.P1_Y + p * 2] / float(NetSim.FP) + controller.stats.visual_error[p]
		var vy: float = sim.state[NetSim.P1_VY + p * 2] / float(NetSim.FP)
		bird.position = Vector2(NetSim.BIRD_X[p], y)
		bird.rotation = deg_to_rad(clampf(vy * 9.0, -30.0, 90.0))
		bird.modulate.a = 0.45 if sim.is_dead(p) else 1.0
		if not sim.is_dead(p):
			var frame := int(sim.state[NetSim.TICK] / float(ticks_per_wing_frame)) % bird_frames.size()
			bird.texture = bird_frames[frame]
		var you := (p == 0) == controller.is_host
		_tags[p].text = "P%d%s" % [p + 1, " YOU" if you else ""]
		_tags[p].rotation = -bird.rotation


func _set_match_visible(on: bool) -> void:
	for bird in _birds:
		bird.visible = on
	_score.visible = on
