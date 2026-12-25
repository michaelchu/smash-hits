extends RefCounted

const Court := preload("res://src/app/match_controller.gd")
const Game := preload("res://src/simulation/match.gd")
const Session := preload("res://src/network/session.gd")
const DT := 1.0 / 120.0
const SERVE_TICKS := 108
const RALLY_SEED := 178
# A complete point against the live singles AI. Each row replaces the held keys.
# Clear right, recover for a forecourt touch on the left, then meet
# the opponent's high lift in the rear court and smash to the open side.
const RALLY := {
	0: [KEY_SPACE],
	60: [],
	131 + SERVE_TICKS: [KEY_A, KEY_W],
	146 + SERVE_TICKS: [KEY_A],
	149 + SERVE_TICKS: [],
	185 + SERVE_TICKS: [KEY_A, KEY_S],
	238 + SERVE_TICKS: [KEY_S],
	250 + SERVE_TICKS: [],
	361 + SERVE_TICKS: [KEY_J],
	362 + SERVE_TICKS: [KEY_D],
	363 + SERVE_TICKS: [],
	377 + SERVE_TICKS: [KEY_D, KEY_W],
	414 + SERVE_TICKS: [KEY_W],
	439 + SERVE_TICKS: [],
	578 + SERVE_TICKS: [KEY_D, KEY_W],
	635 + SERVE_TICKS: [KEY_W],
	640 + SERVE_TICKS: [KEY_W, KEY_K],
	641 + SERVE_TICKS: [KEY_A],
	642 + SERVE_TICKS: [],
	656 + SERVE_TICKS: [KEY_A, KEY_S],
	715 + SERVE_TICKS: [KEY_S],
	719 + SERVE_TICKS: [],
	737 + SERVE_TICKS: [KEY_A, KEY_S],
	768 + SERVE_TICKS: [],
	922 + SERVE_TICKS: [KEY_L],
	923 + SERVE_TICKS: [KEY_D],
	924 + SERVE_TICKS: [],
	938 + SERVE_TICKS: [KEY_D, KEY_W],
	984 + SERVE_TICKS: [KEY_D],
	988 + SERVE_TICKS: [],
}


