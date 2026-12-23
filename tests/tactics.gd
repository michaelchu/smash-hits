extends RefCounted

const Game := preload("res://src/simulation/match.gd")
const Config := preload("res://src/simulation/config.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Footwork := preload("res://src/simulation/footwork.gd")
const Movement := preload("res://src/simulation/movement.gd")
const Shots := preload("res://src/simulation/shots.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const DT := 1.0 / 120.0
const OWN := Vector3(0, 0, -3.5)
const RIVAL := Vector3(1, 0, 3.5)
const HIGH := Vector3(0, 2.25, -3.5)


func run(check: Callable, _root: Window) -> bool:
	_reaction(check)
	_smash_defense(check)
	_prediction(check)
	_placement(check)
	_court_position(check)
	_styles(check)
	return true


func _smash_defense(check: Callable) -> void:
	for kind in [Game.Kind.SINGLES, Game.Kind.DOUBLES]:
		for lane: float in [0.0, 1.2, 1.75, 2.25]:
			var level := Tactics.Difficulty.NORMAL if lane <= 1.2 else Tactics.Difficulty.HARD
			var game := Game.new(1, null, Game.Board.Format.CLASSIC, level, 0, kind)
			game.cpu = OWN
			if kind == Game.Kind.DOUBLES:
				game.lineup.players[3].position = Vector3(-2, 0, -2)
			game.bird = Vector3(lane, 2.65, 4)
			game.hit(0, lane, 5.9, 0.48, &"smash")
			game.step(1.05, Vector2.ZERO, 0, &"")
			if lane == 2.25:
				check.call(game.strokes == 1, "A wide smash can still beat a central defender")
			else:
				check.call(
					game.strokes == 2 and game.bird.z > 0,
					"CPU returns smash in lane %s in mode %s" % [lane, kind]
				)
				if lane == 1.75:
					check.call(
						game.cpu_feet.stroke == &"block", "Stretched defender lunges into a block"
					)


func _singles(
	config: Config, value: int, level := 1, style := 0, own := OWN, rival := RIVAL
) -> Tactics:
	var ai := Tactics.new(config, value, level, style)
	var feet := Footwork.new(config, -1, config.cpu_speed)
	var other := Footwork.new(config, 1, config.human_speed)
	feet.reset(own)
	other.reset(rival)
	ai.configure_singles(feet, other)
	return ai


func _reaction(check: Callable) -> void:
	var config := Config.new()
	var left := _singles(config, 45)
	var right := _singles(config, 45)
	for tick in 18:
		left.observe(DT, true, Vector3(-2, 1.6, -1), Vector3.DOWN, OWN, RIVAL)
		right.observe(DT, true, Vector3(2, 1.6, -1), Vector3.DOWN, OWN, RIVAL)
	check.call(
		left.direction == right.direction and not left.sprint and not right.sprint,
		"No movement toward a new return before the reaction delay"
	)
	var incoming := Vector3(0, 1.8, -3.5)
	var last_delay := INF
	for level in 3:
		var ai := _singles(config, 6, level)
		var frames := 0
		while not ai.wants_swing and frames < 120:
			ai.observe(DT, true, incoming, Vector3.DOWN, OWN, RIVAL)
			frames += 1
		var delay := (frames - 1) * DT
		check.call(
			ai.wants_swing and delay >= 0.9 * config.cpu_reaction[level] and delay < last_delay,
			"Increasing difficulty shortens a nonzero reaction delay"
		)
		last_delay = delay
		var request := [ai.action, ai.aim]
		ai.observe(DT, true, incoming, Vector3.DOWN, OWN, Vector3(-1, 0, 3.5))
		check.call(
			not ai.wants_swing and [ai.action, ai.aim] == request,
			"A normal swing gets one attempt with the original aim"
		)
		ai.observe(DT, false, HIGH, Vector3.UP, Vector3(-2, 0, -6), RIVAL)
		check.call(
			not ai.wants_swing and ai.direction.x > 0 and ai.direction.y > 0,
			"Recover toward base after losing possession"
		)
		ai.observe(DT, true, incoming, Vector3.DOWN, OWN, RIVAL)
		check.call(not ai.wants_swing, "A new incoming shot requires a new read")
		ai.restart(6)
		for tick in frames:
			ai.observe(DT, true, incoming, Vector3.DOWN, OWN, RIVAL)
		check.call([ai.action, ai.aim] == request, "Restart reproduces shot and aim")


func _prediction(check: Callable) -> void:
	var config := Config.new()
	var flight := Flight.new(config)
	var incoming := Flight.State.new()
	var origin := Vector3(-2.4, 2.4, 5.3)
	incoming.reset(origin, flight.launch(origin, Vector3(1.9, 0, -5.65), 2.0))
	var ai := _singles(config, 11)
	var feet := Footwork.new(config, -1, config.cpu_speed)
	feet.reset(OWN)
	var anticipated := false
	var returned := false
	for tick in 240:
		ai.observe(DT, true, incoming.position, incoming.velocity, feet.position, RIVAL)
		if incoming.position.x < 0 and ai.direction.x > 0 and ai.direction.y < 0:
			anticipated = true
		if ai.wants_swing:
			returned = Movement.reachable(feet.position, incoming.position, config)
			break
		feet.preview(ai.direction, DT, ai.sprint)
		feet.commit()
		flight.advance(incoming, DT)
	check.call(
		anticipated, "Run toward the right rear court while the incoming clear is still left"
	)
	check.call(
		returned and incoming.position.y > 2.3, "Arrive for a high contact using ordinary footwork"
	)

	config = Config.new()
	config.cpu_reaction = Vector3.ZERO
	config.cpu_read_error = Vector3.ZERO
	var wide := Vector3(2, 1.7, -1.2)
	ai = _singles(config, 11)
	ai.observe(DT, true, wide, Vector3.DOWN, OWN, RIVAL)
	check.call(
		ai.sprint and ai.direction.x > 0 and ai.direction.length() <= 1.00001,
		"Request a bounded sprint toward a short return"
	)
	wide.x = -2
	ai.observe(DT, true, wide, Vector3.DOWN, OWN, RIVAL)
	check.call(ai.direction.x > 0, "A change of trajectory waits for the next observation")
	for tick in 16:
		ai.observe(DT, true, wide, Vector3.DOWN, OWN, RIVAL)
	check.call(ai.direction.x < 0, "Replanning responds to the new trajectory")


func _placement(check: Callable) -> void:
	var config := Config.new()
	config.cpu_reaction = Vector3.ZERO
	config.cpu_read_error = Vector3.ZERO
	var ai := _singles(config, 17, 1, 0, Vector3(0, 0, -1.25))
	var start := Vector3(0, 0, -1.25)
	for point: Vector3 in [
		Vector3(0, 2, 0.05),
		Vector3(0, 3.1, -1.25),
		Vector3(0, 0.1, -1.25),
		Vector3(1.25, 2.6, -1.25)
	]:
		ai.observe(DT, true, point, Vector3.DOWN, start, RIVAL)
		check.call(not ai.wants_swing, "Respect side, height and combined swing span")
	ai.observe(DT, true, start + Vector3(1.65, 1.1, 0), Vector3.DOWN, start, RIVAL)
	check.call(
		ai.wants_swing and ai.action == &"clear" and ai.direction.x > 0.9,
		"Steer into a low defensive lunge"
	)
	var feet := Footwork.new(config, -1, config.cpu_speed)
	feet.reset(start)
	var aim := ai.aim
	feet.prepare(ai.action, aim, start + Vector3(1.65, 1.1, 0), ai.direction)
	ai.observe(DT, true, start + Vector3(1.6, 1.1, 0), Vector3.DOWN, start, Vector3(-1, 0, 6))
	check.call(
		not ai.wants_swing and feet.lunging() and feet.swing == &"clear" and feet.swing_aim == aim,
		"One input starts a lunge with a fixed shot and aim"
	)
	for tick in ceili(config.lunge_duration / DT):
		ai.observe(DT, true, start + Vector3(1.65, 1.1, 0), Vector3.DOWN, start, RIVAL)
		feet.preview(ai.direction, DT, ai.sprint)
		feet.commit()
	check.call(
		not ai.wants_swing and feet.swing == &"", "A missed lunge expires without repeated swings"
	)
	var tight := start + Vector3.UP
	var seen := {}
	for i in 64:
		ai.reset_point()
		ai.observe(DT, true, tight, Vector3.DOWN, start, RIVAL)
		seen[Shots.classify(ai.action, tight, 0, config)] = true
	check.call(
		seen.size() == 2 and seen.has(&"net") and seen.has(&"lift"),
		"Low forecourt shots resolve to net touches and lifts only"
	)


func _court_position(check: Callable) -> void:
	var config := Config.new()
	config.cpu_reaction = Vector3.ZERO
	var against_front := _singles(config, 29, 1, 0, OWN, Vector3(-1, 0, 1))
	var against_back := _singles(config, 29, 1, 0, OWN, Vector3(-1, 0, 6))
	var more_clears := 0
	var more_drops := 0
	for i in 96:
		against_front.reset_point()
		against_back.reset_point()
		against_front.observe(DT, true, HIGH, Vector3.DOWN, OWN, Vector3(-1, 0, 1))
		against_back.observe(DT, true, HIGH, Vector3.DOWN, OWN, Vector3(-1, 0, 6))
		more_clears += int(against_front.action == &"clear") - int(against_back.action == &"clear")
		more_drops += int(against_back.action == &"drop") - int(against_front.action == &"drop")
	check.call(
		more_clears > 0 and more_drops > 0, "Attack the space in front of or behind a player"
	)
	check.call(
		against_front.aim > 0 and against_back.aim > 0, "Play away from a left-side opponent"
	)


func _styles(check: Callable) -> void:
	var config := Config.new()
	config.cpu_reaction = Vector3.ZERO
	var preferred := [&"", &"smash", &"clear", &"drop", &"drive"]
	for style in preferred.size():
		var ai := _singles(config, 127, Tactics.Difficulty.NORMAL, style)
		var count: Dictionary[StringName, int] = {}
		var serves := {}
		var placed := true
		for stroke in 128:
			ai.observe(DT, false, HIGH, Vector3.UP, OWN, RIVAL)
			ai.observe(DT, true, HIGH, Vector3.DOWN, OWN, RIVAL)
			placed = placed and ai.wants_swing and ai.aim < 0 and ai.aim >= -1
			var kind := ai.action
			match kind:
				&"slice", &"fast_drop":
					kind = &"drop"
				&"attack_clear":
					kind = &"clear"
				&"half_smash":
					kind = &"smash"
			count[kind] = count.get(kind, 0) + 1
			serves[ai.choose_serve()] = true
		check.call(placed, "Style %d targets open space within the aim bounds" % style)
		check.call(
			serves.has(&"high") and serves.has(&"short"), "Style %d varies its serve" % style
		)
		check.call(count.size() == 4, "Style %d mixes all four shot families" % style)
		if style != Tactics.Style.ALL_ROUNDER:
			check.call(
				count.get(preferred[style], 0) == count.values().max(),
				"Style %d favours %s when all options are open" % [style, preferred[style]]
			)
