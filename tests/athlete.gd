extends RefCounted

const Athlete := preload("res://src/presentation/athlete.gd")
const Kit := preload("res://src/presentation/athlete_kit.gd")
const Art := preload("res://src/presentation/primitives.gd")
const Pose := preload("res://src/presentation/player_pose.gd")
const DT := 1.0 / 120.0


func run(check: Callable, root: Window) -> bool:
	var player := Athlete.new()
	root.add_child(player)
	var pose := Pose.new()
	var bird := Vector3(0, 1, -4)
	player.sync(Vector3.ZERO, bird, Vector3.ZERO, 0.0)
	var ready := player.kit.torso.position.y
	for tick in 12:
		player.sync(Vector3.ZERO, bird, Vector3.BACK, DT, pose)
	check.call(player.kit.shoes[0].position.y > 0.12, "Receiving starts a split step")
	for tick in 18:
		pose.jump_height = (tick + 1) * 0.28 / 18.0
		player.sync(Vector3.ZERO, bird, Vector3.ZERO, DT, pose)
	check.call(
		player.kit.shoes[1].position.y > 0.35 and player.position.y == 0.0,
		"Jump lifts shoes while match anchor remains on the court"
	)
	pose.jump_height = 0.0
	pose.lunge = Vector3.RIGHT
	player.sync(Vector3.ZERO, bird, Vector3.ZERO, 0.0, pose)
	check.call(
		player.kit.torso.position.y < ready - 0.1 and player.kit.shoes[1].position.x > 0.5,
		"Lunge lowers hips and reaches with the lead foot"
	)
	_footwork(check, player)
	_depth_steps(check, player, 1.0)
	_strokes(check, player, 1.0)
	_jump_motion(check, player, 1.0)
	_contacts(check, player, 1.0)
	_skinning(check, player, 1.0)
	_partner(check, player, 1.0)
	player.free()
	var opponent := Athlete.new(Art.GOLD, true)
	root.add_child(opponent)
	_depth_steps(check, opponent, -1.0)
	_strokes(check, opponent, -1.0)
	_jump_motion(check, opponent, -1.0)
	_contacts(check, opponent, -1.0)
	_skinning(check, opponent, -1.0)
	_partner(check, opponent, -1.0)
	_gold_lift(check, opponent)
	_gold_preparation(check, opponent)
	_gold_handshake(check, opponent)
	_gold_smash(check, opponent)
	_gold_overheads(check, opponent)
	opponent.free()
	return true


func _partner(check: Callable, captain: Athlete, side: float) -> void:
	var club := Art.MINT if side > 0 else Art.GOLD
	var kit := Color("37adff") if side > 0 else Color("ff614d")
	var partner := Athlete.new(club, side < 0, true)
	captain.get_parent().add_child(partner)
	var paint: PackedColorArray = partner.kit.skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var original: PackedColorArray = captain.kit.skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	check.call(
		(
			_count_colour(paint, kit) > paint.size() * 0.1
			and _count_colour(paint, club) > 0
			and _count_colour(original, kit) == 0
		),
		"Distinct partner kit with shared trim on side %d" % side
	)
	var grip := captain.kit.rig.find_bone("Grip.R" if side > 0 else "Grip.L")
	var before := captain.kit.rig.get_bone_global_pose(grip)
	_skinning(check, partner, side)
	check.call(
		captain.kit.rig.get_bone_global_pose(grip).is_equal_approx(before),
		"Partner strokes leave the other racket alone on side %d" % side
	)
	for athlete in [captain, partner]:
		check.call(athlete.kit.skin.get_blend_shape_count() == 2, "Both grip shapes exported")
		_roster_steps(check, athlete)
		_roster_ready(check, athlete)
		_roster_backhands(check, athlete)
		_roster_lunge(check, athlete)
		_roster_lunge_grip(check, athlete, &"net")
		_roster_lunge_grip(check, athlete, &"lift")
	partner.free()


func _count_colour(paint: PackedColorArray, swatch: Color) -> int:
	var linear := swatch.srgb_to_linear()
	var count := 0
	for vertex in paint:
		# The GLBs and cached imports round linear paint to eight bits.
		var diff := vertex - linear
		if Vector3(diff.r, diff.g, diff.b).length_squared() < 0.0002:
			count += 1
	return count


func _footwork(check: Callable, player: Athlete) -> void:
	var pose := Pose.new()
	var anchor := Vector3.ZERO
	var bird := Vector3.FORWARD * 3
	player.sync(anchor, bird, Vector3.ZERO, 0.0, pose)
	var gap := INF
	var planted := 0
	var lifted := 0
	for tick in 90:
		pose.velocity = Vector3.RIGHT * minf(5.6, 0.26 * tick)
		anchor += pose.velocity * DT
		var before := player.kit.shoes[0].global_position
		player.sync(anchor, bird, Vector3.ZERO, DT, pose)
		var shoes := player.kit.shoes
		gap = minf(gap, (shoes[1].position - shoes[0].position).dot(player.kit.hips.basis.x))
		if shoes[0].global_position.distance_to(before) < 0.0001:
			planted += 1
		if shoes[0].position.y > 0.17:
			lifted += 1
	check.call(gap > 0.2, "Lateral crossover keeps ankles in separate lanes relative to the pelvis")
	check.call(
		planted >= 5 and lifted >= 5, "Foot alternates between a world-space plant and swing"
	)


