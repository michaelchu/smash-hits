extends MeshInstance3D

enum Phase { MOVE, SET, SWING, ARMED }

const Training := preload("res://src/progression/training.gd")
const Frame := preload("res://src/presentation/match_frame.gd")
const Config := preload("res://src/simulation/config.gd")
const Art := preload("res://src/presentation/primitives.gd")
const COUNTDOWN := 0.55

var enabled := true
var phase := Phase.MOVE
var progress := 0.0
var landing := Vector3.ZERO
var _config: Config
var _input_delay := 0.0
var _material := ShaderMaterial.new()


func setup(config: Config) -> void:
	configure(config)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 2.2
	mesh = plane
	_material.shader = preload("res://src/presentation/return_guide.gdshader")
	material_override = _material


func configure(config: Config, input_delay := 0.0) -> void:
	_config = config
	_input_delay = input_delay
	scale = Vector3.ONE * config.return_radius
	reset()


func reset() -> void:
	visible = false


static func cue_color(frame: Frame, state: Phase) -> Color:
	if frame.drill >= 0:
		return Art.MINT if frame.receiver == 0 else Art.GOLD
	if frame.return_queued:
		return Art.MINT
	if state == Phase.SWING:
		match frame.auto_shot:
			&"smash", &"jump_smash", &"kill", &"drive", &"half_smash", &"attack_clear":
				return Color("63fa97")
			&"net", &"drop", &"fast_drop", &"slice":
				return Color("ffe166")
			&"lift", &"clear", &"block":
				return Color("ff984f")
	return Color.WHITE


func sync(frame: Frame) -> void:
	var side := frame.network_side if frame.versus or frame.network_seat >= 0 else 0
	var covered := (
		frame.assigned != frame.network_seat if frame.network_seat >= 0 else frame.assigned == 2
	)
	if frame.local_second >= 0:
		side = -1
		covered = frame.assigned not in [0, frame.local_second]
	if (
		frame.drill == Training.Drill.DIVE
		or not enabled
		or not frame.live
		or (side >= 0 and frame.receiver != side)
		or covered
	):
		reset()
		return
	var feet := frame.receiver_position()
	var age := frame.hitter_pose().stroke_age
	if not frame.return_center.is_finite():
		reset()
		return
	position = frame.return_center + Vector3.UP * 0.016
	landing = frame.return_landing
	visible = true
	var late := frame.drill >= 0 and frame.meter.x > frame.meter.z
	if frame.drill == Training.Drill.SMASH:
		late = frame.velocity.y < 0 and frame.bird.y < _config.practice_smash_height
	if late or (frame.velocity.y < 0 and frame.bird.y < _config.min_contact):
		visible = false
		return
	var in_place := feet.distance_to(frame.return_center) <= scale.x
	var swing := frame.hint_side() == frame.receiver
	if frame.swing_pending or frame.return_queued:
		phase = Phase.ARMED
	elif swing:
		phase = Phase.SWING
	else:
		phase = Phase.SET if in_place else Phase.MOVE
	var wait := frame.return_opens - age - _input_delay - frame.hit_window
	progress = clampf(1.0 - wait / COUNTDOWN, 0.0, 1.0)
	if frame.drill >= 0:
		# Practice asks for a specific high contact. Follow its timing bar.
		progress = clampf(frame.meter.x / frame.meter.y, 0, 1) if frame.meter.y > 0 else 0.0
	_material.set_shader_parameter(&"cue", cue_color(frame, phase))
	var jump := Art.GOLD if frame.jump_available else Color.TRANSPARENT
	_material.set_shader_parameter(&"jump_cue", Art.MINT if frame.jump_queued else jump)
	_material.set_shader_parameter(&"progress", progress)
	_material.set_shader_parameter(&"swing", phase == Phase.SWING or frame.return_queued)
