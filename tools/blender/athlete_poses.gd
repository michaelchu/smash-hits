extends SceneTree
## Export editable reference keys using the same rig and court-space poses as the game.

const Athlete := preload("res://src/presentation/athlete.gd")
const Art := preload("res://src/presentation/primitives.gd")
const Pose := preload("res://src/presentation/player_pose.gd")


func _initialize() -> void:
	call_deferred("_export")


func _export() -> void:
	quit(1)
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Pass a destination JSON file after --")
		return
	var result := {"Mint": _poses(Art.MINT, 1), "Gold": _poses(Art.GOLD, -1)}
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if not file:
		push_error("Cannot open pose export")
		return
	file.store_string(JSON.stringify(result))
	file.close()
	quit(0)


func _poses(colour: Color, side: int) -> Array:
	var player := Athlete.new(colour)
	root.add_child(player)
	var frames := []
	var config := preload("res://data/match.tres")
	var high: Vector3 = config.serve_offset
	var low: Vector3 = config.low_serve_offset
	# Label, frame, stroke, seconds after contact, target, jump, recovery.
	for key: Array in [
		["Ready", 1, &"", 0, Vector3(0, 1.8, -7), 0, 0],
		["Hold", 5, &"", 0, low, 0, 0],
		["Short serve", 9, &"serve", 0, low, 0, 0],
		["Short follow", 12, &"serve", 0.14, low, 0, 0],
		["Hold", 16, &"", 0, low, 0, 0],
		["Release", 20, &"", 0, high + Vector3.UP * 0.24, 0, 0],
		["High serve", 24, &"serve", 0, high, 0, 0],
		["Drive up", 29, &"serve", 0.16, high, 0, 0],
		["Split", 45, &"", 0, Vector3(0, 1.8, -6), 0.045, 0],
		["Backhand", 57, &"drive", 0, Vector3(-0.69, 1.35, -0.52), 0, 0],
		["Recover", 70, &"", 0, Vector3(0, 1.8, -7), 0, 0.85],
		["Net lunge", 87, &"net", 0, Vector3(0.99, 0.61, -0.6), 0, 0.9],
		["Push off", 99, &"", 0, Vector3(0, 1.8, -4), 0, 0.6],
		["Clear", 115, &"clear", 0, Vector3(0.55, 2.32, -0.35), 0, 0],
		["Load", 131, &"", 0, Vector3(0, 3.1, -2.5), 0, 1],
		["Jump smash", 141, &"jump_smash", 0, Vector3(0.55, 2.74, -0.34), 0.38, 0],
		["Follow through", 146, &"jump_smash", 0.16, Vector3(0.55, 2.74, -0.34), 0.24, 0],
		["Land", 151, &"", 0, Vector3(0.3, 0.5, -4), 0, 1],
		["Rear backhand", 160, &"clear", 0, Vector3(-0.59, 2.29, 0.34), 0, 0],
		["Backhand finish", 164, &"clear", 0.13, Vector3(-0.59, 2.29, 0.34), 0, 0],
		["Net kill", 176, &"kill", 0, Vector3(0.32, 2.01, -0.72), 0, 0],
		["Retreat", 188, &"", 0, Vector3(0, 4, -4), 0, 0],
		["Net approach", 200, &"", 0, Vector3(0, 1, -4), 0, 0],
		["Push back", 210, &"net", 0.42, Vector3(0, 1, -3), 0, 0],
		["Ready", 222, &"", 0, Vector3(0, 1.8, -7), 0, 0],
	]:
		var pose := Pose.new()
		pose.stroke = key[2]
		pose.stroke_age = INF if pose.stroke == &"" else float(key[3])
		pose.contact = key[4]
		pose.contact.x *= side
		pose.jump_height = key[5]
		pose.recovery = key[6]
		pose.serving = key[0] in ["Hold", "Release"]
		pose.preparation = 0.45 if key[0] == "Release" else 0.0
		pose.short_serve = key[0] in ["Short serve", "Short follow"]
		if key[0] == "Retreat" or key[0] == "Push back":
			pose.velocity = Vector3.BACK * 4.0
		elif key[0] == "Net approach":
			pose.velocity = Vector3.FORWARD * 4.0
		if key[0] == "Load":
			pose.takeoff_in = 0.08
		elif pose.stroke == &"jump_smash":
			pose.jump_progress = 0.5 if pose.stroke_age == 0 else 0.78
		if pose.stroke == &"net":
			pose.lunge = pose.contact.slide(Vector3.UP).normalized()
		var bird := (
			Vector3(0, 2, -4) if pose.stroke_age < INF and pose.stroke_age > 0 else pose.contact
		)
		player.sync(Vector3.ZERO, bird, Vector3.ZERO, 0.0, pose)
		var rig := player.kit.rig
		var bones := {}
		for i in rig.get_bone_count():
			var change := rig.get_bone_global_pose(i) * rig.get_bone_global_rest(i).inverse()
			var columns := []
			for v: Vector3 in [change.basis.x, change.basis.y, change.basis.z, change.origin]:
				columns.append([v.x, v.y, v.z])
			bones[rig.get_bone_name(i)] = columns
		frames.append({"label": key[0], "frame": key[1], "bones": bones})
	player.free()
	return frames