func _contacts(check: Callable, player: Athlete, side: float) -> void:
	var pose := Pose.new()
	var anchor := Vector3(0.31, 0, 3.0 * side)
	var contact := Vector3(0.9, 1.96, anchor.z - 0.48 * side)
	pose.contact = contact
	pose.stroke = &"clear"
	pose.stroke_age = 0.0
	player.sync(anchor, contact, Vector3.ZERO, 0.0, pose)
	var centre := player.kit.racket.global_transform * (Vector3.UP * Kit.GRIP_TO_CENTRE)
	check.call(
		centre.distance_to(contact) < 0.003 and pose.contact == contact,
		"Racket finds reachable contact without changing the snapshot on side %d" % side
	)
	for tick in 23:
		pose.stroke_age += DT
		player.sync(anchor, Vector3.ZERO, Vector3.ZERO, DT, pose)
	var follow := player.kit.racket.global_transform * (Vector3.UP * Kit.GRIP_TO_CENTRE)
	check.call(follow.distance_to(centre) > 0.25, "Stroke follows through on side %d" % side)


func _skinning(check: Callable, player: Athlete, side: float) -> void:
	var rig := player.kit.rig
	var body := player.kit.skin
	var skin := body.skin
	check.call(
		(
			body.get_node(body.skeleton) == rig
			and rig.get_bone_count() == 19
			and skin.get_bind_count() == 19
		),
		"Full Blender skeleton drives the athlete on side %d" % side
	)

	# Find a real vertex at the racket rim. The editor uses named skin binds
	# while a GLTFDocument may use indices before the first editor import.
	var grip := rig.find_bone("Grip.R" if side > 0 else "Grip.L")
	var slot := -1
	for i in skin.get_bind_count():
		if skin.get_bind_name(i) == rig.get_bone_name(grip) or skin.get_bind_bone(i) == grip:
			slot = i
			break
	var rim := Vector3.UP * (Kit.GRIP_TO_CENTRE + 0.154)
	var rest_tip := rig.get_bone_global_rest(grip) * rim
	var arrays := body.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var vertex := -1
	for i in vertices.size():
		if (
			bones[i * 4] == slot
			and weights[i * 4] > 0.99
			and vertices[i].distance_to(rest_tip) < 0.02
		):
			vertex = i
			break
	check.call(vertex >= 0, "Racket geometry is bound to the hitting hand on side %d" % side)
	if vertex < 0:
		return
	var local_tip := skin.get_bind_pose(slot) * vertices[vertex]
	var anchor := Vector3(-0.5, 0.0, 3.0 * side)
	for row: Array in [
		[&"serve", Vector3(0.48, 1.1, -0.32)],
		[&"drive", Vector3(-0.69, 1.35, -0.52)],
		[&"net", Vector3(0.99, 0.61, -0.60)],
		[&"slice", Vector3(0.55, 2.32, -0.35)],
		[&"jump_smash", Vector3(0.55, 2.74, -0.34)],
	]:
		var pose := Pose.new()
		pose.stroke_age = 0.0
		pose.stroke = row[0]
		var target: Vector3 = row[1]
		target.z *= side
		pose.contact = anchor + target
		if pose.stroke == &"net":
			pose.lunge = target.slide(Vector3.UP).normalized()
		if pose.stroke == &"jump_smash":
			pose.jump_height = 0.38
		player.sync(anchor, pose.contact, Vector3.ZERO, 0.0, pose)
		var hand := rig.global_transform * rig.get_bone_global_pose(grip)
		var error := (hand * local_tip).distance_to(player.kit.racket.global_transform * rim)
		var centre := hand * (Vector3.UP * Kit.GRIP_TO_CENTRE)
		check.call(
			error < 0.021 and centre.distance_to(pose.contact) < 0.03,
			"%s aligns the skinned rim with the grip and shuttle on side %d" % [pose.stroke, side]
		)


func _jump_motion(check: Callable, player: Athlete, hand: float) -> void:
	var pose := Pose.new()
	var racket := 1 if hand > 0 else 0
	var kit := player.kit
	var high := Vector3(0, 5, -hand)
	pose.stroke = &"jump_smash"
	pose.stroke_age = 2.0
	pose.takeoff_in = 0.08
	player.sync(Vector3.ZERO, high, Vector3.ZERO, 0.0, pose)
	check.call(
		(
			kit.torso.position.y < 0.82
			and kit.torso.basis.x.z * hand > 0.5
			and kit.shoes[racket].position.y < 0.10
		),
		"Load on planted shoes and draw the racket shoulder back on hand %d" % hand
	)
	pose.takeoff_in = INF
	pose.jump_progress = 0.26
	pose.jump_height = 0.35
	player.sync(Vector3.ZERO, high, Vector3.ZERO, 0.0, pose)
	var back := kit.shoes[racket].position.z - kit.shoes[1 - racket].position.z
	check.call(
		back > 0.45 and kit.torso.basis.y.z > 0.15,
		"Arch and tuck the rear heel before impact on hand %d" % hand
	)
	pose.jump_progress = 0.5
	pose.jump_height = 0.45
	pose.stroke_age = 0.0
	pose.contact = Vector3(0.34, 2.78, -hand * 0.23)
	player.sync(Vector3.ZERO, pose.contact, Vector3.ZERO, 0.0, pose)
	var centre := kit.racket.global_transform * (Vector3.UP * Kit.GRIP_TO_CENTRE)
	check.call(
		centre.distance_to(pose.contact) < 0.003,
		"Jump rotation preserves racket contact on hand %d" % hand
	)
	pose.jump_progress = 0.78
	pose.jump_height = 0.31
	pose.stroke_age = 0.17
	player.sync(Vector3.ZERO, high, Vector3.ZERO, 0.0, pose)
	check.call(
		(
			kit.shoes[racket].position.z < kit.shoes[1 - racket].position.z - 0.4
			and kit.torso.basis.y.z < -0.25
		),
		"Scissor and fold forward after contact on hand %d" % hand
	)
	pose.jump_progress = 0
	pose.jump_height = 0
	pose.stroke_age = 0.33
	pose.recovery = 0.9
	player.sync(Vector3.ZERO, high, Vector3.ZERO, 0.0, pose)
	check.call(
		kit.torso.position.y < 0.82 and absf(kit.shoes[racket].position.y - Athlete.ANKLE) < 0.001,
		"Bend the knees at landing on hand %d" % hand
	)