func run(check: Callable, root: Window) -> bool:
	var scene: PackedScene = preload("res://scenes/matches/singles.tscn")
	var court := scene.instantiate()
	root.add_child(court)
	check.call(
		Engine.physics_ticks_per_second == Game.Config.RATE and Game.Config.RATE == 120,
		"Project uses 120 Hz physics"
	)
	check.call(root.get_camera_3d() != null, "Match camera is active")
	var hud: Court.MatchView.MatchHud = court.view._hud
	for winner: String in ["You win", "CPU wins", "Player 1 wins", "Player 2 wins"]:
		var result := winner + " the game   •   Change ends"
		check.call(
			hud.measure(result, hud._result_size(result), hud.italic) <= 420,
			"Result leaves room on both sides for %s" % winner
		)
	var world: Node3D = court.view._court
	var arena := world.get_node_or_null("Court01")
	var stands := arena.find_children("*", "MeshInstance3D", true, false) if arena else []
	check.call(
		stands.size() >= 1 and stands[0].get_aabb().size.x > 20.0, "Full-size Blender arena loaded"
	)
	check.call(
		(
			world._service_box.visible
			and world._service_box.position.x < 0
			and world._service_box.position.z < 0
		),
		"Even serve highlights diagonal court"
	)
	_tap(court, KEY_F6)
	check.call(not arena.visible and world._hall != null, "F6 opens Harbor")
	var hall: Node3D = world._hall
	var lights := hall.find_children("*", "DirectionalLight3D", false, false)
	check.call(lights.size() == 1 and lights[0].shadow_enabled, "Even court lighting casts shadows")
	check.call(
		hall.find_children("*", "SpotLight3D", true, false).is_empty(),
		"No circular spotlight on the mat"
	)
	for mat: MeshInstance3D in hall.find_children("PlayingMat", "MeshInstance3D", true, false):
		check.call(
			mat.material_override == world._rubber, "Side courts share the center mat material"
		)
		check.call(
			(mat.layers & lights[0].light_cull_mask) != 0, "Overhead light fades onto side courts"
		)
	for material in [world._rubber, world._floor_material]:
		check.call(
			material.get_shader_parameter("overhead_direction") == lights[0].global_basis.z,
			"Floor and mat share the same light falloff"
		)
	check.call(hall.find_child("courtside", true, false) != null, "Tournament officials loaded")
	check.call(hall.find_child("harbor", true, false) != null, "Harbor skyline loaded")
	court.restart()
	check.call(world._venue == 1, "Restart keeps Harbor")
	court.simulation.board.rally_practice = true
	court.restart()
	_tap(court, KEY_F6)
	check.call(world._venue == 3, "Free practice stays in Academy")
	check.call(
		(
			world._hall.find_child("courtside", true, false) == null
			and world._hall.find_child("trainees", true, false) == null
		),
		"Academy has no spectators"
	)
	court.simulation.board.rally_practice = false
	court.restart()
	_tap(court, KEY_F6)
	check.call(world._venue == 2, "Summit follows Harbor after practice")
	check.call(world._hall.find_child("summit", true, false) != null, "Summit upper deck loaded")
	_tap(court, KEY_F6)
	check.call(arena.visible and not world._hall, "Court 01 restored")
	check.call(is_equal_approx(court.view.light.light_energy, 1.35), "Court 01 lighting restored")
	var camera := root.get_camera_3d()
	var size := root.get_visible_rect().size
	var prediction := Vector3.ZERO
	for corner in [-1, 1]:
		var edge := camera.unproject_position(Vector3(3.4 * corner, 0, 7.3))
		check.call(
			edge.x > 0.2 * size.x and edge.x < 0.8 * size.x, "Near corner fits inside camera"
		)
	_tap(court, KEY_H)
	check.call(court.view.guide.enabled, "H leaves the return guide enabled")
	check.call(is_equal_approx(camera.fov, 45.288), "End camera starts at C")
	var probe := Court.MatchView.Frame.new()
	probe.bird = Vector3(0, 6.35, -4.5)
	court.view.camera.follow(probe, DT)
	var high_clear := camera.unproject_position(probe.bird)
	check.call(high_clear.y > size.y * 0.05 and camera.fov > 45.288, "High clear stays in view")
	var peak_fov := camera.fov
	var low := Court.MatchView.Frame.new()
	court.view.camera.follow(low, DT)
	check.call(camera.fov < peak_fov and camera.fov > 45.288, "Zoom eases back after a clear")
	court.view.camera.follow(probe, 0.0, true)
	check.call(is_equal_approx(camera.fov, peak_fov), "Replay recovers the recorded zoom")
	# Compare the next tick with and without a detour through a replay angle.
	var rising := Court.MatchView.Frame.new()
	rising.live = true
	rising.bird = Vector3(0, 4, -3)
	rising.velocity = Vector3(0, 15, 5)
	for tick in 12:
		court.view.camera.follow(rising, DT)
	var next := Court.MatchView.Frame.new()
	court.view.camera.follow(next, DT)
	var uninterrupted := camera.fov
	court.view.camera.select(Court.Camera.Angle.SIDELINE)
	court.view.camera.select(Court.Camera.Angle.END)
	court.view.camera.follow(rising, 0.0, true)
	court.view.camera.follow(next, DT)
	check.call(
		rising.lead_fov > rising.end_fov and is_equal_approx(camera.fov, uninterrupted),
		"Resuming a rising clear preserves both zoom stages"
	)
	probe.human = Vector3(0, 0, 7.3)
	probe.bird = Vector3(0, 1, 0)
	court.view.camera.follow(probe, DT)
	var foot := camera.unproject_position(probe.human)
	check.call(foot.y < size.y * 0.92, "Deep recovery stays in view")
	court.view.camera.follow(court.frame, 0.0)
	_keys([KEY_SPACE], true)
	court._physics_process(DT)
	_keys([KEY_SPACE], false)
	check.call(not court.simulation.waiting, "Space starts rally through input map")
	check.call(
		court.controls.take_action() == &"release" and court.controls.take_action() == &"",
		"Button release consumed once"
	)
	for tick in 600:
		court._physics_process(DT)
		if court.view.guide.visible:
			prediction = court.view.guide.landing
		if court.simulation.waiting:
			break
	check.call(
		(
			prediction.z > 0
			and prediction.slide(Vector3.UP).distance_to(court.simulation.point_contact) < 0.015
		),
		"Return forecast follows the flight to the floor"
	)
	check.call(
		not court.view.guide.visible and not world._service_box.visible, "Hints clear on a point"
	)
	check.call(court.simulation.score == [0, 1], "Full scene awards CPU point")
	_keys([KEY_R], true)
	court._physics_process(DT)
	_keys([KEY_R], false)
	check.call(
		court.simulation.waiting and court.simulation.score == [0, 0], "Restart resets match"
	)

	court.start(Game.new(RALLY_SEED))
	check.call(
		court.view.camera.flight.config == court.simulation.config,
		"Camera forecasts use the active match physics"
	)
	var held := []
	var contacts := 0
	var max_error := 0.0
	var last_contact := Vector3.INF
	var previous_fov := camera.fov
	var fastest_zoom := 0.0
	var roll := PalmRoll.new()
	for tick in 1040 + SERVE_TICKS:
		if RALLY.has(tick):
			_keys(held, false)
			held = RALLY[tick]
			_keys(held, true)
		var actors: Court.MatchView.Actors = court.view._actors
		var before := [actors._human.kit.palms[1].basis, actors._cpu.kit.palms[0].basis]
		court._physics_process(DT)
		fastest_zoom = maxf(fastest_zoom, absf(camera.fov - previous_fov) / DT)
		previous_fov = camera.fov
		roll.sample(check, court, before)
		if court.frame.strokes > contacts:
			contacts = court.frame.strokes
			var near: bool = court.frame.receiver == 1
			var actor = court.view._actors._human if near else court.view._actors._cpu
			var pose = court.frame.near_pose if near else court.frame.far_pose
			var rig: Skeleton3D = actor.kit.rig
			var bone := rig.find_bone("Grip.R" if near else "Grip.L")
			var grip := rig.global_transform * rig.get_bone_global_pose(bone)
			var centre: Vector3 = grip * (Vector3.UP * actor.kit.GRIP_TO_CENTRE)
			max_error = maxf(max_error, centre.distance_to(pose.contact))
			last_contact = pose.contact
			check.call(
				(
					court.frame.impact
					and court.frame.bird == court.simulation.bird
					and centre.distance_to(court.view._actors._shuttle.position) < 0.003
				),
				(
					"Visible cork meets the strings on %s without moving the simulated shuttle"
					% pose.stroke
				)
			)
		elif last_contact.is_finite():
			# Two physics updates per draw. The second tick already has the
			# outgoing shuttle, but the first draw must still show contact.
			var outgoing: Vector3 = court.frame.bird
			court.view._process(2 * DT)
			check.call(
				court.view._actors._shuttle.position.is_equal_approx(last_contact),
				"Impact survives a batched draw"
			)
			court.view._process(DT)
			check.call(
				(
					court.view._actors._shuttle.position.is_equal_approx(outgoing)
					and outgoing == court.simulation.bird
				),
				"Next draw restores flight"
			)
			last_contact = Vector3.INF
		if tick - SERVE_TICKS in [362, 641, 923]:
			check.call(
				not court.simulation.waiting and court.simulation.receiver == 1,
				"Player returns shuttle at tick %d" % tick
			)
	check.call(
		fastest_zoom > 0 and fastest_zoom < 25.0, "Rally zoom stays below 25 degrees per second"
	)
	check.call(
		contacts == 7 and max_error < 0.003, "All seven racket centres come within 3 mm of contact"
	)
	check.call(court.simulation.score == [1, 0], "Full keyboard rally wins a point")
	check.call(
		(
			court.simulation.point_contact.x > 2.0
			and court.simulation.point_contact.x < 2.59
			and absf(court.simulation.point_contact.z + 5.9) < 0.02
		),
		"Finishing smash lands in the right rear court"
	)
	_angles(check, court)
	_tap(court, KEY_R)
	_tap(court, KEY_C)
	_tap(court, KEY_V)
	check.call(court.frame.style == 1 and court.frame.difficulty == 2, "Select a hard attacker")
	_tap(court, KEY_F)
	_tap(court, KEY_F)
	check.call(court.simulation.board.target == 11, "Keyboard selects Quick play")
	_tap(court, KEY_K)
	for tick in roundi(court.simulation.serve_remaining / DT):
		court._physics_process(DT)
	check.call(court.simulation.serving and court.simulation.launch_speed < 20.0, "K serves short")
	_tap(court, KEY_R)
	for point in 10:
		court.simulation.board.award(1)
	court.simulation.reset_point()
	_tap(court, KEY_SPACE)
	for tick in 400:
		court._physics_process(DT)
	check.call(
		(
			court.frame.winner == 1
			and court.frame.history == [Vector2i(0, 11)]
			and court.frame.hint.contains("Rematch")
		),
		"Match result remains visible"
	)
	_tap(court, KEY_SPACE)
	check.call(
		(
			court.frame.ready
			and court.frame.history.is_empty()
			and court.frame.strokes == 0
			and court.simulation.board.target == 11
		),
		"Rematch preserves chosen format"
	)
	_versus(check, court)
	_online(check, court)
	_four_views(check, court)
	court.free()
	return true


