extends Node3D

const Art := preload("res://src/presentation/primitives.gd")
const Athlete := preload("res://src/presentation/athlete.gd")
const Pose := preload("res://src/presentation/player_pose.gd")
const Frame := preload("res://src/presentation/match_frame.gd")
const Shuttle := preload("res://src/presentation/shuttle.gd")

var _human_blue := false
var _human := Athlete.new(Art.MINT)
var _cpu := Athlete.new(Art.GOLD, true)
var _ally: Athlete
var _rival: Athlete
var _shuttle := Shuttle.new()
var _marker: MeshInstance3D


func _ready() -> void:
	add_child(_human)
	add_child(_cpu)
	add_child(_shuttle)
	_marker = Art.shape(self, Vector3.ZERO, Vector3(0.22, 0.01, 0.22), Art.INK, true)


func sync(
	human: Vector3,
	cpu: Vector3,
	bird: Vector3,
	velocity: Vector3,
	delta: float,
	human_pose: Pose = null,
	cpu_pose: Pose = null,
	skirt := Vector3.ZERO
) -> void:
	_human.sync(human, bird, velocity, delta, human_pose)
	_cpu.sync(cpu, bird, velocity, delta, cpu_pose)
	_shuttle.sync(bird, velocity, delta, skirt)
	_shadow(bird, skirt)


func display(frame: Frame) -> void:
	_human.position = frame.human
	_human.kit.display(frame.near_pose)
	_cpu.position = frame.cpu
	_cpu.kit.display(frame.far_pose)
	if frame.doubles:
		_ally.position = frame.ally
		_ally.kit.display(frame.ally_pose)
		_rival.position = frame.rival
		_rival.kit.display(frame.rival_pose)
	var bird := frame.display_bird()
	_shuttle.place(bird)
	_shuttle.quaternion = frame.attitude
	_shadow(bird, frame.skirt)


func _shadow(bird: Vector3, skirt: Vector3) -> void:
	_marker.visible = skirt == Vector3.ZERO
	_marker.position = Vector3(bird.x, 0.04, bird.z)
	(_shuttle.material_override as StandardMaterial3D).no_depth_test = _marker.visible
	_shuttle.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _marker.visible
		else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	)


func partners(enable: bool, human_blue := false) -> void:
	if (enable or human_blue) and not _ally:
		_ally = Athlete.new(Art.MINT, false, true)
		_rival = Athlete.new(Art.GOLD, true, true)
		add_child(_ally)
		add_child(_rival)
	if _ally:
		if _human_blue != human_blue:
			var previous := _human
			_human = _ally
			_ally = previous
			_human_blue = human_blue
			_human.show()
		_ally.visible = enable
		_rival.visible = enable