func _strokes(check: Callable, player: Athlete, hand: float) -> void:
	var kit := player.kit
	var index := 1 if hand > 0 else 0
	# The same three metres should take two or three footfalls at either pace.
	for ticks: int in [80, 180]:
		var moving := Pose.new()
		moving.velocity = player.basis.x * 3.0 / (ticks * DT)
		player.sync(Vector3.ZERO, Vector3.FORWARD, Vector3.ZERO, 0.0, moving)
		var contacts := 0
		for tick in ticks:
			var before := floori(player._cycle * 2)
			player.sync(
				moving.velocity * DT * (tick + 1), Vector3.FORWARD, Vector3.ZERO, DT, moving
			)
			contacts += int(before != floori(player._cycle * 2))
		check.call(contacts in [2, 3], "Three metres takes two or three steps at either pace")
	var gaps: Array[float] = []
	for direction: float in [-1, 1]:
		var runner := Pose.new()
		var position := Vector3.ZERO
		runner.velocity = Vector3.RIGHT * direction * hand * 4.7
		var lead := 1 if direction > 0 else 0
		for tick in 80:
			position += runner.velocity * DT
			player.sync(
				position, Vector3.FORWARD * hand * 4, Vector3.ZERO, 0.0 if tick == 0 else DT, runner
			)
			var shoes := kit.shoes
			gaps.append(shoes[1].position.x - shoes[0].position.x)
			if tick == 3:
				check.call(
					shoes[lead].position.y > shoes[1 - lead].position.y,
					"Leading shoe steps out first"
				)
	check.call(
		gaps.min() > 0.2 and gaps.min() < 0.45 and gaps.max() > 0.7,
		"Chassé opens and gathers without a crossover"
	)
	var wraps := PackedFloat32Array()
	for row: Array in [
		[&"clear", Vector3(0.53, 2.37, -0.41), Vector3(0, -6, 2)],
		[&"drive", Vector3(-0.73, 1.34, -0.65), Vector3(0, -1, 8)],
		[&"clear", Vector3(-0.59, 2.29, 0.34), Vector3(0, -6, 2)],
		[&"kill", Vector3(0.32, 2.01, -0.72), Vector3(0, -2, 5)],
	]:
		var pose := Pose.new()
		var point: Vector3 = row[1]
		var incoming: Vector3 = row[2]
		point.z *= hand
		incoming.z *= hand
		var wind := 0.0
		for tick in range(-54, 0):
			player.sync(
				Vector3.ZERO,
				point + incoming * DT * tick,
				incoming,
				0.0 if tick == -54 else DT,
				pose
			)
			if tick == -13:
				wind = player._stroke.twist
		pose.stroke = row[0]
		pose.contact = point
		pose.stroke_age = 0.0
		var outgoing := Vector3.FORWARD * hand * 20
		player.sync(Vector3.ZERO, point, outgoing, DT, pose)
		var grip := kit.racket
		var centre := grip.global_transform * (Vector3.UP * Kit.GRIP_TO_CENTRE)
		check.call(
			centre.distance_to(point) < 0.03 and absf(grip.basis.z.dot(grip.basis.y)) < 0.001,
			"Live %s aligns the string bed on hand %d" % [pose.stroke, hand]
		)
		wraps.append(grip.basis.x.signed_angle_to(kit.palms[index].basis.x, grip.basis.y) * hand)
		if point.z * hand > 0:
			var free := kit.torso.transform.affine_inverse() * kit.forearms[1 - index].transform
			var wrist := free * (Vector3.DOWN * Athlete.FOREARM)
			check.call(
				-hand * wrist.x > 0.53 and wrist.y < free.origin.y and free.origin.y < 0.32,
				"Free arm opens below shoulder height at rear backhand contact"
			)
			check.call(
				(
					kit.hips.basis.z.z < -0.4
					and kit.torso.basis.z.z < -0.6
					and kit.shoes[index].position.x * hand < -0.2
				),
				"Rear backhand turns hips, shoulders and racket foot"
			)
		elif pose.stroke == &"drive":
			check.call(
				kit.hips.basis.z.z > 0.5 and kit.thumbs[index].basis.y.dot(grip.basis.y) > 0.98,
				"Compact drive braces the thumb without turning the back"
			)
		for t in 14:
			pose.stroke_age += DT
			player.sync(Vector3.ZERO, point + outgoing * pose.stroke_age, outgoing, DT, pose)
		var sign_turn := hand if point.x < 0 else -hand
		check.call(
			wind * sign_turn < 0 and player._stroke.twist * sign_turn > 0,
			"Reverse the forearm roll through %s contact" % pose.stroke
		)
		pose.stroke_age = 0.65
		player.sync(Vector3.ZERO, Vector3.FORWARD * hand * 4, outgoing, 0.0, pose)
		check.call(kit.hips.basis.is_equal_approx(Basis.IDENTITY), "Recover to face the net")
	check.call(
		absf(wraps[0]) < 0.01 and wraps[1] > wraps[2] and wraps[2] > 0.5 and wraps[3] < -0.4,
		"Forehand, thumb, bevel and panhandle grips mirror with the hitting hand"
	)