func _angles(check: Callable, court: Court) -> void:
	var camera := court.view.camera
	var replay := court.replay
	var size := camera.get_viewport().get_visible_rect().size
	var safe := Rect2(10, 10, size.x - 20, size.y - 92)
	var scoreboard := Rect2(12, 12, 276, 144)
	var shot := Rect2(size.x - 268, 12, 256, 106)
	check.call(court.start_replay(), "Complete seven-stroke point is ready for replay")
	for i in camera.Angle.size():
		camera.select(i)
		var visible := true
		for index in replay.count:
			replay.position = index
			if i == camera.Angle.TRACKING:
				camera.track(replay.focus())
			camera.follow(replay.current(), 0.0, true)
			var pixel := camera.unproject_position(replay.current().display_bird())
			if replay.contact_frame() and i == camera.Angle.END:
				court._show_replay(replay.current())
				check.call(
					court.view._actors._shuttle.position.is_equal_approx(
						replay.current().hitter_pose().contact
					),
					"Replay displays recorded cork contact"
				)
			if not safe.has_point(pixel) or scoreboard.has_point(pixel) or shot.has_point(pixel):
				visible = false
				break
		check.call(
			visible, camera.LABELS[i] + " keeps the seven-stroke shuttle clear of HUD panels"
		)
		court._show_replay(replay.seek(12.0))
		check.call(
			not court.view._actors._marker.visible, "Grounded shuttle hides its tracking dot"
		)
		check.call(
			court.view._hud.review_point.is_equal_approx(
				camera.unproject_position(court.simulation.point_contact)
			),
			camera.LABELS[i] + " marks the actual landing"
		)
	court.stop_replay()
	check.call(not court.view._hud.review_point.is_finite(), "Live play clears the replay marker")


