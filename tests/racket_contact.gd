extends RefCounted

const Shuttle := preload("res://src/presentation/shuttle.gd")
const Athlete := preload("res://src/presentation/athlete.gd")
const Pose := preload("res://src/presentation/player_pose.gd")
const DT := 1.0 / 120.0

# In player space, mirror each approach for the racket hand. Include the
# outer reaches of the contact volume and the bottom of a forward pickup.
const CONTACTS := {
	&"clear": Vector3(0.12, 2.65, -0.18),
	&"attack_clear": Vector3(-0.68, 2.48, 0.33),
	&"lift": Vector3(-0.65, 0.10, -1.17),
	&"drop": Vector3(-0.84, 2.31, -0.56),
	&"fast_drop": Vector3(0.74, 2.44, -0.38),
	&"net": Vector3(0.71, 0.58, -1.14),
	&"slice": Vector3(-0.46, 2.52, 0.42),
	&"drive": Vector3(-1.29, 1.35, -0.37),
	&"block": Vector3(-1.12, 0.56, -0.73),
	&"kill": Vector3(0.40, 1.98, -1.23),
	&"half_smash": Vector3(0.73, 2.33, -0.65),
	&"smash": Vector3(0.33, 2.55, -0.50),
	&"jump_smash": Vector3(-0.36, 2.59, -0.36),
}


func run(check: Callable, root: Window) -> bool:
	for far: bool in [false, true]:
		var player := Athlete.new(Athlete.Art.GOLD if far else Athlete.Art.MINT, far)
		root.add_child(player)
		for profile: int in [1, 3]:
			for shot: StringName in CONTACTS:
				_swing(check, player, profile, shot, false)
				_swing(check, player, profile, shot, true)
		player.free()
	return true


func _swing(
	check: Callable, player: Athlete, profile: int, shot: StringName, reverse: bool
) -> void:
	var pose := Pose.new()
	pose.profile_id = profile
	var local: Vector3 = CONTACTS[shot]
	var left := Athlete.Kit.Roster.player(profile).left
	if left != reverse:
		local.x = -local.x
	if shot == &"jump_smash":
		pose.jump_height = 0.42
		pose.jump_progress = 0.48
		local.y += pose.jump_height
	var court := player.basis
	var anchor := court * Vector3(0, 0, 3)
	var point := anchor + court * local
	var incoming := court * Vector3(0, -5, 5)
	for tick in range(-24, 0):
		player.sync(
			anchor, point + incoming * DT * tick, incoming, 0.0 if tick == -24 else DT, pose
		)
	var kit := player.kit
	var previous := kit.racket.global_transform * (Vector3.UP * Athlete.Kit.GRIP_TO_CENTRE)
	pose.contact = point
	pose.stroke = shot
	pose.stroke_age = DT * 0.85
	if local.y < 0.9:
		pose.lunge = court * local.slide(Vector3.UP).normalized()
	var outgoing := court * Vector3(2, 1, -36)
	player.sync(anchor, point + outgoing * pose.stroke_age, outgoing, DT, pose)
	var rig := kit.rig
	var grip := (
		rig.global_transform
		* rig.get_bone_global_pose(rig.find_bone("Grip.L" if left else "Grip.R"))
	)
	var centre := grip * (Vector3.UP * Athlete.Kit.GRIP_TO_CENTRE)
	var label := "%s profile %d at %s" % [shot, profile, point]
	check.call(
		centre.distance_to(Shuttle.visible_cork(point)) < 0.015,
		"Strings meet visible cork " + label
	)
	check.call(previous.distance_to(centre) < 0.12, "Smooth final approach " + label)
	var wrist := kit.forearms[0 if left else 1].global_transform * (Vector3.DOWN * Athlete.FOREARM)
	check.call(
		(
			wrist.distance_to(grip.origin) < 0.001
			and player.position == anchor
			and pose.contact == point
		),
		"Fixed arm and court position " + label
	)
	for tick in 18:
		pose.stroke_age += DT
		player.sync(anchor, point + outgoing * pose.stroke_age, outgoing, DT, pose)
	var finish := kit.racket.global_transform * (Vector3.UP * Athlete.Kit.GRIP_TO_CENTRE)
	check.call(finish.distance_to(centre) > 0.07, "Release into follow-through " + label)