func _depth_steps(check: Callable, player: Athlete, hand: float) -> void:
	var pose := Pose.new()
	var kit := player.kit
	var racket := 1 if hand > 0 else 0
	var anchor := Vector3.ZERO
	var court := player.basis
	var incoming := court * Vector3.BACK
	for depth: float in [1, -1]:
		var bird := court * Vector3(0, 3.5, -5)
		player.sync(anchor, bird, incoming, 0, pose)
		var planted := 0
		var stagger := 0.0
		var turn := 0.0
		pose.velocity = court * Vector3.BACK * depth * 4.3
		for tick in 72:
			var previous := kit.shoes[racket].global_position
			var before := kit.hips.basis
			anchor += pose.velocity * DT
			player.sync(anchor, anchor + bird, incoming, DT, pose)
			turn = maxf(turn, before.x.angle_to(kit.hips.basis.x))
			if tick >= 24:
				planted += int(previous.distance_to(kit.shoes[racket].global_position) < 0.001)
				stagger += depth * (kit.shoes[racket].position.z - kit.shoes[1 - racket].position.z)
		check.call(
			kit.hips.basis.x.z * hand * depth > 0.65 and kit.torso.basis.x.z * hand * depth > 0.65,
			"Depth travel turns both hips and torso on hand %d" % hand
		)
		check.call(
			stagger / 48.0 > 0.22 and planted > 2,
			"The racket shoe plants behind on retreat and in front on approach"
		)
		check.call(
			kit.head.basis.z.z > 0.85 and turn < 0.12 and player.position == anchor,
			"Head tracks the shuttle through a smooth turn without root drift"
		)
		pose.velocity = Vector3.ZERO
	pose.lunge = court * Vector3.FORWARD
	for tick in 24:
		player.sync(anchor, anchor + court * Vector3(0, 0.65, -1.1), incoming, DT, pose)
	check.call(
		kit.shoes[racket].position.z < -0.4 and kit.shoes[racket].basis.z.z > 0.94,
		"The racket foot leads a net lunge with toes down the approach"
	)
	pose.lunge = Vector3.ZERO
	pose.stroke = &"net"
	pose.contact = anchor + court * Vector3(0, 0.65, -1.1)
	pose.velocity = court * Vector3.BACK * 3.8
	for tick in 44:
		pose.stroke_age = tick * DT
		anchor += pose.velocity * DT
		player.sync(anchor, pose.contact, -incoming, DT, pose)
	check.call(
		kit.hips.basis.x.z * hand < -0.4,
		"Stepping back from a net shot keeps the racket foot forward"
	)
	pose.velocity = Vector3.ZERO
	for tick in 48:
		pose.stroke_age += DT
		player.sync(anchor, anchor - incoming * 4, -incoming, DT, pose)
	check.call(
		kit.hips.basis.z.z > 0.99 and kit.torso.basis.z.z > 0.95,
		"Recovery squares the player for the next split step"
	)
	pose = Pose.new()
	pose.velocity = court * Vector3(-hand * 3, 0, 3)
	var flight := court * Vector3(-hand * 3, -2, 6)
	var shuffled := false
	var clearance := INF
	var relaxed := true
	for tick in 42:
		anchor += pose.velocity * DT
		player.sync(anchor, anchor + court * Vector3(0.1 * hand, 5, -2), flight, DT, pose)
		var racket_pose := kit.torso.transform.affine_inverse() * kit.racket.transform
		var strings := racket_pose * (Vector3.UP * Kit.GRIP_TO_CENTRE)
		clearance = minf(clearance, minf(-racket_pose.origin.z, -strings.z))
		if tick == 8:
			check.call(
				player._cycle == 0 and kit.hips.basis.x.z * hand < -0.8,
				"Pivot precedes the first backhand shuffle"
			)
		if tick >= 14 and player._cycle > 0:
			shuffled = true
			var free := kit.torso.transform.affine_inverse() * kit.forearms[1 - racket].transform
			var wrist := free * (Vector3.DOWN * Athlete.FOREARM)
			relaxed = (
				relaxed
				and -hand * free.origin.x > 0.25
				and -hand * wrist.x > 0.29
				and -hand * wrist.x < 0.49
				and wrist.y < 0.2
				and wrist.z < -0.12
			)
			check.call(
				kit.torso.basis.z.z < -0.35 and kit.hips.basis.z.z < 0,
				"Stay turned throughout the rear backhand shuffle"
			)
	check.call(
		clearance > 0.1,
		(
			"Grip and strings stay in front of the chest through the pivot and shuffle on hand %d"
			% hand
		)
	)
	check.call(
		relaxed, "Free elbow stays beside the ribs with the hand low and forward while shuffling"
	)
	check.call(shuffled, "Shuffle begins after the pivot")
	check.call(
		kit.hips.basis.x.z * hand < -0.7,
		"A backhand retreat turns toward the non-racket side before reaching the corner"
	)
	pose.velocity = court * Vector3(hand * 3, 0, 3)
	for tick in 38:
		anchor += pose.velocity * DT
		player.sync(anchor, anchor + court * Vector3(hand, 4, -2), incoming, DT, pose)
	check.call(
		kit.hips.basis.x.z * hand > 0.65 and player._cycle > 0,
		"A forehand correction releases the rear backhand stance"
	)