func _versus(check: Callable, court: Court) -> void:
	var game := Game.new(11, null, Game.Board.Format.QUICK, 1, 0, Game.Kind.VERSUS)
	court.start(game)
	check.call(
		(
			court.frame.hint == "Player 1 serves"
			and court.view._hud._score_name(0) == "PLAYER 1"
			and court.view._hud._score_name(1) == "PLAYER 2"
		),
		"Player numbers agree across serve cue and scoreboard"
	)
	_keys([KEY_SPACE], true)
	for tick in 176 + SERVE_TICKS:
		if tick == 60:
			_keys([KEY_SPACE], false)
		court._physics_process(DT)
	check.call(
		(
			court.frame.hint_side() == 1
			and court.frame.hint.begins_with("PLAYER 2")
			and court.frame.hint.contains("Smash")
		),
		"Shared Player 2 gets a highlighted smash while the contact is high"
	)

	# Reuse the same frame on each side of an offline session. A shot
	# submitted now will not arrive until the shuttle is below smash height.
	var peer := Session.new()
	peer.side = 1
	game.cpu_feet.energy = 0.23
	game.human_feet.energy = 0.84
	court.start(game, null, peer)
	var guest_hint := court.frame.hint
	check.call(
		(
			court.frame.hint_side() == 1
			and guest_hint.contains("Slice")
			and not guest_hint.contains("Smash")
		),
		"Guest sees only shots available after input delay"
	)
	check.call(
		court.frame.energy(0) == 0.84 and court.frame.energy(1) == 0.23,
		"Guest scoreboard tracks separate Player 1 and Player 2 energy"
	)
	peer.side = 0
	court.start(game, null, peer)
	check.call(
		court.frame.hint_side() == -1 and court.frame.hint.is_empty(),
		"Host never sees the guest's stroke prompt"
	)
	court.start(game)
	for tick in Session.Lockstep.LEAD:
		court._physics_process(DT)
	check.call(court.frame.hint == guest_hint, "Guest hint matches the delayed contact frame")
	for tick in 11:
		court._physics_process(DT)
	check.call(
		(
			court.frame.hint.contains("Lift")
			and court.frame.hint.contains("Drive")
			and not court.frame.hint.contains("Slice")
			and not court.frame.hint.contains("Smash")
		),
		"Shared Player 2's low return offers the correct stroke types"
	)
	_tap(court, KEY_J)
	court._physics_process(DT)
	check.call(
		game.cpu_feet.stroke == &"lift" and court.frame.hint_side() == -1,
		"Player 2 can play the advertised lift and the cue clears on contact"
	)

	game.board.restart(1)
	game.reset_point()
	_keys([KEY_ENTER], true)
	for tick in 170 + SERVE_TICKS:
		if tick == 60:
			_keys([KEY_ENTER], false)
		court._physics_process(DT)
	check.call(
		(
			court.frame.hint_side() == 0
			and court.frame.hint.contains("Clear")
			and court.frame.hint.contains("Smash")
		),
		"Shared Player 1 receives the left keyboard controls"
	)
	court.start(game, null, peer)
	check.call(
		(
			court.frame.hint_side() == 0
			and court.frame.hint.contains("Clear")
			and court.frame.hint.contains("Smash")
		),
		"Host receives the regular shot controls"
	)

	game.human = Vector3(0, 0, 0.65)
	game.bird = Vector3(0, 1.7, -0.1)
	game.velocity = Vector3(0, 0, 7)
	court._present(0.0)
	check.call(
		court.frame.hint.contains("Net") and game.bird.z < 0,
		"Host anticipates a reachable tape crossing without advancing the shuttle"
	)
	game.bird.y = 1.45
	court._present(0.0)
	check.call(court.frame.hint.is_empty(), "A looming net fault suppresses the network cue")

	for point in game.board.target:
		game.board.award(1)
	game.reset_point()
	court.start(game)
	check.call(court.frame.hint == "Rematch", "Shared results show the rematch action")
	_tap(court, KEY_ENTER)
	check.call(
		court.frame.ready and court.frame.score == Vector2i.ZERO,
		"Player 2 can restart a shared match"
	)


