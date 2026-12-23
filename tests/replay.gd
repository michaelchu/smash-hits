extends RefCounted

const Replay := preload("res://src/presentation/replay.gd")
const Match := preload("res://src/simulation/match.gd")
const Scene := preload("res://scenes/matches/singles.tscn")
const Keyboard := preload("res://tests/scene.gd")
const Camera := preload("res://src/presentation/match_camera.gd")
const Controller := preload("res://src/app/match_controller.gd")
const DT := 1.0 / 120.0


func run(check: Callable, root: Window) -> bool:
	_reuse(check)
	var game := Match.new()
	var replay := Replay.new()
	check.call(not replay.begin(), "No replay before play")
	game.waiting = false
	for i in Replay.CAPACITY + 42:
		game.bird.x = i
		replay.capture(game, "")
	check.call(
		replay.begin() and replay.current().bird.x == 42 and replay.count == Replay.CAPACITY,
		"Only the most recent twelve seconds are retained"
	)
	check.call(
		replay.seek(30).bird.x == Replay.CAPACITY + 41 and replay.seek(-20).bird.x == 42,
		"Seeking clamps at either end of a wrapped buffer"
	)
	var court := Scene.instantiate()
	root.add_child(court)
	var keys := Keyboard.new()
	keys._tap(court, KEY_SPACE)
	for i in 150:
		court._physics_process(DT)
	var before: Vector3 = court.simulation.bird
	var score: Array = court.simulation.score.duplicate()
	_review(check, court, keys)
	keys._tap(court, KEY_T)
	keys._tap(court, KEY_SPACE)
	for i in 20:
		court._physics_process(DT)
	check.call(
		(
			court.replay.active
			and court.replay.slow
			and court.replay.position < 13
			and court.view._hud.frame.bird != before
		),
		"Replay plays old frames at half speed"
	)
	keys._tap(court, KEY_LEFT)
	check.call(court.replay.position < 1, "Rewind from the keyboard")
	check.call(
		court.simulation.bird == before and court.simulation.score == score,
		"Playback leaves the live shuttle and score unchanged"
	)
	keys._tap(court, KEY_RIGHT)
	for i in 75:
		court._physics_process(DT)
	check.call(
		(
			not court.replay.active
			and court.view._hud.replay_progress < 0
			and court.simulation.bird != before
		),
		"Automatic replay exit resumes live play"
	)
	keys._tap(court, KEY_R)
	check.call(not court.replay.begin() and court.simulation.score == [0, 0], "R clears the replay")
	keys._tap(court, KEY_M)
	check.call(not court.sound_enabled, "Mute is local to the scene")
	court.free()
	return true


func _review(check: Callable, court: Controller, keys: Keyboard) -> void:
	var actors := court.view._actors
	var camera := court.view.camera
	var live := camera.transform
	var rig := actors._cpu.kit.rig
	var live_bones := _bones(rig)
	var live_attitude := actors._shuttle.quaternion
	var active := court.simulation.bird
	keys._tap(court, KEY_T)
	keys._tap(court, KEY_P)
	var index := court.replay.position
	var snapshot := court.replay.current()
	var saved := _bones(rig)
	var heading := actors._shuttle.quaternion
	for i in 40:
		court._physics_process(DT)
	check.call(
		(
			court.replay.frozen
			and court.replay.position == index
			and not court.view.guide.visible
			and camera.angle == Camera.Angle.SIDELINE
		),
		"Pause holds the sideline replay without a landing assist"
	)
	keys._tap(court, KEY_RIGHT)
	check.call(
		court.replay.position == index + 1 and court.replay.current() != snapshot,
		"A paused seek advances one physics tick"
	)
	keys._tap(court, KEY_C)
	check.call(
		(
			camera.projection == Camera3D.PROJECTION_ORTHOGONAL
			and camera.angle == Camera.Angle.OVERHEAD
		),
		"Overhead review removes perspective from line calls"
	)
	keys._tap(court, KEY_LEFT)
	keys._tap(court, KEY_C)
	var tracking := camera.transform
	check.call(
		(
			camera.angle == Camera.Angle.TRACKING
			and camera.projection == Camera3D.PROJECTION_PERSPECTIVE
			and court.replay.current() == snapshot
			and saved == _bones(rig)
			and heading == actors._shuttle.quaternion
		),
		"Seeking and changing camera preserve the exact recorded pose"
	)
	keys._tap(court, KEY_RIGHT)
	keys._tap(court, KEY_LEFT)
	check.call(
		camera.transform == tracking,
		"Tracking camera returns to its original location after stepping"
	)
	keys._tap(court, KEY_C)
	check.call(camera.transform == live, "Fourth angle uses the match view")
	keys._tap(court, KEY_C)
	# Check restoration before the next live physics tick.
	keys._keys([KEY_T], true)
	keys._keys([KEY_T], false)
	check.call(not court.replay.active and camera.transform == live, "Replay restores live camera")
	check.call(active == court.simulation.bird, "Replay leaves live shuttle position untouched")
	# Godot converts rotations between basis matrices and quaternions when
	# restoring poses. Compare the reconstructed transforms within float precision.
	check.call(
		Basis(actors._shuttle.quaternion).is_equal_approx(Basis(live_attitude)),
		"Replay restores live shuttle orientation"
	)
	var restored := _bones(rig)
	check.call(live_bones.size() == restored.size(), "Replay keeps the live skeleton")
	for i in mini(live_bones.size(), restored.size()):
		check.call(
			live_bones[i].is_equal_approx(restored[i]),
			"Replay restores bone " + rig.get_bone_name(i)
		)
	keys._tap(court, KEY_T)
	keys._tap(court, KEY_P)
	keys._tap(court, KEY_LEFT)
	check.call(
		court.replay.current().near_pose.serving and not court.replay.contact_frame(),
		"Replay opens on the preparation"
	)
	court._show_replay(court.replay.seek(court.simulation.config.service_windup.x - DT))
	check.call(
		(
			court.replay.contact_frame()
			and court.view._hud.review_point.is_equal_approx(
				camera.unproject_position(court.replay.current().near_pose.contact)
			)
		),
		"Launch frame marks the high serve on the racket"
	)
	keys._tap(court, KEY_RIGHT)
	check.call(not court.view._hud.review_point.is_finite(), "The next tick clears the contact cue")
	court.stop_replay()


func _bones(rig: Skeleton3D) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for i in rig.get_bone_count():
		result.append(rig.get_bone_pose(i))
	return result


func _reuse(check: Callable) -> void:
	var replay := Replay.new()
	var room := Controller.Four.new()
	room.side = 2
	room.active_humans = 15
	var game := Match.new(11, null, 0, 1, 0, Match.Kind.DOUBLES)
	var frame := Controller.FrameBuilder.new(game).capture(replay, null, room, false, true)
	check.call(frame.network_seat == 2 and frame.active_seats == 15, "Seat context captured")
	game = Match.new()
	var practice := Controller.Training.new(game)
	var builder := Controller.FrameBuilder.new(game)
	check.call(
		(
			builder.capture(replay, practice, null, false, true) == frame
			and frame.network_seat == -1
			and frame.active_seats == 0
			and frame.quality.is_empty()
			and frame.radius > 0
		),
		"Practice clears online state on reused frame"
	)
	var singles := Controller.FrameBuilder.new(Match.new()).capture(replay, null, null, false, true)
	check.call(
		(
			singles == frame
			and singles.drill == -1
			and singles.radius == 0
			and singles.target == Vector3.ZERO
		),
		"Singles clears practice state"
	)