func _gold_lift(check: Callable, player: Athlete) -> void:
	var pose := Pose.new()
	pose.stroke = &"lift"
	var hit := Vector3(0.49, 1.15, -0.65)
	pose.contact = player.basis * hit
	for tick in 22:
		pose.stroke_age = tick * DT
		player.sync(
			Vector3.ZERO, pose.contact, player.basis * Vector3(0, 6, -9), DT if tick else 0.0, pose
		)
		var centre := player.kit.racket.transform * (Vector3.UP * Kit.GRIP_TO_CENTRE)
		if tick == 0:
			check.call(centre.distance_to(hit) < 0.04, "Gold meets a backhand lift on the strings")
		if tick == 21:
			check.call(
				centre.y > hit.y + 0.18 and centre.z < -0.5,
				"Gold finishes a backhand lift up and in front"
			)


func _gold_preparation(check: Callable, player: Athlete) -> void:
	var kit := player.kit
	for jumping: bool in [false, true]:
		var pose := Pose.new()
		var flight := player.basis * Vector3(0, -5, 2)
		var contact := player.basis * Vector3(-0.42, 2.92 if jumping else 2.35, -0.36)
		var high := true
		var previous_height := -INF
		for tick in range(-54, 0):
			if jumping and tick >= -36:
				pose.jump_progress = (36 + tick) / 72.0
				pose.jump_height = 1.8 * pose.jump_progress * (1.0 - pose.jump_progress)
			player.sync(
				Vector3.ZERO, contact + flight * tick * DT, flight, DT if tick > -54 else 0.0, pose
			)
			if tick == -20 and not jumping:
				var elbow := kit.forearms[0].position
				var upper := elbow - kit.arms[0].position
				var bend := (-upper).angle_to(kit.racket.position - elbow)
				var guide := kit.forearms[1].transform * (Vector3.DOWN * Athlete.FOREARM)
				check.call(
					(
						upper.x < -0.15
						and upper.z > 0.15
						and absf(bend - PI / 3) < 0.03
						and guide.y > kit.arms[1].position.y + 0.50
					),
					"Standing Gold uses the jump wind-up and raised guide arm"
				)
			if tick >= -28:
				var height := kit.forearms[0].position.y - kit.arms[0].position.y
				if jumping or player._wind > 0:
					# Once extended, the arm tracks the descending shuttle.
					if player._wind > 0:
						high = high and height > -0.15 and height >= previous_height - 0.015
					else:
						high = high and height > 0.20
				else:
					high = high and height >= 0
				previous_height = height
		check.call(high, "Gold holds the prepared elbow without dipping before extension")
		if jumping:
			check.call(kit.torso.rotation.y > 0.7, "Gold stays coiled until the apex")


func _gold_handshake(check: Callable, player: Athlete) -> void:
	var kit := player.kit
	for index in 2:
		var pose := Pose.new()
		pose.hand_flags = Kit.Roster.LEFT if index == 0 else Kit.Roster.RIGHT
		var side := -1.0 if index == 0 else 1.0
		var bird := player.basis * Vector3(side * 0.42, 3.6, -0.45)
		for phase: float in [0.34, 0.45, 0.50]:
			pose.jump_progress = phase
			pose.jump_height = 1.8 * phase * (1.0 - phase)
			player.sync(Vector3.ZERO, bird, player.basis * Vector3(0, -6, 4), 0.0, pose)
			var palm := kit.palms[index].basis
			var elbow := kit.forearms[index].position
			var upper := elbow - kit.arms[index].position
			var forearm := elbow.direction_to(kit.racket.position)
			check.call(
				(
					upper.x * side > 0.15
					and upper.z > 0.15
					and absf((-upper).angle_to(forearm) - PI / 3) < 0.03
				),
				"Gold holds a sixty-degree bend with the elbow out and back"
			)
			check.call(
				(
					forearm.slide(palm.y).normalized().dot(palm.x * side) > 0.96
					and palm.z.dot(kit.racket.basis.z) > 0.99
				),
				"Gold's jump grip keeps the index knuckle away from the forearm on either hand"
			)