func _online(check: Callable, court: Court) -> void:
	var link := Session.new()
	link.online = true
	link.side = 1
	link.mode = Game.Board.Format.QUICK
	var game := link.create_match()
	court.start(game, null, link)
	var camera := court.view.camera
	check.call(camera.position.z < 0, "Guest watches from the Player 2 baseline")
	_keys([KEY_D, KEY_W], true)
	var input := court._network_command()
	_keys([KEY_D, KEY_W], false)
	check.call(
		input.aim == -1 and input.movement.x < 0 and input.movement.y > 0,
		"Guest moves and aims relative to camera"
	)
	for i in 11:
		game.board.award(1)
	court._present(DT)
	check.call(
		game.board.winner == 1 and court.frame.hint.contains("Request rematch"),
		"Online result waits for rematch votes"
	)
	link.offered = true
	court._present(0.0)
	check.call(court.frame.hint.contains("accept"), "Opponent vote invites acceptance")
	link.voted = true
	court._present(0.0)
	check.call(court.frame.hint.contains("Waiting"), "Local vote waits for opponent")
	court.start(Game.new())
	check.call(camera.position.z > 0, "Leaving online restores normal camera")


func _four_views(check: Callable, court: Court) -> void:
	for id in 4:
		var room := Court.Four.new()
		room.online = true
		room.side = id
		room.humans = 15
		room.active_humans = 15
		room.division = Game.Lineup.Pair.MIXED_MAN
		room.profiles = PackedInt32Array([2, 1, 3, 5])
		var game := room.create_match()
		court.start(game, null, room)
		check.call(
			court.frame.mixed and court.frame.network_seat == id, "Mixed view tracks seat %d" % id
		)
		check.call(
			court.view.camera.position.z * game.lineup.players[id].position.z > 0,
			"Each team plays toward the top of the screen"
		)
		check.call(
			(
				court.frame.hint
				== ["Your serve", "You receive", "Partner serves", "Partner receives"][id]
			),
			"Individual service instructions"
		)
		_keys([KEY_D, KEY_W], true)
		var input := court._network_command()
		_keys([KEY_D, KEY_W], false)
		var right := 1 if id % 2 == 0 else -1
		check.call(
			input.aim == right and input.movement.y * right < 0,
			"Doubles camera-relative aim and movement"
		)
		game.waiting = false
		game.receiver = id % 2
		_keys([KEY_Q], true)
		_keys([KEY_Q], false)
		check.call(
			court._network_command().action == &"mine" and court._network_command().action == &"",
			"Mine is sent once"
		)
		_keys([KEY_E], true)
		_keys([KEY_E], false)
		check.call(court._network_command().action == &"yours", "Yours targets the partner")
		room.humans = 1 << id
		game.waiting = true
		while game.board.winner < 0:
			if game.board.game_over:
				game.board.next_game()
			game.board.award(0)
		court._present(0.0)
		check.call(court.frame.hint.contains("another player"), "Lone player sees rematch limit")
	court.start(Game.new())


