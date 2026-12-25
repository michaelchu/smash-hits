extends Node3D

signal fill_changed(energy: float)

const Config := preload("res://src/simulation/config.gd")
const Board := preload("res://src/simulation/scoreboard.gd")
const Models := preload("res://src/presentation/models.gd")
const Art := preload("res://src/presentation/primitives.gd")

const Hall := preload("res://src/presentation/hall.gd")
const MAT_SIZE := Vector2(9.2, 16.4)
const ARENA := "res://assets/models/arena.glb"
var venue_name: String:
	get:
		return ["COURT 01", "HARBOR", "SUMMIT", "ACADEMY"][_venue]

var _surface := Node3D.new()
var _deck: MeshInstance3D
var _arena: Node3D
var _hall: Hall
var _floor_material := ShaderMaterial.new()
var _rubber := ShaderMaterial.new()
var _venue := Hall.Venue.COURT_01
var _match_venue := Hall.Venue.COURT_01

var _service_box: MeshInstance3D
var _target: Vector2
var _pair_target: Vector2
var _short_line: float


func practice_mode(active: bool) -> void:
	_show(Hall.Venue.ACADEMY if active else _match_venue)


func cycle() -> void:
	if _venue != Hall.Venue.ACADEMY:
		_match_venue = ((_match_venue + 1) % Hall.Venue.ACADEMY) as Hall.Venue
		_show(_match_venue)


func _show(id: Hall.Venue) -> void:
	if id == _venue:
		return
	_venue = id
	fill_changed.emit([1.35, 0.18, 0.13, 0.33][id])
	if _hall:
		_hall.free()
	if _arena:
		_arena.visible = id == Hall.Venue.COURT_01
	_floor_material.set_shader_parameter("tint", Color(Hall.DECK[id]))
	var direction := Vector3.ZERO
	_rubber.set_shader_parameter("tint", Color(Hall.MAT[id]) if id else null)
	if id:
		_hall = Hall.new()
		add_child(_hall)
		direction = _hall.build(id, _surface)
	for material in [_rubber, _floor_material]:
		material.set_shader_parameter("overhead_direction", direction)


func setup(config: Config) -> void:
	add_child(_surface)
	_arena = Models.instantiate(ARENA)
	if _arena:
		_arena.name = "Court01"
		add_child(_arena)
		# Some importers skip the vertex colours on the lit fittings.
		for piece: MeshInstance3D in _arena.find_children("*", "MeshInstance3D", true, false):
			for slot in piece.mesh.get_surface_count():
				var original := piece.get_active_material(slot) as StandardMaterial3D
				if original and not original.vertex_color_use_as_albedo:
					var paint := original.duplicate() as StandardMaterial3D
					paint.vertex_color_use_as_albedo = true
					piece.set_surface_override_material(slot, paint)
	var width: float = config.doubles_half_width * 2.0
	var length: float = config.half_length * 2.0
	var center_length: float = config.half_length - config.short_service
	var center_z: float = config.short_service + center_length / 2.0
	_deck = Art.shape(self, Vector3.DOWN * 0.11, Vector3(38, 0.18, 34), Color("142d4a"))
	var mat := Art.shape(
		_surface, Vector3.DOWN * 0.01, Vector3(MAT_SIZE.x, 0.02, MAT_SIZE.y), Color("107c74")
	)
	mat.name = "PlayingMat"
	_rubber.shader = preload("res://src/presentation/rubber.gdshader")
	mat.material_override = _rubber
	_floor_material.shader = _rubber.shader
	_floor_material.set_shader_parameter("deck", true)
	_floor_material.set_shader_parameter("tint", Color(Hall.DECK[0]))
	_deck.material_override = _floor_material
	_service_box = Art.shape(
		self, Vector3.ZERO, Vector3(config.half_width, 0.001, center_length), Art.MINT
	)
	_target = Vector2(config.half_width * 0.5, center_z)
	_pair_target = Vector2(
		config.doubles_half_width * 0.5, (config.short_service + config.long_service) / 2.0
	)
	_short_line = config.short_service
	var tint := StandardMaterial3D.new()
	tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.albedo_color = Color(Art.MINT, 0.16)
	_service_box.material_override = tint
	_service_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_service_box.visible = false
	var stripe := Board.LINE_WIDTH
	var half := stripe / 2.0
	for side: int in [-1, 1]:
		for x: float in [config.half_width, config.doubles_half_width]:
			Art.shape(
				_surface,
				Vector3((x - half) * side, 0.002, 0),
				Vector3(stripe, 0.002, length),
				Color.WHITE
			)
		for z: float in [
			config.short_service + half, config.long_service - half, config.half_length - half
		]:
			Art.shape(
				_surface, Vector3(0, 0.002, z * side), Vector3(width, 0.002, stripe), Color.WHITE
			)
		var midline := Vector3(0, 0.002, center_z * side)
		Art.shape(_surface, midline, Vector3(stripe, 0.002, center_length), Color.WHITE)
	_net(config)


func service_guide(visible_box: bool, receiver: Vector3, doubles := false) -> void:
	_service_box.visible = visible_box
	if visible_box:
		var extent := _pair_target if doubles else _target
		_service_box.scale = Vector3(extent.x * 2, 0.001, (extent.y - _short_line) * 2)
		_service_box.position = Vector3(
			signf(receiver.x) * extent.x, 0.001, signf(receiver.z) * extent.y
		)


func _net(config: Config) -> void:
	var width := config.doubles_half_width
	var height := config.tape_height(width)
	for side: int in [-1, 1]:
		var post := Vector3(side * width, height / 2.0, 0)
		Art.shape(_surface, post, Vector3(0.065, height, 0.065), Art.GOLD)
		var base := Vector3(side * (width + 0.14), 0.04, 0)
		Art.shape(_surface, base, Vector3(0.38, 0.08, 0.26), Art.INK)
		Art.shape(_surface, base + Vector3.UP * 0.045, Vector3(0.28, 0.025, 0.19), Art.GOLD)
		Art.shape(_surface, post + Vector3.UP * (height * 0.5), Vector3(0.09, 0.055, 0.09), Art.INK)

	var mesh := ImmediateMesh.new()
	var net := MeshInstance3D.new()
	net.mesh = mesh
	_surface.add_child(net)
	# Both the top binding and the mesh follow the collision height.
	var columns := maxi(1, roundi(width * 2.0 / 0.1))
	var wire := StandardMaterial3D.new()
	wire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wire.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wire.albedo_color = Color(Art.INK, 0.55)
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, wire)
	var previous := Vector3.ZERO
	for i in columns + 1:
		var x := lerpf(-width, width, float(i) / columns)
		var top := Vector3(x, config.tape_height(x), 0)
		mesh.surface_add_vertex(top)
		mesh.surface_add_vertex(top + Vector3.DOWN * 0.76)
		if i > 0:
			for row in range(1, 9):
				var offset := Vector3.DOWN * (0.76 * row / 8.0)
				mesh.surface_add_vertex(previous + offset)
				mesh.surface_add_vertex(top + offset)
		previous = top
	mesh.surface_end()

	var binding := StandardMaterial3D.new()
	binding.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	binding.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, binding)
	for i in columns + 1:
		var x := lerpf(-width, width, float(i) / columns)
		var top := Vector3(x, config.tape_height(x), 0)
		mesh.surface_add_vertex(top)
		mesh.surface_add_vertex(top + Vector3.DOWN * 0.04)
	mesh.surface_end()
