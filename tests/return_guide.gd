extends RefCounted

const Court := preload("res://src/app/match_controller.gd")
const Game := preload("res://src/simulation/match.gd")
const Guide := preload("res://src/presentation/return_guide.gd")
const Coach := preload("res://src/progression/training.gd")
const Keys := preload("res://tests/scene.gd")
const DT := 1.0 / 120.0


func run(check: Callable, root: Window) -> bool:
	var court := preload("res://scenes/matches/singles.tscn").instantiate() as Court
	court.set_sound(false)
	root.add_child(court)
	var guide := court.view.guide
	_queue(check, court)
	var keys := Keys.new()
	var game := Game.new(Keys.RALLY_SEED)
	court.start(game)
	keys._tap(court, KEY_SPACE)
	for tick in roundi(game.serve_remaining / DT):
		court._physics_process(DT)
	check.call(
		not guide.visible and court.frame.hint == "Recover to centre",
		"A singles serve suggests recovery without showing an incoming target"
	)
	for tick in 300:
		court._physics_process(DT)
		if guide.visible:
			break
	var spot := guide.position
	check.call(
		(
			guide.visible
			and guide.phase == Guide.Phase.MOVE
			and guide.scale.x > 0.6
			and spot.z < guide.landing.z - 0.3
		),
		"A clear marks a stance in front of its landing"
	)
	guide.enabled = false
	court._physics_process(DT)
	check.call(not guide.visible, "Disabling the guide hides the timing ring during a return")
	guide.enabled = true
	court._physics_process(DT)
	check.call(
		guide.visible and guide.position.distance_to(spot) < 0.03,
		"Re-enabling the guide recovers the same interception"
	)
	spot = guide.position
	game.human = spot.slide(Vector3.UP)
	var countdown := false
	for tick in 250:
		court._physics_process(DT)
		if guide.phase == Guide.Phase.SET and guide.progress > 0.2 and guide.progress < 0.8:
			countdown = true
		if guide.phase == Guide.Phase.SWING:
			break
	check.call(
		(
			countdown
			and guide.position == spot
			and guide.phase == Guide.Phase.SWING
			and not game.reachable(game.human)
			and court.frame.hint.contains("Space   Hit")
			and court.frame.auto_shot == &"smash"
			and guide.material_override.get_shader_parameter("swing")
			and (
				guide.material_override.get_shader_parameter("cue")
				== Guide.cue_color(court.frame, guide.phase)
			)
		),
		"Stable spot counts down to a playable early tap at the actual feet"
	)
	keys._tap(court, KEY_SPACE)
	for tick in roundi(game.serve_remaining / DT):
		court._physics_process(DT)
	check.call(
		guide.phase == Guide.Phase.ARMED and game.feedback.is_empty(),
		"An early press is acknowledged without a miss message"
	)
	for tick in 18:
		court._physics_process(DT)
	check.call(
		game.strokes == 3 and game.hitter == 0 and not guide.visible,
		"The first advertised tap connects and clears the timing ring"
	)
	keys._tap(court, KEY_R)
	check.call(
		not guide.visible and court.frame.ready and not court.frame.swing_pending,
		"Restart clears the return cue and queued shot"
	)

	game = Game.new(16)
	court.start(game)
	keys._tap(court, KEY_SPACE)
	for tick in 300:
		court._physics_process(DT)
		if guide.visible:
			break
	check.call(
		(
			game.cpu_feet.stroke == &"drive"
			and guide.visible
			and guide.position.z < guide.landing.z - 0.8
		),
		"Fast drives suggest an earlier interception"
	)
	# This sprinting player is still too far away if they brake on the tap.
	for tick in 44:
		game.step(DT, Vector2.LEFT if tick >= 24 else Vector2.ZERO, 0.0, &"", tick >= 24)
	court._present(DT)
	check.call(
		guide.phase == Guide.Phase.MOVE and court.frame.hint_side() < 0,
		"Momentum alone cannot promise a swing while braking would miss"
	)

	game = Game.new(11, null, Game.Board.Format.QUICK, 1, 0, Game.Kind.DOUBLES)
	game.board.award(1)
	game.reset_point()
	court.start(game)
	keys._tap(court, KEY_SPACE)
	for tick in roundi(game.serve_remaining / DT):
		court._physics_process(DT)
	check.call(
		game.lineup.assigned == 2 and not guide.visible and court.frame.hint == "Partner receives",
		"Never direct a player into the partner's service return"
	)

	game = Game.new()
	var coach := Coach.new(game, Coach.Drill.SMASH)
	court.start(game, coach)
	keys._tap(court, KEY_SPACE)
	var aligned := true
	var saw_now := false
	var saw_late := false
	keys._keys([KEY_A, KEY_S], true)
	for tick in 280:
		if tick == 64:
			keys._keys([KEY_A, KEY_S], false)
		court._physics_process(DT)
		if court.frame.hint.begins_with("NOW"):
			if not saw_now:
				var original := court.frame.hint
				court.frame.hint = "Localized text"
				check.call(
					court.frame.hint_side() == court.frame.receiver,
					"Prompt language leaves timing intact"
				)
				court.frame.hint = original
			saw_now = true
			aligned = aligned and guide.visible and guide.phase == Guide.Phase.SWING
		if court.frame.hint.begins_with("Late"):
			saw_late = true
			aligned = aligned and not guide.visible
	check.call(
		aligned and saw_late and saw_now,
		"Practice cues agree with the coach through a missed smash"
	)
	court.free()
	return true


