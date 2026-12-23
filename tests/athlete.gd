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
	_jump_motion(check, player, 1.0)
	_contacts(check, player, 1.0)
	_skinning(check, player, 1.0)
	_partner(check, player, 1.0)
	player.free()
	var opponent := Athlete.new(Art.GOLD, true)
	root.add_child(opponent)
	_jump_motion(check, opponent, -1.0)
	_contacts(check, opponent, -1.0)
	_skinning(check, opponent, -1.0)
	_partner(check, opponent, -1.0)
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
		gap = minf(gap, shoes[1].position.x - shoes[0].position.x)
		if shoes[0].global_position.distance_to(before) < 0.0001:
			planted += 1
		if shoes[0].position.y > 0.17:
			lifted += 1
	check.call(gap > 0.2, "Lateral sprint keeps ankles from crossing")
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
			and rig.get_bone_count() == 15
			and skin.get_bind_count() == 15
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
