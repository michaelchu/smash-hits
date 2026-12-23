extends MeshInstance3D

const Art := preload("res://src/presentation/primitives.gd")
const FEATHERS := 16
# The nose crosses 90° after 17 ms of a full reversal and settles within ~100 ms.
const TURN_RATE := 40.0


func _ready() -> void:
	# Oversized for the end-court camera. Only the cork centre tracks the simulation.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in FEATHERS:
		_sector(surface, i)
	mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Keep the incoming shuttle visible through the near player's silhouette.
	material.no_depth_test = true
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func visible_cork(cork: Vector3) -> Vector3:
	# The simulation tracks a point. Keep the enlarged cork above the mat.
	# Fade the visual offset out above the bounce, preserving small hops.
	return cork + Vector3.UP * 0.051 * (1.0 - smoothstep(0.12, 0.5, cork.y))


func place(cork: Vector3) -> void:
	position = visible_cork(cork)


func sync(cork: Vector3, velocity: Vector3, delta: float, skirt := Vector3.ZERO) -> void:
	place(cork)
	if skirt != Vector3.ZERO:
		quaternion = Quaternion(Vector3.UP, skirt.normalized())
		return
	if velocity.is_zero_approx():
		quaternion = Quaternion.IDENTITY
		return
	# Rotate from the current nose, preserving roll through a reversal or vertical shot.
	var turn := Quaternion(-basis.y, velocity.normalized())
	var weight := 1.0 - exp(-TURN_RATE * delta)
	quaternion = (Quaternion.IDENTITY.slerp(turn, weight) * quaternion).normalized()


static func _sector(surface: SurfaceTool, index: int) -> void:
	var spacing := TAU / FEATHERS
	var left := Vector3.RIGHT.rotated(Vector3.UP, spacing * index)
	var right := Vector3.RIGHT.rotated(Vector3.UP, spacing * (index + 1))
	var mid := (left + right).normalized()

	# Rounded cork, dark collar and mint binding. Each ring is (radius, height).
	var a := left * 0.032 + Vector3.DOWN * 0.034
	var b := right * 0.032 + Vector3.DOWN * 0.034
	surface.set_color(Color("fff2c9"))
	surface.add_vertex(Vector3.DOWN * 0.047)
	surface.add_vertex(a)
	surface.add_vertex(b)
	var rings := [
		Vector2(0.046, -0.014), Vector2(0.046, 0.019), Vector2(0.047, 0.037), Vector2(0.047, 0.048)
	]
	var colors := [Color("fffcdf"), Color.WHITE, Art.INK, Art.MINT]
	for i in rings.size():
		var section: Vector2 = rings[i]
		var c := left * section.x + Vector3.UP * section.y
		var d := right * section.x + Vector3.UP * section.y
		_panel(surface, a, b, c, d, colors[i])
		a = c
		b = d
	surface.set_color(Color.WHITE)
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(Vector3.UP * a.y)

	# Each shaft opens into a broad vane ending in a scalloped rim.
	var u := left * 0.068 + Vector3.UP * 0.113
	var v := right * 0.068 + Vector3.UP * 0.113
	_panel(
		surface, a.lerp(b, 0.28), b.lerp(a, 0.28), u.lerp(v, 0.28), v.lerp(u, 0.28), Color("c6f3ed")
	)
	_panel(
		surface,
		left * 0.064 + Vector3.UP * 0.094,
		right * 0.064 + Vector3.UP * 0.094,
		left * 0.066 + Vector3.UP * 0.10,
		right * 0.066 + Vector3.UP * 0.10,
		Color.WHITE
	)
	var p := left * 0.107 + Vector3.UP * 0.217
	var q := right * 0.107 + Vector3.UP * 0.217
	var tip := mid * 0.111 + Vector3.UP * 0.233
	var vane := Color.WHITE if index % 2 == 0 else Color("defffa")
	_panel(surface, u, v, p, q, vane)
	surface.add_vertex(p)
	surface.add_vertex(q)
	surface.add_vertex(tip)


static func _panel(
	surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color
) -> void:
	surface.set_color(color)
	for vertex: Vector3 in [a, b, c, b, d, c]:
		surface.add_vertex(vertex)