func _incoming(drop: bool) -> Game:
	var game := Game.new()
	game.cpu_enabled = false
	game.bird = Vector3(0, 2.5, -5)
	if drop:
		game.hit(1, 0, 1.65, 1.0, &"drop")
	else:
		game.hit(1, 0, 6.25, 2.05)
	game.human = game.lineup.target.center
	return game


func _queue(check: Callable, court: Court) -> void:
	var keys := Keys.new()
	var game := _incoming(true)
	game.step(24 * DT, Vector2.ZERO, 0, &"")
	court.start(game)
	var guide := court.view.guide
	check.call(
		guide.position.slide(Vector3.UP) == game.human and game.human_feet.in_circle,
		"Simulation and visible ring agree at the centre"
	)
	keys._keys([KEY_SPACE], true)
	for tick in 12:
		court._physics_process(DT)
	keys._keys([KEY_SPACE], false)
	for tick in 33:
		court._physics_process(DT)
	check.call(
		(
			court.frame.return_queued
			and game.human_feet.queue_age > 0.25
			and guide.phase == Guide.Phase.ARMED
			and guide.material_override.get_shader_parameter("swing")
		),
		"Released Space remains queued past 250 ms with a solid ring"
	)
	for tick in 30:
		court._physics_process(DT)
	check.call(
		(
			game.strokes == 2
			and game.hitter == 0
			and game.bird.z < 0
			and game.human_feet.queue_age < 0
		),
		"Early release returns a drop once and clears the queue"
	)
	var early := _incoming(false)
	var timed := _incoming(false)
	early.step(0.5, Vector2.ZERO, 0, &"clear")
	check.call(
		early.human_feet.queue_age > 0.49,
		"An early manual shot stays queued through the high flight"
	)
	timed.step(0.5, Vector2.ZERO, 0, &"")
	var tapped := false
	for tick in 240:
		var shoot := not tapped and timed.bird.y < 3.0 and timed.velocity.y < 0
		tapped = tapped or shoot
		timed.step(DT, Vector2.ZERO, 0, &"clear" if shoot else &"")
		early.step(DT, Vector2.ZERO, 0, &"")
		if early.strokes == 2:
			break
	check.call(
		(
			tapped
			and early.strokes == 2
			and timed.strokes == 2
			and early.human_feet.contact == timed.human_feet.contact
			and early.human_feet.quality < timed.human_feet.quality
		),
		"The same manual contact rewards better timing"
	)
	var outside := _incoming(false)
	outside.human.x += outside.config.return_radius + 0.01
	outside.step(0.3, Vector2.ZERO, 0, &"hit")
	check.call(
		outside.human_feet.swing == &"" and outside.human_feet.queue_age < 0,
		"A tap just beyond the circle keeps its ordinary deadline"
	)
	var moved := _incoming(false)
	moved.step(DT, Vector2.ZERO, 0, &"charge_clear")
	moved.step(0.2, Vector2.ZERO, 0, &"hold")
	moved.step(DT, Vector2.ZERO, 0, &"release")
	moved.step(0.4, Vector2.RIGHT, 1, &"")
	check.call(
		not moved.human_feet.in_circle and moved.human_feet.swing == &"",
		"Leaving the circle ends the extended wait for a grounded clear"
	)
	var reset := _incoming(false)
	reset.step(0.3, Vector2.ZERO, 0, &"hit")
	reset.restart()
	check.call(
		(
			reset.human_feet.queue_age < 0
			and not reset.human_feet.in_circle
			and reset.human_feet.swing == &""
		),
		"Restart clears the queued return and target"
	)
