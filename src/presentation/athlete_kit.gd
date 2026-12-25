extends RefCounted
## The IK solver places the pivots in athlete space. Convert them to parent-relative
## poses on the shared Blender skeleton with no scene or animation authority.

const Roster := preload("res://src/players/roster.gd")
const Models := preload("res://src/presentation/models.gd")
const Pose := preload("res://src/presentation/player_pose.gd")
const Art := preload("res://src/presentation/primitives.gd")
const GAIT := preload("res://data/gait.tres")
const GRIP_TO_CENTRE := 0.515
const MINT_MODEL := "res://assets/models/athlete_mint.glb"
const GOLD_MODEL := "res://assets/models/athlete_gold.glb"
const AZURE_MODEL := "res://assets/models/athlete_azure.glb"
const CORAL_MODEL := "res://assets/models/athlete_coral.glb"

const PATHS := [MINT_MODEL, GOLD_MODEL, AZURE_MODEL, CORAL_MODEL]
const COLORS := [Color("77ffcb"), Color("ffbd60"), Color("37adff"), Color("ff614d")]
const SKIN := [Color("b96143"), Color("ea9761"), Color("ffb987"), Color("88432d")]
const HAIR := [Color("282036"), Color("282036"), Color("8d3924"), Color("241827")]

var profile_id := 0
var rig: Skeleton3D
var skin: MeshInstance3D
var torso := Node3D.new()
var head := Node3D.new()
var racket: Node3D
var arms: Array[Node3D] = [Node3D.new(), Node3D.new()]
var forearms: Array[Node3D] = [Node3D.new(), Node3D.new()]
var thighs: Array[Node3D] = [Node3D.new(), Node3D.new()]
var calves: Array[Node3D] = [Node3D.new(), Node3D.new()]
var shoes: Array[Node3D] = [Node3D.new(), Node3D.new()]

var hips := Node3D.new()
var palms: Array[Node3D] = [Node3D.new(), Node3D.new()]
var thumbs: Array[Node3D] = [Node3D.new(), Node3D.new()]

var _original := 0
var _choice := 0
var _bound_grip: Node3D
var _jersey := -1
var _classic_model := -1
var _meshes: Dictionary[int, Mesh] = {}
var _paint: ShaderMaterial
var _grips: Array[Node3D] = [Node3D.new(), Node3D.new()]
var _off_hand: int
var _joints: Array[Node3D] = []
var _correction: Array[Basis] = []
var _parent := PackedInt32Array()
var _targets: Array[Transform3D] = []


func _init(parent: Node3D, colour: Color, partner: bool = false) -> void:
	var gold := colour == Art.GOLD
	var path := GOLD_MODEL if gold else MINT_MODEL
	if partner:
		path = CORAL_MODEL if gold else AZURE_MODEL
	var model := Models.instantiate(path)
	_original = PATHS.find(path)
	parent.add_child(model)
	rig = model.find_children("*", "Skeleton3D", true, false)[0]
	skin = rig.find_children("*", "MeshInstance3D", true, false)[0]
	_meshes[_original] = skin.mesh
	for i in skin.mesh.get_surface_count():
		var paint := skin.mesh.surface_get_material(i) as StandardMaterial3D
		if paint and paint.resource_name == "Club colours" and paint.albedo_texture == null:
			var material := ShaderMaterial.new()
			_paint = material
			material.shader = preload("res://src/presentation/athlete.gdshader")
			skin.set_surface_override_material(i, material)
	_off_hand = 1 if gold else 0
	racket = _grips[1 - _off_hand]
	_bound_grip = racket
	var parts := {"Hips": hips, "Torso": torso, "Head": head}
	for i in 2:
		var suffix := ".L" if i == 0 else ".R"
		parts["UpperArm" + suffix] = arms[i]
		parts["Forearm" + suffix] = forearms[i]
		parts["Grip" + suffix] = _grips[i]
		parts["Palm" + suffix] = palms[i]
		parts["Thumb" + suffix] = thumbs[i]
		parts["Thigh" + suffix] = thighs[i]
		parts["Calf" + suffix] = calves[i]
		parts["Shoe" + suffix] = shoes[i]

	for i in rig.get_bone_count():
		var bone := rig.get_bone_name(i)
		var joint: Node3D = parts[bone]
		joint.name = bone
		parent.add_child(joint)
		_joints.append(joint)
		_parent.append(rig.get_bone_parent(i))
		_targets.append(Transform3D.IDENTITY)
		# The neutral A-pose spreads the arms. Preserve Blender's bone roll.
		var rest := rig.get_bone_global_rest(i).basis.orthonormalized()
		var neutral := Basis.IDENTITY
		if joint in arms or joint in forearms:
			neutral = Basis(Quaternion(Vector3.DOWN, rest.y))
		elif joint in _grips or joint in palms or joint in thumbs:
			neutral = Basis(Quaternion(Vector3.UP, rest.y))
		_correction.append(neutral.inverse() * rest)