func _high_serve(court: Node) -> void:
	_keys([KEY_SPACE], true)
	for tick in 60:
		court._physics_process(DT)
	_keys([KEY_SPACE], false)


func _tap(court: Node, key: Key) -> void:
	_keys([key], true)
	court._physics_process(DT)
	_keys([key], false)


func _keys(keys: Array, pressed: bool) -> void:
	for code: int in keys:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()


# The seeded point has a right-handed clear, net touch and smash and a left-handed lift.
class PalmRoll:
	var angle := 0.0
	var frames := 0

	func sample(check: Callable, court: Court, before: Array) -> void:
		var frame := court.frame
		if frame.impact:
			angle = 0.0
			frames = 13 if frame.strokes in [3, 5, 6, 7] else 0
		if frames == 0:
			return
		var near := frame.receiver == 1
		var actor := court.view._actors._human if near else court.view._actors._cpu
		var index := 1 if near else 0
		var old: Basis = before[1 - index]
		var change := (actor.kit.palms[index].basis * old.inverse()).get_rotation_quaternion()
		if change.w < 0:
			change = -change
		if frame.strokes == 5:
			if frames == 13:
				check.call(
					absf(actor._strike.x) < 0.25 and not actor._stroke.reverse,
					"Central net touch stays on the forehand"
				)
			check.call(change.get_angle() < 0.35, "Net grip rolls without snapping at contact")
		# Project the palm's incremental rotation onto the elbow-to-wrist axis.
		var axis := -actor.kit.forearms[index].basis.y
		var axial := Vector3(change.x, change.y, change.z).dot(axis)
		angle += 2.0 * atan2(axial, change.w) * actor._hand
		frames -= 1
		if frames == 0:
			if frame.strokes in [5, 7]:
				check.call(angle < -0.15, "Forehand stroke %d pronates" % frame.strokes)
			else:
				check.call(angle > 0.15, "Backhand stroke %d supinates" % frame.strokes)
