extends MeshInstance3D

## Optional depth cue. It forecasts from the displayed flight, once per shot,
## without accessing a controller's intended destination or moving the shuttle.
const Flight := preload("res://src/simulation/flight.gd")
const Contacts := preload("res://src/simulation/contacts.gd")
const Frame := preload("res://src/presentation/match_frame.gd")
const Config := preload("res://src/simulation/config.gd")

var enabled := true
var _contacts: Contacts
var _config: Config
var _stroke := -1
var _clipped := false


func setup(config: Config) -> void:
	_config = config
	_contacts = Contacts.new(Flight.new(config))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 64:
		if (i % 16) >= 13:
			continue
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 64.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 64.0)
		for vertex in [a * 0.22, a * 0.26, b * 0.26, b * 0.26, b * 0.22, a * 0.22]:
			surface.add_vertex(vertex)
	mesh = surface.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 1.0, 0.77, 0.82)
	material_override = mat


func reset() -> void:
	_stroke = -1
	visible = false


func sync(frame: Frame) -> void:
	var side := frame.network_side if frame.versus else 0
	if not enabled or not frame.live or (side >= 0 and frame.receiver != side):
		reset()
		return
	if _stroke == frame.strokes and _clipped == frame.clipped:
		return
	_stroke = frame.strokes
	_clipped = frame.clipped
	var predicted := predict(frame.bird, frame.velocity)
	visible = predicted.z > 0.0 if frame.receiver == 0 else predicted.z < 0.0
	position = predicted + Vector3.UP * 0.016


func predict(origin: Vector3, velocity: Vector3) -> Vector3:
	for interval in 150:
		_contacts.trace(origin, velocity, 1.0 / 30.0)
		origin = _contacts.end.position
		velocity = _contacts.end.velocity
		if _contacts.surface == Contacts.Surface.FLOOR:
			return origin
		if _contacts.surface == Contacts.Surface.NET_PLANE:
			if absf(origin.x) > _config.doubles_half_width + _config.cork_radius:
				continue
			if _contacts.clearance() < 0.0:
				return Vector3.ZERO
			if _contacts.clearance() < _config.cork_radius:
				velocity = _contacts.deflect()
	return Vector3.ZERO
