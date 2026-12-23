extends MeshInstance3D

## Suggest one stable place to meet an incoming shot. The live swing cue
## comes from the controller's reach check, independent of this target.
enum Phase { MOVE, SET, SWING, ARMED }

const Flight := preload("res://src/simulation/flight.gd")
const Contacts := preload("res://src/simulation/contacts.gd")
const Movement := preload("res://src/simulation/movement.gd")
const Frame := preload("res://src/presentation/match_frame.gd")
const Config := preload("res://src/simulation/config.gd")
const Art := preload("res://src/presentation/primitives.gd")
const STEP := 1.0 / 60.0
const COUNTDOWN := 0.55

var enabled := true
var phase := Phase.MOVE
var progress := 0.0
var landing := Vector3.ZERO
var _contacts: Contacts
var _config: Config
var _stroke := -1
var _clipped := false
var _opens := INF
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
	_contacts = Contacts.new(Flight.new(config))
	scale = Vector3.ONE * config.reach * 0.55
	reset()


func reset() -> void:
	_stroke = -1
	visible = false


static func cue_color(frame: Frame, state: Phase) -> Color:
	if frame.drill >= 0:
		return Art.MINT if frame.receiver == 0 else Art.GOLD
	if state == Phase.SWING:
		match frame.auto_shot:
			&"smash", &"jump_smash", &"kill", &"drive":
				return Color("63fa97")
			&"net", &"drop":
				return Color("ffe166")
			&"lift", &"clear":
				return Color("ff984f")
	return Color.WHITE


func sync(frame: Frame) -> void:
	var side := frame.network_side if frame.versus or frame.network_seat >= 0 else 0
	if (
		not enabled
		or not frame.live
		or (side >= 0 and frame.receiver != side)
		or (
			frame.assigned != frame.network_seat if frame.network_seat >= 0 else frame.assigned == 2
		)
	):
		reset()
		return
	var feet := frame.receiver_position()
	var age := frame.hitter_pose().stroke_age
	if _stroke != frame.strokes or _clipped != frame.clipped:
		_stroke = frame.strokes
		_clipped = frame.clipped
		_plan(frame.bird, frame.velocity, feet, age)
	if not visible:
		return
	var late := frame.drill >= 0 and frame.meter.x > frame.meter.z
	if late or (frame.velocity.y < 0 and frame.bird.y < _config.min_contact):
		visible = false
		return
	var in_place := feet.distance_to(position) <= scale.x
	var swing := frame.hint_side() == frame.receiver
	if frame.swing_pending:
		phase = Phase.ARMED
	elif swing:
		phase = Phase.SWING
	else:
		phase = Phase.SET if in_place else Phase.MOVE
	var wait := _opens - age - _input_delay - frame.hit_window
	progress = clampf(1.0 - wait / COUNTDOWN, 0.0, 1.0)
	if frame.drill >= 0:
		# Practice asks for a specific high contact. Follow its timing bar.
		progress = clampf(frame.meter.x / frame.meter.y, 0, 1) if frame.meter.y > 0 else 0.0
	_material.set_shader_parameter(&"cue", cue_color(frame, phase))
	_material.set_shader_parameter(&"progress", progress)
	_material.set_shader_parameter(&"swing", phase == Phase.SWING)


func _plan(bird: Vector3, velocity: Vector3, feet: Vector3, age: float) -> void:
	visible = false
	landing = Vector3.ZERO
	var side := signf(feet.z)
	var path := PackedVector3Array()
	var first := 0.0
	var best := INF
	var overhead := lerpf(_config.smash_height, _config.max_contact, 0.5)
	var high := false
	for index in ceili(Flight.MAX_SHOT_SECONDS / STEP):
		if not _contacts.forecast(bird, velocity, STEP):
			if _contacts.surface == Contacts.Surface.FLOOR:
				landing = _contacts.end.position
			break
		bird = _contacts.end.position
		velocity = _contacts.end.velocity
		if bird.z * side < Movement.NET_GAP or bird.y < _config.min_contact:
			continue
		if path.is_empty():
			first = age + (index + 1) * STEP
		path.append(bird)
		if bird.y >= _config.smash_height:
			high = true
		if velocity.y > 0.0 or bird.y > _config.max_contact:
			continue
		# Get under a high clear. For a fast, flat return favour a nearby
		# waist-high interception over a long run toward the baseline.
		var depth := absf(bird.z)
		var cost := absf(bird.y - overhead)
		if not high:
			var horizontal := bird.slide(Vector3.UP).distance_to(feet)
			cost = absf(bird.y - _config.hip_height) + 0.35 * horizontal
			# Leave room to meet a drive in front and still reach it as
			# it passes. Slow drops need much less room than flat drives.
			depth += minf(absf(velocity.z) * _config.swing_window * 0.5, _config.reach * 0.4)
		depth = clampf(depth, _config.net_standoff, _config.half_length + _config.back_runoff)
		var limit := _config.doubles_half_width + _config.side_runoff
		var spot := Vector3(clampf(bird.x, -limit, limit), 0, side * depth)
		if not Movement.reachable(spot, bird, _config):
			continue
		if cost < best:
			best = cost
			position = spot + Vector3.UP * 0.016
			visible = true
	if not visible:
		return
	_opens = INF
	for index in path.size():
		if Movement.reachable(position.slide(Vector3.UP), path[index], _config):
			_opens = first + index * STEP
			break
