extends Node3D

enum Venue { COURT_01, HARBOR, SUMMIT, ACADEMY }
const Art := preload("res://src/presentation/primitives.gd")

const Models := preload("res://src/presentation/models.gd")
const DECK := ["142d4a", "25213f", "9d1434", "11795b"]
const MAT := ["107c74", "246e73", "107957", "13825b"]


func build(id: Venue, surface: Node3D) -> void:
	var gym := id == Venue.ACADEMY
	for end in [-1, 1]:
		var lamp := SpotLight3D.new()
		add_child(lamp)
		lamp.position = Vector3(0, 8, end * 3.9)
		lamp.rotation.x = -PI / 2
		lamp.spot_range = 14
		lamp.spot_angle = 43
		lamp.spot_angle_attenuation = 1.45
		lamp.spot_attenuation = 0.18
		lamp.light_energy = 1.42
		lamp.shadow_enabled = true
		lamp.shadow_blur = 2.0
		lamp.shadow_opacity = 0.8
		lamp.light_color = Color("e0faff")
	var accent := Color(["", "3097eb", "fa3047", "36ce9c"][id])
	if gym:
		_academy()
	else:
		_model("res://assets/models/courtside.glb")
		end_walls(id)
	for side in [-1, 1]:
		var lane := surface.duplicate() as Node3D
		add_child(lane)
		lane.position.x = side * (9.22 if gym else 11.9)
		_light_lines(lane)
		if gym:
			_rack(side * 4.2)
			continue
		for i in range(-3, 4):
			var z := i * 2.34
			_box(side * 6.05, 0.34, z, 0.22, 0.72, 2.3, accent if i % 2 else Art.INK)
			_sign("SMASH  /  HITS", Vector3(side * 5.92, 0.36, z), -side * PI / 2, 0.005)
	if not gym:
		for end in [-1, 1]:
			var mark := Label3D.new()
			mark.text = "H A R B O R" if id == Venue.HARBOR else "S U M M I T"
			mark.font_size = 96
			mark.pixel_size = 0.005
			mark.position = Vector3(0, 0.008, end * 7.34)
			mark.rotation = Vector3(-PI / 2, PI if end > 0 else 0.0, 0)
			mark.outline_size = 0
			add_child(mark)


func _light_lines(lane: Node3D) -> void:
	for mesh: MeshInstance3D in lane.get_children():
		var material := mesh.material_override as StandardMaterial3D
		if material and material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			var paint := material.duplicate() as StandardMaterial3D
			paint.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			mesh.material_override = paint


func _rack(x: float) -> void:
	for side in [-1, 1]:
		_box(x + side * 0.82, 0.78, -9, 0.08, 1.6, 0.45, Art.INK)
	for level in [0.38, 0.92]:
		_box(x, level, -9, 1.66, 0.08, 0.4, "718096")
		for i in 5:
			_box(x - 0.6 + i * 0.3, level + 0.18, -9, 0.23, 0.27, 0.3, Art.INK)
			_box(x - 0.6 + i * 0.3, level + 0.18, -8.84, 0.1, 0.1, 0.02, Art.GOLD)


func _box(x: float, y: float, z: float, w: float, h: float, d: float, color: Color) -> void:
	Art.shape(self, Vector3(x, y, z), Vector3(w, h, d), color)


func _sign(title: String, pos: Vector3, angle: float, size: float) -> void:
	var label := Label3D.new()
	label.text = title
	label.position = pos
	label.rotation.y = angle
	label.font_size = 48
	label.pixel_size = size
	label.outline_size = 0
	add_child(label)


func _model(path: String) -> void:
	var group := Models.instantiate(path)
	if group:
		add_child(group)
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		for piece: MeshInstance3D in group.find_children("*", "MeshInstance3D", true, false):
			piece.material_override = paint


func _academy() -> void:
	_box(0, 4, -11, 38, 8, 0.3, "121e30")
	_box(0, 3.5, -10.8, 38, 0.12, 0.1, Color("36ce9c"))
	_box(0, 2.75, -10.32, 8.5, 0.95, 0.16, Art.INK)
	_sign("S M A S H    /    A C A D E M Y", Vector3(0, 2.75, -10.21), 0, 0.012)
	for i in range(-4, 5):
		var x := i * 4.0
		_box(x, 3, -10.6, 0.22, 6, 0.36, "394961")
		_box(x + 2, 3.9, -10.65, 3.3, 0.045, 0.12, Color.WHITE)
		if i in [-2, 1]:
			_box(x + 2, 1.25, -10.72, 2.08, 2.5, 0.2, Art.INK)
			for side in [-1, 1]:
				var leaf: float = x + 2 + 0.5 * side
				_box(leaf, 1.21, -10.6, 0.97, 2.42, 0.1, "365164")
				_box(leaf, 1.73, -10.53, 0.38, 0.73, 0.06, Art.INK)
				_box(leaf, 1.0, -10.5, 0.8, 0.045, 0.08, "c7d9df")
			_sign("EXIT", Vector3(x + 2, 2.72, -10.5), 0, 0.005)
			continue
		_box(x + 2, 1.65, -10.79, 3.35, 1.25, 0.12, "426073")
		_box(x + 2, 1.65, -10.7, 0.05, 1.25, 0.1, Art.INK)
		_box(x + 2, 0.46, -9.8, 2.7, 0.1, 0.44, "c98a53")
		for leg in [-1, 1]:
			_box(x + 2 + leg, 0.21, -9.8, 0.09, 0.46, 0.37, Art.INK)


func end_walls(id: Venue) -> void:
	var path: String = ["club", "harbor", "summit"][id]
	var title: String = ["COURT 01", "HARBOR OPEN", "SUMMIT MASTERS"][id]
	var depth := 10.28 if id == Venue.COURT_01 else 11.3
	_model("res://assets/models/%s.glb" % path)
	for end in [-1, 1]:
		var z: float = end * (depth - 0.41)
		var angle := PI if end > 0 else 0.0
		_sign(title, Vector3(0, 2.06, z), angle, 0.0094)
		_sign("S M A S H    /    H I T S", Vector3(0, 1.49, z), angle, 0.005)
		for x in [-12, -4, 4, 12]:
			_sign("EXIT", Vector3(x, 2.65, z), angle, 0.0042)
