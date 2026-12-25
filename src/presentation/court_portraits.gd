extends SubViewport

## Render four headshots together, only when the lineup changes. Leave a full
## tile between faces so neighboring shoulders and rackets stay out of frame.
const Athlete := preload("res://src/presentation/athlete.gd")
const Roster := preload("res://src/players/roster.gd")
const TILE := 160
const HEIGHT := 0.71

var actors: Array[Athlete] = []
var _ids := PackedInt32Array()
var _division := Roster.Pair.OPEN


func _init() -> void:
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_2X
	gui_disable_input = true
	size = Vector2i(TILE * 8, TILE)
	render_target_update_mode = SubViewport.UPDATE_DISABLED


func _ready() -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = HEIGHT
	camera.position = Vector3(0, 1.72, 3)
	add_child(camera)
	_light(Vector3(-30, 30, 0), Color("ffeddb"), 1.15)
	_light(Vector3(-15, -55, 0), Color("d1eaff"), 0.65)
	_light(Vector3(-30, -150, 0), Color("85dfff"), 1.6)


func _light(angles: Vector3, tint: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angles
	light.light_color = tint
	light.light_energy = energy
	add_child(light)


func configure(ids: PackedInt32Array, division: Roster.Pair) -> void:
	if _ids == ids and _division == division:
		return
	_ids = ids.duplicate()
	_division = division
	while actors.size() < ids.size():
		var actor := Athlete.new()
		actor.position.x = (actors.size() * 2 - 3) * HEIGHT
		actor.rotation.y = PI + 0.32
		add_child(actor)
		actors.append(actor)
	for i in actors.size():
		actors[i].visible = i < ids.size()
		if actors[i].visible:
			var uniform := i ^ 2 if division == Roster.Pair.MIXED_WOMAN and i % 2 == 0 else i
			actors[i].equip(ids[i], uniform, Roster.classic_model(division, i))
	render_target_update_mode = SubViewport.UPDATE_ONCE


func draw_card(ui: CanvasItem, i: int, center: Vector2) -> void:
	# Crop the sides to fit a 85 x 100 card without stretching the model.
	var source := Rect2((2 * i + 1) * TILE - 68, 0, 136, TILE)
	ui.draw_texture_rect_region(
		get_texture(), Rect2(center - Vector2(42.5, 50), Vector2(85, 100)), source
	)