func _gold_smash(check: Callable, player: Athlete) -> void:
	var kit := player.kit
	var pose := Pose.new()
	pose.jump_progress = 0.14
	pose.jump_height = 0.22
	var bird := player.basis * Vector3(-0.18, 3.6, -0.45)
	player.sync(Vector3.ZERO, bird, player.basis * Vector3(0, -6, 4), 0.0, pose)
	check.call(
		kit.racket.basis.y.angle_to(Vector3.UP) < deg_to_rad(5),
		"Gold holds the racket upright at takeoff"
	)
	pose.jump_progress = 0.34
	pose.jump_height = 0.40
	player.sync(Vector3.ZERO, bird, player.basis * Vector3(0, -6, 4), 0.0, pose)
	var wrist := kit.racket.position
	var head := kit.racket.transform * (Vector3.UP * Kit.GRIP_TO_CENTRE)
	check.call(
		(
			kit.forearms[0].position.z > wrist.z + 0.10
			and head.z > wrist.z
			and kit.racket.basis.y.angle_to(Vector3.UP) < deg_to_rad(15)
		),
		"Gold draws her elbow behind the upright racket"
	)
	check.call(kit.skin.get_blend_shape_value(0) == 0.0, "Relaxed grip during wind-up")
	var loaded := wrist - kit.arms[0].position
	var hips := kit.hips.rotation.y
	pose.jump_progress = 0.5
	pose.jump_height = 0.45
	player.sync(Vector3.ZERO, bird, player.basis * Vector3(0, -6, 4), 0.0, pose)
	check.call(
		(
			(kit.racket.position - kit.arms[0].position).distance_to(loaded) < 0.01
			and absf(kit.hips.rotation.y - hips) < 0.01
			and kit.torso.rotation.y > 0.7
		),
		"Gold carries the loaded hand and hips to the apex"
	)
	pose.jump_progress = 0.59
	player.sync(Vector3.ZERO, bird, player.basis * Vector3(0, -6, 4), 0.0, pose)
	check.call(kit.torso.rotation.y < 0.5 and kit.hips.rotation.y < hips, "Gold turns after rising")
	pose.jump_progress = 0.45
	player.sync(Vector3.ZERO, bird, Vector3.ZERO, DT, pose)
	var partial := kit.skin.get_blend_shape_value(0)
	check.call(partial > 0 and partial < 1, "Grip closes before impact")
	var impact := Pose.new()
	impact.jump_progress = 0.5
	impact.jump_height = 0.45
	impact.stroke = &"jump_smash"
	impact.stroke_age = 0
	impact.contact = player.basis * Vector3(-0.34, 2.78, -0.23)
	player.sync(Vector3.ZERO, impact.contact, Vector3.ZERO, DT, impact)
	check.call(
		kit.skin.get_blend_shape_value(0) == 1.0 and kit.skin.get_blend_shape_value(1) == 0.0,
		"Only Gold's racket hand closes fully"
	)
	kit.display(pose)
	check.call(
		is_equal_approx(kit.skin.get_blend_shape_value(0), partial),
		"Seeking restores partial finger closure"
	)
	kit.display(impact)
	check.call(kit.skin.get_blend_shape_value(0) == 1.0, "Seek to impact restores the squeeze")
	impact.hand_flags = Kit.Roster.RIGHT
	player.sync(Vector3.ZERO, impact.contact, Vector3.ZERO, 0.0, impact)
	check.call(
		kit.skin.get_blend_shape_value(1) == 1 and kit.skin.get_blend_shape_value(0) == 0,
		"Grip mirrors when Gold changes hands"
	)
	impact.stroke_age = 0.20
	impact.jump_progress = 0.83
	player.sync(Vector3.ZERO, bird, Vector3.ZERO, DT, impact)
	check.call(kit.skin.get_blend_shape_value(1) == 0.0, "Fingers relax on the follow-through")


func _gold_overheads(check: Callable, player: Athlete) -> void:
	var kit := player.kit
	var heights: Dictionary[StringName, float] = {}
	var pressures: Dictionary[StringName, float] = {}
	var faces: Dictionary[StringName, Vector3] = {}
	var point := Vector3(-0.35, 2.45, -0.32)
	for shot: StringName in [&"clear", &"smash", &"half_smash", &"drop", &"fast_drop", &"slice"]:
		var pose := Pose.new()
		pose.stroke = shot
		pose.contact = player.basis * point
		var flight := player.basis * Vector3(0, -2, -32)
		for frame in 20:
			pose.stroke_age = frame * DT
			player.sync(
				Vector3.ZERO,
				pose.contact + flight * pose.stroke_age,
				flight,
				DT if frame else 0.0,
				pose
			)
			var strings := kit.racket.transform * (Vector3.UP * Kit.GRIP_TO_CENTRE)
			if frame == 0:
				check.call(strings.distance_to(point) < 0.015, "Gold centres the cork on " + shot)
				pressures[shot] = kit.skin.get_blend_shape_value(0)
				faces[shot] = kit.racket.basis.z
			if frame == 19:
				heights[shot] = strings.y
				check.call(strings.z < -0.35, "Gold finishes in front on " + shot)
				if shot == &"slice":
					check.call(strings.x > 0.15, "Left-handed slice brushes across the body")
	check.call(
		heights[&"clear"] > heights[&"half_smash"] and heights[&"half_smash"] > heights[&"smash"],
		"Gold controls the depth of the overhead finish"
	)
	check.call(
		heights[&"drop"] > heights[&"fast_drop"] + 0.2, "Slow drop stops higher than fast drop"
	)
	check.call(
		(
			pressures[&"drop"] < pressures[&"fast_drop"]
			and pressures[&"half_smash"] < pressures[&"smash"]
		),
		"Gold uses a softer grip for controlled returns"
	)
	check.call(
		faces[&"drop"].angle_to(faces[&"slice"]) > 0.18, "Slice turns the string face at contact"
	)