## All four exports use the same bind pose. Swap only the painted mesh,
## keeping the live skeleton, IK targets and team colors.
func equip(choice: int, preview := -1, classic_model := -1) -> void:
	if choice == _choice and preview == _jersey and classic_model == _classic_model:
		return
	_jersey = preview
	_classic_model = classic_model
	var uniform := preview if preview >= 0 else _original
	_choice = choice
	var id := Roster.identity(choice)
	profile_id = id
	var profile := Roster.player(id)
	var source := uniform if classic_model < 0 else classic_model
	if id:
		source = (1 if profile.left else 2) if profile.woman else (3 if profile.left else 0)
	if not _meshes.has(source):
		var model := Models.instantiate(PATHS[source])
		var body := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		_meshes[source] = body.mesh
		model.free()
	skin.mesh = _meshes[source]
	_bound_grip = _grips[1 - source % 2]
	_off_hand = int(Roster.left(choice, uniform))
	racket = _grips[1 - _off_hand]
	if _paint:
		_paint.set_shader_parameter("custom_kit", id != 0 or source != uniform)
		_paint.set_shader_parameter("old_kit", COLORS[source].srgb_to_linear())
		_paint.set_shader_parameter("old_trim", COLORS[source % 2].srgb_to_linear())
		_paint.set_shader_parameter("old_skin", SKIN[source].srgb_to_linear())
		_paint.set_shader_parameter("old_hair", HAIR[source].srgb_to_linear())
		_paint.set_shader_parameter("jersey", COLORS[uniform].srgb_to_linear())
		_paint.set_shader_parameter("trim_color", COLORS[uniform % 2].srgb_to_linear())
		_paint.set_shader_parameter(
			"complexion", (profile.skin if id else SKIN[uniform]).srgb_to_linear()
		)
		_paint.set_shader_parameter("hair", (profile.hair if id else HAIR[source]).srgb_to_linear())


func uses_gold_mesh() -> bool:
	return skin.mesh == _meshes.get(PATHS.find(GOLD_MODEL))


# Turn the hand around the shaft without changing the racket face.
func wrap_handle(i: int, roll: float, extension: float, dt := 0.0) -> void:
	var side := -1.0 if i == 0 else 1.0
	var palm := _grips[i].transform
	palm.basis *= Basis(Vector3.UP, side * roll)
	if dt > 0.0:
		var old := palms[i].basis
		var rod := palm.basis.y
		var previous := Quaternion(old.y, rod) * old.x
		var angle := previous.signed_angle_to(palm.basis.x, rod)
		palm.basis = Basis(rod, clampf(angle, -22.0 * dt, 22.0 * dt) - angle) * palm.basis
	palms[i].transform = palm
	var base := palm * Vector3(-side * 0.044, 0.008, -0.029)
	var fold := lerpf(0.96, 0.06, extension)
	thumbs[i].transform = Transform3D(palm.basis * Basis(Vector3.FORWARD, side * fold), base)


# Keep the thumb and grip fixed to the hand while rolling about the wrist.
func turn_grip(i: int, turn: Basis) -> void:
	var wrist := racket.position
	racket.basis = turn * racket.basis
	palms[i].basis = turn * palms[i].basis
	thumbs[i].basis = turn * thumbs[i].basis
	thumbs[i].position = wrist + turn * (thumbs[i].position - wrist)


# Derive closure from the copied pose so seeking never advances a hand timer.
func squeeze(snapshot: Pose) -> void:
	if not uses_gold_mesh():
		return
	var pressure := 0.0
	if snapshot.grip_pressure >= 0.0:
		pressure = snapshot.grip_pressure
	elif snapshot.stroke_age < GAIT.grip_release_s and snapshot.stroke != &"":
		pressure = 1.0 - smoothstep(0.0, GAIT.grip_release_s, snapshot.stroke_age)
	elif snapshot.jump_progress > 0 and snapshot.jump_progress <= 0.5:
		pressure = smoothstep(GAIT.grip_window.x, GAIT.grip_window.y, snapshot.jump_progress)
	for i in 2:
		skin.set_blend_shape_value(i, pressure if i != _off_hand else 0.0)


func apply(forearm_length: float, capture: Pose = null) -> void:
	if capture and capture.bones.size() != _joints.size():
		capture.bones.resize(_joints.size())
	if capture:
		squeeze(capture)
	hips.position = torso.position
	var free := forearms[_off_hand].transform
	free.origin = free * (Vector3.DOWN * forearm_length)
	_grips[_off_hand].transform = free
	wrap_handle(_off_hand, 0, 0)
	# Godot numbers parents before children. Avoid forcing a skeleton update
	# after every joint by computing local transforms from the pose in hand.
	for i in _joints.size():
		# Only the racket geometry is weighted to Grip. Drive its original
		# bone with the chosen hand target, leaving both palms independent.
		var pose := racket.transform if _joints[i] == _bound_grip else _joints[i].transform
		pose.basis *= _correction[i]
		_targets[i] = pose
		if _parent[i] >= 0:
			pose = _targets[_parent[i]].inverse() * pose
		rig.set_bone_pose(i, pose)
		if capture:
			capture.bones[i] = pose


func display(snapshot: Pose) -> void:
	equip(snapshot.profile_id | snapshot.hand_flags, -1, snapshot.classic_model)
	squeeze(snapshot)
	# The live animation pivots stay where they were when playback started.
	for i in snapshot.bones.size():
		rig.set_bone_pose(i, snapshot.bones[i])
