extends RefCounted

const Roster := preload("res://src/players/roster.gd")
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
		for profile: int in [1, 3, 1 | Roster.LEFT, 3 | Roster.RIGHT]:
			_spin(check, player, profile, false)
			_spin(check, player, profile, true)
			for shot: StringName in CONTACTS:
				_swing(check, player, profile, shot, false)
				_swing(check, player, profile, shot, true)
		_service_turns(check, player)
		player.free()
	return true


func _swing(
	check: Callable, player: Athlete, profile: int, shot: StringName, reverse: bool
) -> void:
	var pose := Pose.new()
	pose.profile_id = Roster.identity(profile)
	pose.hand_flags = profile ^ pose.profile_id
	var local: Vector3 = CONTACTS[shot]
	var left := Roster.left(profile)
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
	var clear_arm := true
	for tick in range(-24, 0):
		player.sync(
			anchor, point + incoming * DT * tick, incoming, 0.0 if tick == -24 else DT, pose
		)
		clear_arm = clear_arm and _arm_clear(player, left)
	var kit := player.kit
	var previous := kit.racket.global_transform * (Vector3.UP * Athlete.Kit.GRIP_TO_CENTRE)
	pose.contact = point
	pose.stroke = shot
	pose.stroke_age = DT * 0.85
	if local.y < 0.9:
		pose.lunge = court * local.slide(Vector3.UP).normalized()
	var outgoing := court * Vector3(2, 1, -36)
	player.sync(anchor, point + outgoing * pose.stroke_age, outgoing, DT, pose)
	clear_arm = clear_arm and _arm_clear(player, left)
	var rig := kit.rig
	var grip := (
		rig.global_transform
		* rig.get_bone_global_pose(
			rig.find_bone("Grip.L" if Roster.player(profile).left else "Grip.R")
		)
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
	var index := 0 if left else 1
	var initial_turn := player._stroke.twist
	var roll := 0.0
	var hand := -1.0 if left else 1.0
	var backhand := local.x * hand < -0.25
	for tick in 18:
		var palm := kit.palms[index].basis
		pose.stroke_age += DT
		player.sync(anchor, point + outgoing * pose.stroke_age, outgoing, DT, pose)
		clear_arm = clear_arm and _arm_clear(player, left)
		if tick < 12:
			var change := (kit.palms[index].basis * palm.inverse()).get_rotation_quaternion()
			if change.w < 0:
				change = -change
			var axis := -kit.forearms[index].basis.y
			var axial := Vector3(change.x, change.y, change.z).dot(axis)
			roll += hand * 2.0 * atan2(axial, change.w)
		if tick == 11 and kit.uses_gold_mesh():
			var expected := hand * (player._stroke.twist - initial_turn)
			check.call(
				absf(roll - expected) < 0.01, "Gold carries the palm with the forearm " + label
			)
			check.call(roll > 0.0 if backhand else roll < 0.0, "Gold turns through " + label)
	if shot in [&"block", &"net", &"lift", &"jump_smash"]:
		check.call(roll > 0.2 if backhand else roll < -0.2, "Palm rolls through " + label)
	var finish := kit.racket.global_transform * (Vector3.UP * Athlete.Kit.GRIP_TO_CENTRE)
	check.call(finish.distance_to(centre) > 0.07, "Release into follow-through " + label)
	if backhand and shot == &"jump_smash":
		check.call(centre.y - finish.y > 0.75, "Backhand jump smash drives down " + label)
	if backhand and shot != &"jump_smash":
		_backhand_finish(check, player, pose, anchor, outgoing, label)
	else:
		while pose.stroke_age < 0.65:
			_recover(player, pose, anchor, outgoing)
			clear_arm = clear_arm and _arm_clear(player, left)
	check.call(clear_arm, "Free elbow and wrist stay outside the ribs " + label)


func _arm_clear(player: Athlete, left: bool) -> bool:
	var kit := player.kit
	var arm := kit.torso.transform.inverse() * kit.forearms[1 if left else 0].transform
	var wrist := arm * (Vector3.DOWN * Athlete.FOREARM)
	var side := 1.0 if left else -1.0
	return side * arm.origin.x > 0.22 and side * wrist.x > 0.25


func _backhand_finish(
	check: Callable, player: Athlete, pose: Pose, anchor: Vector3, outgoing: Vector3, label: String
) -> void:
	var hand := -1.0 if Roster.left(pose.profile_id | pose.hand_flags) else 1.0
	var kit := player.kit
	var rear := player._stroke.grip == Athlete.StrokeMotion.Grip.BEVEL
	var held := true
	var smooth := true
	var previous := PI
	while pose.stroke_age < 0.65:
		if pose.stroke_age <= 0.175:
			held = held and -kit.torso.basis.x.z * hand > 0.25 and -kit.hips.basis.x.z * hand > 0.25
			if rear:
				held = held and kit.torso.basis.z.z < -0.5 and kit.hips.basis.z.z < -0.3
		elif pose.stroke_age > 0.22:
			var yaw := atan2(kit.torso.basis.z.x * hand, kit.torso.basis.z.z)
			smooth = smooth and yaw >= -0.02 and yaw <= previous + 0.01
			previous = yaw
		_recover(player, pose, anchor, outgoing)
		held = held and _arm_clear(player, hand < 0)
	check.call(held, "Hold backhand through finish " + label)
	check.call(
		smooth and previous < 0.03 and kit.hips.basis.z.z > 0.99, "Recover directly to net " + label
	)


func _recover(player: Athlete, pose: Pose, anchor: Vector3, outgoing: Vector3) -> void:
	pose.stroke_age += DT
	pose.jump_height = maxf(0.0, pose.jump_height - DT * 4.0)
	if pose.jump_height == 0.0:
		pose.jump_progress = 0.0
	pose.lunge = pose.lunge.move_toward(Vector3.ZERO, DT * 5.0)
	player.sync(anchor, pose.contact + outgoing * pose.stroke_age, outgoing, DT, pose)


func _spin(check: Callable, player: Athlete, profile: int, chase: bool) -> void:
	var pose := Pose.new()
	pose.profile_id = Roster.identity(profile)
	pose.hand_flags = profile ^ pose.profile_id
	var hand := -1.0 if Roster.left(profile) else 1.0
	var point := player.basis * Vector3(-hand * 0.45, 3.04, -0.36)
	var previous := 0.0
	var previous_hips := 0.0
	var direction := hand if chase else -hand
	var rotation := 0.0
	var continuous := true
	var clear := true
	var in_front := true
	var free := player.kit.forearms[0 if hand > 0 else 1]
	var rise := sqrt(0.9 / 9.81)
	var start := -145 if chase else -65
	for tick in range(start, 73):
		var time := tick * DT
		pose.takeoff_in = -time - rise if tick >= -60 and time < -rise else INF
		var anchor := Vector3.ZERO
		if chase and tick < -80:
			pose.velocity = player.basis * Vector3(-hand * 2.4, 0, 4.0)
			anchor = pose.velocity * (tick + 80) * DT
		else:
			pose.velocity = Vector3.ZERO
		pose.jump_height = maxf(0.0, 0.45 - 4.905 * time * time)
		pose.jump_progress = 0.5 + time / (2 * rise) if pose.jump_height > 0 else 0.0
		var flight := player.basis * Vector3(0, -7, 5)
		if tick >= 0:
			pose.contact = point
			pose.stroke = &"jump_smash"
			pose.stroke_age = time
			flight = player.basis * Vector3(0, -8, -32)
		player.sync(anchor, point + flight * time, flight, 0.0 if tick == start else DT, pose)
		if tick >= -60 and tick <= -10:
			var racket := player.kit.torso.transform.inverse() * player.kit.racket.transform
			var strings := racket * (Vector3.UP * Athlete.Kit.GRIP_TO_CENTRE)
			in_front = in_front and racket.origin.z < -0.12 and strings.z < -0.12
		var arm := player.kit.torso.transform.affine_inverse() * free.transform
		var wrist := arm * (Vector3.DOWN * Athlete.FOREARM)
		if tick >= -60 and tick <= 44:
			# Both ends of the forearm must clear the jersey on the free side.
			clear = clear and -hand * arm.origin.x > 0.33 and -hand * wrist.x > 0.32
		if tick == -10:
			check.call(in_front, "Grip and strings stay in front during the backhand jump wind-up")
		if tick == -37 or tick == 35:
			check.call(
				-hand * wrist.x < 0.50, "Free arm folds beside the ribs at plant and landing"
			)
		if tick == 0:
			check.call(
				-hand * wrist.x > 0.68 and wrist.y < 0.47,
				"Open the free arm below shoulder height at impact"
			)
		var chest := player.kit.torso.basis.z
		var yaw := atan2(chest.x, chest.z)
		var delta := direction * angle_difference(previous, yaw)
		var hips := player._steps.hips
		var hip_step := direction * angle_difference(previous_hips, hips)
		previous_hips = hips
		previous = yaw
		rotation += delta
		if tick == -61 and chase:
			check.call(
				rotation > 2.3 and hips * hand > 1.8, "Establish the rear chase before loading"
			)
		if tick >= -60 and tick <= 30:
			continuous = continuous and delta > -0.02 and delta < 0.20 and hip_step >= -0.001
		if tick == 0:
			check.call(
				chest.z < -0.85 and player.kit.hips.basis.z.z < -0.75,
				"Face baseline at jump backhand contact"
			)
		if tick == 37:
			check.call(
				continuous and absf(rotation - TAU) < 0.25,
				"Mirror a continuous full turn by landing"
			)
	check.call(clear, "Keep the free elbow and wrist outside the torso throughout the spin")
	check.call(
		absf(rotation - TAU) < 0.03 and player.kit.hips.basis.z.z > 0.99,
		"Settle facing the net after the spin"
	)


func _service_turns(check: Callable, player: Athlete) -> void:
	for hand in [-1.0, 1.0]:
		var turns: Array[float] = []
		for serve in 3:
			var pose := Pose.new()
			pose.profile_id = 3
			pose.hand_flags = Roster.LEFT if hand < 0 else Roster.RIGHT
			pose.short_serve = serve > 0
			pose.flick_serve = serve == 2
			pose.stroke = &"serve"
			pose.contact = player.basis * Vector3(hand * 0.2, 1.03, -0.4)
			var flight := player.basis * Vector3(0, 2, -8)
			var index := 0 if hand < 0 else 1
			var turn := 0.0
			for tick in 13:
				pose.stroke_age = tick * DT
				var old := player.kit.palms[index].basis
				player.sync(
					Vector3.ZERO,
					pose.contact + flight * pose.stroke_age,
					flight,
					DT if tick else 0.0,
					pose
				)
				if tick:
					var q := (
						(player.kit.palms[index].basis * old.inverse()).get_rotation_quaternion()
					)
					if q.w < 0:
						q = -q
					var axis := -player.kit.forearms[index].basis.y
					turn += hand * 2.0 * atan2(Vector3(q.x, q.y, q.z).dot(axis), q.w)
			turns.append(turn)
		check.call(
			turns[0] < 0 and turns[1] > 0 and turns[2] > turns[1],
			"Gold pronates on high serves and adds supination for flicks"
		)