func _roster_ready(check: Callable, player: Athlete) -> void:
	for hand: int in [Kit.Roster.LEFT, Kit.Roster.RIGHT]:
		var pose := Pose.new()
		pose.hand_flags = hand
		pose.stroke = &"clear"
		pose.contact = player.basis * Vector3(-0.2 if hand == Kit.Roster.LEFT else 0.2, 2.45, -0.35)
		var flight := player.basis * Vector3(0, 6, -20)
		for tick in 72:
			pose.stroke_age = tick * DT
			player.sync(
				Vector3.ZERO,
				pose.contact + flight * pose.stroke_age,
				flight,
				DT if tick else 0.0,
				pose
			)
		var racket := player.kit.racket
		check.call(
			absf(racket.basis.z.dot(Vector3.RIGHT)) > 0.999,
			"Player recovers with the strings facing the sidelines on hand %d" % hand
		)
		var centre := racket.transform * (Vector3.UP * Kit.GRIP_TO_CENTRE)
		check.call(
			centre.z < racket.position.z and centre.y > racket.position.y,
			"Player keeps the racket in front and above the wrist"
		)
		check.call(
			player._stroke.grip == Athlete.StrokeMotion.Grip.FOREHAND,
			"Neutral stance releases the panhandle"
		)


func _roster_backhands(check: Callable, player: Athlete) -> void:
	var kit := player.kit
	for hand: int in [Kit.Roster.LEFT, Kit.Roster.RIGHT]:
		var finishes: Dictionary[StringName, Vector3] = {}
		var pressure: Dictionary[StringName, float] = {}
		var index := 0 if hand == Kit.Roster.LEFT else 1
		for shot: StringName in [&"clear", &"drop", &"drive", &"block", &"jump_smash"]:
			var pose := Pose.new()
			pose.hand_flags = hand
			pose.stroke = shot
			var local := Vector3(0.53, 2.35, 0.26)
			if shot == &"block":
				local = Vector3(0.65, 0.87, -0.58)
			elif shot == &"drive":
				local = Vector3(0.53, 1.35, -0.48)
			elif shot == &"jump_smash":
				local = Vector3(0.53, 2.92, -0.28)
				pose.jump_height = 0.45
			if index == 1:
				local.x = -local.x
			pose.contact = player.basis * local
			var flight := player.basis * Vector3(0, 0, -25)
			for tick in 22:
				pose.stroke_age = tick * DT
				if shot == &"jump_smash":
					pose.jump_progress = 0.5 + pose.stroke_age / 0.6
					pose.jump_height = 0.45 - 4.905 * pose.stroke_age ** 2
				player.sync(
					Vector3.ZERO,
					pose.contact + flight * pose.stroke_age,
					flight,
					DT if tick else 0.0,
					pose
				)
				var centre := kit.racket.transform * (Vector3.UP * Kit.GRIP_TO_CENTRE)
				if tick == 0:
					check.call(
						centre.distance_to(local) < 0.015, "Player centres the backhand " + shot
					)
					var expected := (
						Athlete.StrokeMotion.Grip.THUMB
						if shot in [&"drive", &"block"]
						else Athlete.StrokeMotion.Grip.BEVEL
					)
					check.call(
						player._stroke.grip == expected,
						"Player selects the backhand grip for " + shot
					)
					pressure[shot] = kit.skin.get_blend_shape_value(index)
				if shot in [&"drive", &"block"]:
					var elbow := kit.forearms[index].position
					var arm := kit.racket.position - elbow
					if shot == &"block":
						check.call(
							arm.x * signf(local.x) > 0.12,
							"Block keeps elbow outside the hand through the finish"
						)
					check.call(
						(
							arm.x * local.x > 0
							and arm.z < 0
							and arm.angle_to(kit.racket.basis.y) < PI / 2
						),
						shot + " extends across and forward without folding the wrist"
					)
					var free := kit.forearms[1 - index].transform * (Vector3.DOWN * Athlete.FOREARM)
					check.call(
						free.y < kit.arms[1 - index].position.y,
						shot + " keeps free hand below shoulder"
					)
				finishes[shot] = centre - local
			if shot != &"jump_smash":
				var previous := kit.forearms[index].position
				var largest_step := 0.0
				for tick in range(22, 60):
					pose.stroke_age = tick * DT
					player.sync(
						Vector3.ZERO, pose.contact + flight * pose.stroke_age, flight, DT, pose
					)
					var current := kit.forearms[index].position
					largest_step = maxf(largest_step, previous.distance_to(current))
					previous = current
				check.call(
					largest_step < (0.06 if shot == &"block" else 0.095),
					shot + " elbow returns to ready without snapping inward"
				)
		check.call(
			pressure[&"drop"] < pressure[&"drive"] and pressure[&"drive"] < pressure[&"clear"],
			"Backhand grip pressure reflects the shot"
		)
		check.call(
			finishes[&"clear"].z < finishes[&"drop"].z - 0.1,
			"Backhand clear carries farther than the soft drop"
		)
		check.call(absf(finishes[&"drive"].y) < 0.12, "Backhand drive stays flat")
		check.call(finishes[&"jump_smash"].y < -0.8, "Jumping backhand finishes down")


