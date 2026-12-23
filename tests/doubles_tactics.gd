extends RefCounted

const Game := preload("res://src/simulation/match.gd")
const Config := preload("res://src/simulation/config.gd")
const Footwork := preload("res://src/simulation/footwork.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const DT := 1.0 / 120.0
const OWN := Vector3(0, 0, -3.4)
const DRIVE := Vector3(0, 1.72, -3.4)


func run(check: Callable, _root: Window) -> bool:
	var c := Config.new()
	var players: Array[Footwork] = []
	for id in 4:
		var side := 1.0 if id % 2 == 0 else -1.0
		var feet := Footwork.new(c, side, c.cpu_speed)
		feet.reset(Vector3(-1.5 if id < 2 else 1.5, 0, side * 3.4))
		players.append(feet)
	_jumps(check)
	_levels(check, c, players)
	_choices(check, c, players)
	return true


func _levels(check: Callable, c: Config, players: Array[Footwork]) -> void:
	var last_short := 0
	var last_cuts := 0
	for level in 3:
		var ai := Tactics.new(c, 17, level)
		ai.configure_doubles(players, 1)
		var short := 0
		var cuts := 0
		var premature := false
		for shot in 160:
			ai.reset_point()
			short += int(ai.choose_serve() == &"short")
			for tick in 48:
				ai.observe(DT, true, DRIVE, Vector3(0, 1, -9), OWN, players[0].position)
				if ai.wants_swing:
					cuts += 1
					premature = premature or tick * DT < 0.9 * c.cpu_reaction[level]
					break
		check.call(
			short > maxi(last_short, 80) and short < 160,
			"Level %d prefers short serves with some high variation" % level
		)
		check.call(
			cuts > last_cuts and not premature,
			"Level %d intercepts more rising drives after reacting" % level
		)
		last_short = short
		last_cuts = cuts


func _choices(check: Callable, c: Config, players: Array[Footwork]) -> void:
	c.cpu_reaction = Vector3.ZERO
	c.cpu_read_error = Vector3.ZERO
	c.cpu_aim_error = Vector3.ZERO
	c.doubles_awareness = Vector3.ONE
	c.doubles_shot_bias = Vector4(0, 0, 0, 1)
	var ai := Tactics.new(c, 71)
	ai.configure_doubles(players, 1)
	ai.observe(DT, true, DRIVE, Vector3(0, 8, -5), OWN, players[0].position)
	check.call(not ai.wants_swing, "Leave a climbing lift for the rear player")
	ai.observe(DT, true, DRIVE, Vector3(0, 1, -9), OWN, players[0].position)
	check.call(
		ai.action == &"drive" and is_zero_approx(ai.aim),
		"Drive into the gap between wide defenders"
	)
	players[2].recovery = 0.85
	ai.reset_point()
	ai.observe(DT, true, DRIVE, Vector3.DOWN, OWN, players[0].position)
	check.call(
		is_equal_approx(ai.aim * c.doubles_aim_width, 1.5), "Jam the recovering second defender"
	)
	players[2].recovery = 0.0
	players[2].position.x = -0.5
	ai.reset_point()
	ai.observe(DT, true, DRIVE, Vector3.DOWN, OWN, players[0].position)
	check.call(ai.aim > 0.7, "Exploit the uncovered right wing")
	players[2].position.x = 1.5
	var balanced := Config.new()
	balanced.cpu_reaction = Vector3.ZERO
	var drops := Vector2i.ZERO
	for line in 2:
		players[0].position.z = 1.0 if line == 0 else 5.6
		players[2].position.z = 5.6
		var attacker := Tactics.new(balanced, 71)
		attacker.configure_doubles(players, 1)
		for attempt in 100:
			attacker.reset_point()
			attacker.observe(DT, true, DRIVE, Vector3.DOWN, OWN, players[0].position)
			drops[line] += int(attacker.action == &"drop")
	check.call(drops.y > drops.x, "Drop more often in front of two retreating defenders")


func _jumps(check: Callable) -> void:
	for id in [1, 2, 3]:
		var config := Game.DEFAULTS.duplicate() as Config
		config.cpu_jump_chance = Vector3.ONE
		var game := Game.new(11, config, 0, 1, 0, Game.Kind.DOUBLES)
		game.bird = Vector3(0, 2.5, -5 if id == 2 else 5)
		game.hit(1 - id % 2, 1.5 if id == 3 else -1.5, 5.2, 2.05)
		var partner_jumped := false
		for tick in 260:
			game.step(DT, Vector2.ZERO, 0, &"")
			partner_jumped = partner_jumped or game.lineup.players[id ^ 2].airborne()
			if game.strokes == 2:
				break
		check.call(
			game.hitter == id and game.incoming_stroke() == &"jump_smash" and not partner_jumped,
			"Only the assigned doubles AI jumps for the lift, seat %d" % id
		)
