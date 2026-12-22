extends RefCounted
## The IK solver places the pivots in athlete space. Convert them to parent-relative
## poses on the shared Blender skeleton with no scene or animation authority.

const Models := preload("res://src/presentation/models.gd")
const Pose := preload("res://src/presentation/player_pose.gd")
const Art := preload("res://src/presentation/primitives.gd")
const GRIP_TO_CENTRE := 0.515
const MINT_MODEL := "res://assets/models/athlete_mint.glb"
const GOLD_MODEL := "res://assets/models/athlete_gold.glb"
const AZURE_MODEL := "res://assets/models/athlete_azure.glb"
const CORAL_MODEL := "res://assets/models/athlete_coral.glb"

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

var _hips := Node3D.new()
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
	parent.add_child(model)
	rig = model.find_children("*", "Skeleton3D", true, false)[0]
	skin = rig.find_children("*", "MeshInstance3D", true, false)[0]
	for i in skin.mesh.get_surface_count():
		var paint := skin.mesh.surface_get_material(i) as StandardMaterial3D
		if paint and paint.resource_name == "Club colours" and paint.albedo_texture == null:
			var material := ShaderMaterial.new()
			material.shader = preload("res://src/presentation/athlete.gdshader")
			skin.set_surface_override_material(i, material)
	_off_hand = 1 if gold else 0
	racket = _grips[1 - _off_hand]
	var parts := {"Hips": _hips, "Torso": torso, "Head": head}
	for i in 2:
		var suffix := ".L" if i == 0 else ".R"
		parts["UpperArm" + suffix] = arms[i]
		parts["Forearm" + suffix] = forearms[i]
		parts["Grip" + suffix] = _grips[i]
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
		elif joint in _grips:
			neutral = Basis(Quaternion(Vector3.UP, rest.y))
		_correction.append(neutral.inverse() * rest)


func apply(forearm_length: float, capture: Pose = null) -> void:
	if capture and capture.bones.size() != _joints.size():
		capture.bones.resize(_joints.size())
	_hips.position = torso.position
	var free := forearms[_off_hand].transform
	free.origin = free * (Vector3.DOWN * forearm_length)
	_grips[_off_hand].transform = free
	# Godot numbers parents before children. Avoid forcing a skeleton update
	# after every joint by computing local transforms from the pose in hand.
	for i in _joints.size():
		var pose := _joints[i].transform
		pose.basis *= _correction[i]
		_targets[i] = pose
		if _parent[i] >= 0:
			pose = _targets[_parent[i]].inverse() * pose
		rig.set_bone_pose(i, pose)
		if capture:
			capture.bones[i] = pose


func display(snapshot: Pose) -> void:
	# The live animation pivots stay where they were when playback started.
	for i in snapshot.bones.size():
		rig.set_bone_pose(i, snapshot.bones[i])