func _roster_lunge(check: Callable, player: Athlete) -> void:
	for hand: int in [Kit.Roster.LEFT, Kit.Roster.RIGHT]:
		var pose := Pose.new()
		pose.hand_flags = hand
		var index := 0 if hand == Kit.Roster.LEFT else 1
		var direction := player.basis * Vector3.FORWARD
		var anchor := Vector3.ZERO
		var bird := direction + Vector3.UP * 0.7
		player.sync(anchor, bird, Vector3.ZERO, 0.0, pose)
		var shoe := player.kit.shoes[index]
		for tick in range(1, 21):
			pose.lunge = direction * (tick / 20.0)
			player.sync(anchor, bird, Vector3.ZERO, DT, pose)
			if tick == 16:
				check.call(shoe.basis.z.y < -0.2, "Lead toes lift before the heel lands")
		var planted := shoe.global_position
		for tick in range(1, 11):
			anchor += direction * 0.012
			pose.lunge = direction * (1.0 - tick * 0.04)
			player.sync(anchor, bird, Vector3.ZERO, DT, pose)
		check.call(
			shoe.global_position.distance_to(planted) < 0.002, "Player loads a stationary lead shoe"
		)
		check.call(-shoe.global_basis.z.dot(direction) > 0.98, "Lead toes follow the lunge")
		pose.lunge = direction * 0.33
		player.sync(anchor, bird, Vector3.ZERO, DT, pose)
		check.call(shoe.basis.z.y > 0.18, "Heel lifts on push-off")


func _roster_lunge_grip(check: Callable, player: Athlete, shot: StringName) -> void:
	for lane in [-1.0, 1.0]:
		var pose := Pose.new()
		pose.hand_flags = Kit.Roster.LEFT
		var point := player.basis * Vector3(0.60 * lane, 0.53, -0.75)
		var flight := player.basis * Vector3(0, -5, 3)
		pose.lunging = true
		for tick in range(-19, 0):
			pose.lunge = point.slide(Vector3.UP).normalized() * smoothstep(-19.0, 0.0, tick)
			player.sync(
				Vector3.ZERO, point + flight * tick * DT, flight, 0.0 if tick == -19 else DT, pose
			)
			if tick >= -5:
				var elbow := player.kit.forearms[0].position
				check.call(
					(
						elbow.x < player.kit.racket.position.x
						and elbow.x < player.kit.arms[0].position.x
					),
					"Elbow stays outside the wrist and shoulder before lunge contact"
				)
		pose.lunging = false
		pose.stroke = shot
		pose.contact = point
		var kit := player.kit
		var outgoing := player.basis * Vector3(0, 4, -6)
		var stable := true
		var start := Vector3.ZERO
		var previous := Vector3.ZERO
		var outward := true
		for tick in 17:
			pose.stroke_age = tick * DT
			player.sync(Vector3.ZERO, point + outgoing * pose.stroke_age, outgoing, DT, pose)
			var hand := kit.racket.position - kit.arms[0].position
			if tick == 0:
				start = hand
			else:
				outward = outward and hand.z <= previous.z + 0.001 and hand.y >= previous.y - 0.001
			previous = hand
			var arm := kit.forearms[0].basis
			var grip := kit.racket.basis
			if tick == 0:
				var centre := kit.racket.global_transform * (Vector3.UP * Kit.GRIP_TO_CENTRE)
				check.call(
					centre.distance_to(point) < 0.002, "Lunge hinge preserves shuttle contact"
				)
			stable = stable and arm.z.dot(grip.z) > 0.999 and (-arm.y).dot(grip.y) > 0.0
		check.call(stable, "Lunge racket stays in the forearm hinge plane without folding back")
		if shot == &"lift":
			check.call(
				outward and previous.z < start.z - 0.2 and previous.y > start.y + 0.1,
				"Lunge lift sweeps forward and up without reversing"
			)


func _roster_steps(check: Callable, player: Athlete) -> void:
	var pose := Pose.new()
	var bird := Vector3.UP + player.basis * Vector3.FORWARD * 4
	player.sync(Vector3.ZERO, bird, Vector3.ZERO, 0.0, pose)
	var ready := player.kit.torso.position.y
	var absorbed := false
	for tick in 28:
		player.sync(Vector3.ZERO, bird, player.basis * Vector3.BACK, DT, pose)
		if (
			tick >= 16
			and player.kit.torso.position.y < ready - 0.015
			and player.kit.shoes[1].position.x > 0.28
		):
			absorbed = true
		if tick == 7:
			check.call(player.kit.shoes[0].position.y > 0.12, "Player hops on opponent contact")
	check.call(absorbed, "Player absorbs the split step")
	pose.velocity = player.basis * Vector3.RIGHT * 5.5
	var anchor := Vector3.ZERO
	var passed := false
	for tick in 84:
		anchor += pose.velocity * DT
		player.sync(anchor, bird, Vector3.ZERO, DT, pose)
		var shoes := player.kit.shoes
		if shoes[0].position.x > shoes[1].position.x:
			passed = true
			check.call(
				absf(shoes[0].position.z - shoes[1].position.z) > 0.12,
				"Crossover clears supporting shoe"
			)
	check.call(passed, "Player crosses over during a lateral sprint")
	player.sync(Vector3.ZERO, bird, Vector3.ZERO, 0.0, Pose.new())
	check.call(absf(player.kit.hips.basis.x.z) < 0.01, "Restart clears the crossover")
