extends RefCounted
## A temporary portrait on the live court. Call view.sync(frame, 0.0) after leave()
## to put the game pose back on the same skeleton.

const MatchView := preload("res://src/presentation/match_view.gd")
const Athlete := preload("res://src/presentation/athlete.gd")
const Kit := preload("res://src/presentation/athlete_kit.gd")
const ORIGIN := Vector3(-0.7, 0.0, 2.4)
const YAW := -0.395
const TWIST := 0.23
const HERO_LAYER := 1 << 7

var _view: MatchView
var _camera: Camera3D
var _previous: Camera3D
var _hidden: Array[Node3D] = []
var _hud_visible: bool
var _hero: Athlete
var _transform: Transform3D
var _layer: int
var _energy: float
var _mask: int
var _time := 0.0
var _backdrop: MeshInstance3D


func enter(view: MatchView) -> void:
	leave()
	_view = view
	_energy = view.light.light_energy
	view.light.light_energy = 0.74
	_mask = view.light.light_cull_mask
	view.light.light_cull_mask &= ~HERO_LAYER
	_previous = view.get_viewport().get_camera_3d()
	_camera = Camera3D.new()
	_view.add_child(_camera)
	_camera.fov = 33.0
	_camera.make_current()
	_set_hero(view._actors._human)
	_hero.equip(0)
	_hud_visible = view._hud.visible
	view._hud.hide()
	for node: Node3D in [
		view._actors._cpu,
		view._actors._marker,
		view._actors._shuttle,
		view.guide,
		view._court._service_box
	]:
		if node.visible:
			_hidden.append(node)
			node.hide()
	_studio()
	_time = 0.0
	animate(0.0)


func select_player(blue: bool, id := 0, preview := -1, classic_model := -1) -> void:
	if _view._actors._human_blue == blue:
		_hero.equip(id, preview, classic_model)
		animate(0.0)
		return
	_hero.show()
	_hero.transform = _transform
	_hero.kit.skin.layers = _layer
	_view._actors.partners(false, blue)
	_set_hero(_view._actors._human)
	_hero.equip(id, preview, classic_model)
	animate(0.0)


func _set_hero(athlete: Athlete) -> void:
	_hero = athlete
	_transform = _hero.transform
	_hero.transform = Transform3D(Basis(Vector3.UP, YAW + PI + TWIST), ORIGIN)
	_layer = _hero.kit.skin.layers
	_hero.kit.skin.layers = HERO_LAYER


func _studio() -> void:
	# The focus plane follows the camera and sits between the player and the net.
	# Its depth test lets the foreground silhouette and racket strings stay sharp.
	_backdrop = MeshInstance3D.new()
	var material := ShaderMaterial.new()
	material.shader = preload("res://src/presentation/title_focus.gdshader")
	material.render_priority = 1
	var mesh := QuadMesh.new()
	mesh.size = Vector2(45, 30)
	_backdrop.mesh = mesh
	_backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_backdrop.material_override = material
	_camera.add_child(_backdrop)
	_light(Vector3(-26, 28, 0), Color("ffdfba"), 1.38)
	_light(Vector3(-22, -130, 0), Color("52daff"), 2.4)
	_light(Vector3(20, -48, 0), Color("aec6fe"), 0.26)


func _light(angles: Vector3, tint: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	_camera.add_child(light)
	light.rotation_degrees = angles
	light.light_color = tint
	light.light_energy = energy
	light.light_cull_mask = HERO_LAYER


func animate(dt: float, show_hero := true) -> void:
	if not is_instance_valid(_camera):
		return
	_hero.visible = show_hero
	if not show_hero:
		return
	_time += dt
	var frame := Basis(Vector3.UP, YAW + 0.012 * sin(_time * 0.33))
	var aspect := _camera.get_viewport().get_visible_rect().size.aspect()
	# Preserve room for the left menu if the viewport narrows.
	var left := _hero.kit._off_hand == 1
	var depth := (2.62 if left else 2.4) * maxf(1.0, 1.58 / maxf(aspect, 0.3))
	var width := 2.0 * depth * aspect * tan(deg_to_rad(_camera.fov) * 0.5)
	_backdrop.position.z = -depth - 0.8
	_camera.position = ORIGIN + frame * Vector3((-0.16 if left else -0.239) * width, 1.25, depth)
	_camera.basis = frame * Basis(Vector3.RIGHT, 0.091)
	_pose(_hero.kit)


func _pose(kit: Kit) -> void:
	var hand := -1.0 if kit._off_hand == 1 else 1.0
	_hero.rotation.y = YAW + PI + TWIST * hand
	var breath := sin(_time * 1.89)
	var weight := sin(_time * 0.94)
	var pelvis := Vector3(0.018 * weight, 0.945 + 0.004 * breath, 0.0)
	var body := Basis(Vector3.UP, 0.06 + 0.02 * weight) * Basis(Vector3.FORWARD, -0.05)
	body *= Basis(Vector3.RIGHT, 0.04 + 0.016 * breath)
	kit.torso.transform = Transform3D(body, pelvis)
	var focus := Basis(Vector3.UP, -0.51 - TWIST * hand + 0.023 * weight)
	focus *= Basis(Vector3.RIGHT, 0.02 - 0.012 * breath)
	kit.head.transform = Transform3D(focus, kit.torso.transform * Vector3(0, 0.615, -0.007))
	for i in 2:
		var sign_x := -1.0 if i == 0 else 1.0
		var hip := pelvis + Vector3(0.109 * sign_x, 0, 0)
		var foot := Vector3(0.267 * sign_x, Athlete.ANKLE, -0.118 * sign_x)
		var knee := Athlete._joint(
			hip, foot, Vector3(sign_x * 0.33, 0, -1), Athlete.LEG, Athlete.LEG
		)
		Athlete._limb(kit.thighs[i], hip, knee)
		Athlete._limb(kit.calves[i], knee, foot)
		kit.shoes[i].transform = Transform3D(Basis(Vector3.UP, -0.23 * sign_x), foot)
		var shoulder := kit.torso.transform * Vector3(0.226 * sign_x, 0.474, 0)
		var wrist := shoulder + Vector3(0.057 * hand, 0.11, -0.34)
		if i != kit._off_hand:
			wrist = shoulder + Vector3(sign_x * 0.148, -0.153 + 0.009 * breath, -0.331)
			var shaft := Basis(Vector3.FORWARD, sign_x * 0.317 + 0.018 * breath)
			shaft *= Basis(Vector3.UP, -0.45 + 0.04 * weight)
			kit.racket.transform = Transform3D(shaft, wrist)
			kit.wrap_handle(i, 0.0, 0.0)
		var elbow := Athlete._joint(
			shoulder, wrist, Vector3(sign_x * 0.46, -1, 0.25), Athlete.ARM, Athlete.FOREARM
		)
		Athlete._limb(kit.arms[i], shoulder, elbow)
		Athlete._limb(kit.forearms[i], elbow, wrist)
	kit.forearms[kit._off_hand].basis *= Basis(Vector3.UP, -2.10)
	kit.apply(Athlete.FOREARM)


func leave() -> void:
	if not is_instance_valid(_camera):
		return
	_hero.show()
	_hero.transform = _transform
	_hero.kit.skin.layers = _layer
	_view.light.light_energy = _energy
	_view.light.light_cull_mask = _mask
	_view._hud.visible = _hud_visible
	for node in _hidden:
		node.show()
	_hidden.clear()
	if is_instance_valid(_previous):
		_previous.make_current()
	_camera.free()
	_view = null
	_camera = null
