extends RefCounted

const Human := preload("res://src/controllers/human.gd")
const Config := preload("res://src/simulation/config.gd")
const Footwork := preload("res://src/simulation/footwork.gd")
const Match := preload("res://src/simulation/match.gd")
const Command := preload("res://src/simulation/player_command.gd")
const DT := 1.0 / 120.0
const ORIGIN := Vector3(0, 0, 4.1)


func run(check: Callable, _root: Window) -> bool:
	_dives(check)
	_retreat(check)
	_stamina(check)
	_tired_pace(check)
	_analog(check)
	_fine(check)
	_sprint_chase(check)
	var config := Config.new()
	var feet := Footwork.new(config, 1, config.human_speed)
	feet.reset(ORIGIN)
	var endpoint := feet.preview(Vector2.RIGHT, DT)
	check.call(
		feet.position == ORIGIN and feet.velocity == Vector3.ZERO,
		"Preview cannot move the athlete before collision resolution"
	)
	feet.commit(0.5)
	check.call(
		(
			feet.position == ORIGIN.lerp(endpoint, 0.5)
			and is_equal_approx(feet.velocity.x, config.acceleration * DT * 0.5)
		),
		"Early hit commits only consumed movement"
	)
	_run(feet, Vector2.RIGHT, 24)
	check.call(
		is_equal_approx(feet.velocity.x, config.human_speed), "Acceleration reaches run speed"
	)
	var release := feet.position
	_run(feet, Vector2.ZERO, 1)
	check.call(
		feet.velocity.x > 0 and feet.velocity.x < config.human_speed, "Release brakes gradually"
	)
	_run(feet, Vector2.ZERO, 20)
	check.call(
		(
			feet.velocity == Vector3.ZERO
			and feet.position.x > release.x
			and feet.position.x - release.x < 0.40
		),
		"Braking stops in a bounded distance"
	)
	_run(feet, Vector2.LEFT, 25)
	_run(feet, Vector2.RIGHT, 1)
	check.call(feet.velocity.x < 0.0, "Reversing cannot instantly switch momentum")
	feet.reset(ORIGIN)
	_run(feet, Vector2(1, -1), 30, true)
	check.call(
		is_equal_approx(feet.velocity.length(), config.human_speed * config.sprint_ratio),
		"Diagonal sprint cannot stack axis speeds"
	)
	_run(feet, Vector2(1, -1), 150, true)
	check.call(
		feet.position.is_equal_approx(Vector3(3.4, 0, 0.4)) and feet.velocity == Vector3.ZERO,
		"Front corner cancels outward velocity"
	)
	var rival := Footwork.new(config, -1, config.human_speed)
	feet.reset(ORIGIN)
	rival.reset(-ORIGIN)
	for i in 90:
		_run(feet, Vector2(0.6, 0.8), 1)
		_run(rival, Vector2(-0.6, -0.8), 1)
	check.call(
		feet.position.is_equal_approx(-rival.position), "Mirrored backpedal and back boundary"
	)
	return _lunges(check) and _swing_endpoints(check) and _corners(check) and _recovery(check)


func _retreat(check: Callable) -> void:
	var config: Config = preload("res://data/match.tres")
	for side: float in [-1.0, 1.0]:
		var feet := Footwork.new(config, side, config.human_speed)
		var start := Vector3(0, 0, 3.0 * side)
		feet.reset(start)
		_run(feet, Vector2(0, side), 66, true)
		check.call(
			feet.position.distance_to(start) < 3.0, "A three-metre retreat takes over 550 ms"
		)
		_run(feet, Vector2(0, side), 12, true)
		check.call(
			feet.position.distance_to(start) >= 3.0, "A deep clear remains reachable by 650 ms"
		)
		var back := feet.velocity.length()
		feet.reset(start)
		_run(feet, Vector2(1, side), 30, true)
		var diagonal := feet.velocity.length()
		feet.reset(start)
		_run(feet, Vector2.RIGHT, 30, true)
		check.call(
			back < diagonal and diagonal < feet.velocity.length(),
			"Rear diagonals retain lateral pace"
		)


func _run(feet: Footwork, direction: Vector2, ticks: int, sprint := false) -> void:
	for i in ticks:
		feet.preview(direction, DT, sprint)
		feet.commit()


func _lunges(check: Callable) -> bool:
	var game := Match.new()
	game.waiting = false
	game.receiver = Match.HUMAN
	game.human = ORIGIN
	game.bird = ORIGIN + Vector3(1.72, 1.15, 0)
	var feet := game.human_feet
	check.call(not feet.start_lunge(game.bird, Vector2.LEFT), "Lunge requires committed direction")
	check.call(not feet.start_lunge(game.bird + Vector3.UP, Vector2.RIGHT), "No high-ball lunge")
	check.call(
		not feet.start_lunge(game.bird + Vector3.RIGHT, Vector2.RIGHT), "No unreachable lunge"
	)
	game.step(DT, Vector2.RIGHT, 1, &"clear")
	check.call(
		feet.lunging() and game.receiver == Match.HUMAN and game.human.x < 0.01,
		"A lunge starts without teleporting or extending the racket"
	)
	for i in 22:
		game.step(DT, Vector2.LEFT, -1.0, &"")
		if game.receiver == Match.CPU:
			break
	check.call(
		game.receiver == Match.CPU and game.velocity.x < 0.0 and feet.stroke == &"lift",
		"A right lunge stays committed while the player aims left"
	)
	check.call(
		feet.recovery > 0.9 and feet.lunge.x > 0.9 and not feet.lunging(),
		"Stretch transitions to recovery on actual contact"
	)
	check.call(
		not feet.start_lunge(feet.position + Vector3(1.6, 1, 0), Vector2.RIGHT),
		"Recovery prevents a chained lunge"
	)
	for i in 40:
		game.step(DT, Vector2.ZERO, 0, &"")
	check.call(
		feet.recovery == 0.0 and feet.lunge.is_zero_approx(), "Recovery restores ready stance"
	)
	game.restart()
	check.call(
		(
			feet.velocity == Vector3.ZERO
			and feet.stroke == &""
			and feet.position == ORIGIN + Vector3.RIGHT * game.config.service_stance
		),
		"Restart clears motion and stroke history"
	)

	game.waiting = false
	game.receiver = Match.HUMAN
	game.human = ORIGIN
	game.bird = ORIGIN + Vector3(1.9, 1.25, 0)
	game.velocity = Vector3.RIGHT * 10
	game.step(DT, Vector2.RIGHT, 0, &"drop")
	for i in 22:
		game.step(DT, Vector2.ZERO, 0, &"")
	check.call(
		game.receiver == Match.HUMAN and feet.recovery > 0 and not feet.lunging(),
		"Missed lunge costs recovery and cannot create a hit"
	)
	return true


func _swing_endpoints(check: Callable) -> bool:
	# A wide high serve enters Player 2's reach inside the last lunge tick,
	# after the 160 ms window has expired. No second stroke may launch.
	var game := Match.new(11, null, Match.Board.Format.QUICK, 1, 0, Match.Kind.VERSUS)
	var idle := Command.new()
	game.step_pair(game.config.service_windup.x + DT, Command.new(Vector2.ZERO, -1, &"serve"), idle)
	game.step_pair(6 * DT, idle, Command.new(Vector2.LEFT))
	game.step_pair(183 * DT, idle, idle)
	var drop := Command.new(Vector2(-1, -1), 1, &"drop")
	game.step_pair(19 * DT, idle, drop)
	check.call(
		game.cpu_feet.lunging() and game.cpu_feet.swing == &"drop",
		"Lunge keeps the pressed drop until its last partial interval"
	)
	game.step_pair(DT, idle, Command.new(drop.movement))
	check.call(
		(
			game.strokes == 1
			and game.hitter == 0
			and game.cpu_feet.recovery > 0
			and game.cpu_feet.swing == &""
		),
		"A contact past the lunge deadline cannot launch a shot"
	)

	# Use exact metre offsets to put first contact at the inclusive endpoint.
	var config := Config.new()
	config.reach = 1.0
	config.swing_window = DT
	game = Match.new(11, config)
	game.human = ORIGIN
	var start := ORIGIN + Vector3(1.25, 1, 0)
	var end := ORIGIN + Vector3(1, 1, 0)
	game.human_feet.prepare(&"drop", -1, start, Vector2.ZERO)
	var fraction := game.lineup.preview(DT, 0, start, end)
	check.call(fraction == 1 and game.lineup.striker == 0, "Exact endpoint contact is legal")
	if fraction < 0:
		return false
	game.lineup.commit(fraction)
	check.call(
		game.human_feet.swing == &"drop" and game.human_feet.swing_aim == -1,
		"Committing an endpoint contact preserves the shot for resolution"
	)

	# The first racket to reach the shuttle has already expired, but
	# the partner's later contact is still legal in the same preview.
	game = Match.new(11, config, Match.Board.Format.QUICK, 1, 0, Match.Kind.DOUBLES)
	var partner := game.lineup.players[2]
	game.human = ORIGIN + Vector3.RIGHT * 1.25
	partner.position = ORIGIN + Vector3.RIGHT * 2.0
	game.human_feet.prepare(&"clear", 0, start, Vector2.ZERO)
	game.human_feet.preview(Vector2.ZERO, 0.9 * DT)
	game.human_feet.commit()
	partner.prepare(&"drop", 0, start, Vector2.ZERO)
	fraction = game.lineup.preview(DT, 0, ORIGIN + Vector3.UP, start)
	check.call(
		is_equal_approx(fraction, 0.8) and game.lineup.striker == 2,
		"Expired swings cannot steal a partner's live contact"
	)
	return true


func _corners(check: Callable) -> bool:
	var game := Match.new(11, null, Match.Board.Format.QUICK, 1, 0, Match.Kind.DOUBLES)
	game.cpu_enabled = false
	for wing: float in [-1.0, 1.0]:
		game.restart()
		game.hit(1, 0, 5, 1.9)
		# One athlete runs along the sideline and one along the net. Each
		# can move away only along the axis that the other cannot use.
		var limit := game.config.doubles_half_width + game.config.side_runoff
		var front := game.config.net_standoff
		var ally := game.lineup.players[2]
		game.human = Vector3(wing * limit, 0, front + 0.46)
		game.human_feet.velocity = Vector3.FORWARD * game.config.human_speed
		ally.position = Vector3(wing * (limit - 0.46), 0, front)
		ally.velocity = Vector3.RIGHT * wing * game.config.cpu_speed
		game.step(DT, Vector2.UP, 0, &"")
		check.call(
			(
				game.human.distance_to(ally.position) >= game.config.teammate_spacing - 0.00001
				and absf(game.human.x) <= limit + 0.00001
				and ally.position.z >= front - 0.00001
			),
			"Perpendicular walls preserve both teammate spacing and court limits"
		)
	# A glancing pass starts and ends outside the required spacing. A
	# racket contact halfway through commits only its closest approach.
	game = Match.new(11, null, Match.Board.Format.QUICK, 1, 0, Match.Kind.DOUBLES)
	var ally := game.lineup.players[2]
	game.human = ORIGIN + Vector3(0.3246, 0, 0.02)
	ally.position = ORIGIN - Vector3(0.3246, 0, 0.02)
	game.human_feet.velocity = Vector3.FORWARD * 5
	ally.velocity = Vector3.BACK * 5
	var start := ORIGIN + Vector3(0.3246, 2.67, 0)
	game.human_feet.prepare(&"clear", 0, start, Vector2.ZERO)
	var fraction := game.lineup.preview(DT, 0, start, start + Vector3.DOWN * 0.04)
	if fraction < 0:
		return false
	game.lineup.commit(fraction)
	check.call(
		(
			absf(fraction - 0.5) < 0.001
			and game.human.distance_to(ally.position) >= game.config.teammate_spacing - 0.00001
		),
		"Partners remain separated at a mid-step contact"
	)
	return true


func _recovery(check: Callable) -> bool:
	var slow := Match.new()
	var fast := Match.new()
	for game: Match in [slow, fast]:
		game.waiting = false
		game.receiver = Match.HUMAN
		# An incoming shot enters reach after the first 1/120 s interval.
		game.bird = game.human + Vector3(0, 2.0, -1.41)
		game.velocity = Vector3.BACK * 5.0
	slow.step(2 * DT, Vector2.ZERO, 0, &"clear")
	fast.step(DT, Vector2.ZERO, 0, &"clear")
	fast.step(DT, Vector2.ZERO, 0, &"")
	check.call(
		slow.receiver == fast.receiver and slow.receiver == Match.CPU and slow.bird == fast.bird,
		"Button window is independent of the caller rate"
	)
	fast.receiver = Match.HUMAN
	fast.human_feet.strike(&"clear", fast.bird)
	fast.step(DT, Vector2.ZERO, 0, &"drop")
	check.call(
		fast.receiver == Match.HUMAN and fast.human_feet.stroke == &"clear",
		"No second stroke during follow-through"
	)
	return true


func _tired_pace(check: Callable) -> void:
	var game := Match.new()
	for feet: Footwork in [game.human_feet, game.cpu_feet]:
		var side := 1.0 if feet == game.human_feet else -1.0
		for sprint in [false, true]:
			var previous := INF
			for reserve: float in [1.0, 0.5, 0.2, 0.0]:
				feet.reset(Vector3(0, 0, 2.0 * side))
				feet.energy = reserve
				_run(feet, Vector2(0, side), 48, sprint)
				var speed := feet.velocity.length()
				check.call(
					speed > 0 and speed < previous, "Lower stamina slows both sides on retreat"
				)
				previous = speed
		_run(feet, Vector2.ZERO, 240)
		check.call(
			feet.run_speed > feet.top_speed * game.config.exhausted_pace, "Rest restores pace"
		)


func _stamina(check: Callable) -> void:
	var config := Match.DEFAULTS.duplicate() as Config
	var feet := Footwork.new(config, 1, config.human_speed)
	feet.reset(ORIGIN)
	_run(feet, Vector2.RIGHT, 45)
	check.call(
		feet.energy < 1.0 and feet.exertion > 0, "Sustained running costs energy without a sprint"
	)
	var reserve := feet.energy
	_run(feet, Vector2.ZERO, 48)
	check.call(feet.energy > reserve and feet.energy <= 1.0, "Resting restores energy gradually")
	feet.reset(ORIGIN)
	feet.strike(&"drive", ORIGIN + Vector3.UP)
	check.call(is_equal_approx(feet.energy, 1.0 - config.drive_cost), "Drive pays once at contact")
	_run(feet, Vector2.ZERO, 4)
	var fresh := feet.recovery
	feet.reset(ORIGIN)
	feet.energy = 0.01
	feet.strike(&"drive", ORIGIN + Vector3.UP)
	check.call(feet.energy == 0.0, "Attack cannot spend below zero")
	_run(feet, Vector2.ZERO, 4)
	check.call(feet.recovery > fresh, "Fatigue prolongs recovery for the same contact")


func _analog(check: Callable) -> void:
	var game := Match.new()
	var feet := game.human_feet
	var axis := Vector2(0.6, -0.8)
	check.call(Human.stick_movement(Vector2.RIGHT * 0.14) == Vector2.ZERO, "Ignore thumb drift")
	check.call(Human.stick_movement(axis * 2).is_equal_approx(axis), "Clamp outside the stick")
	var move := Human.stick_movement(axis * 0.525)
	check.call(move.is_equal_approx(axis * 0.45), "Retain angle and partial stick strength")
	feet.reset(ORIGIN)
	_run(feet, move, 1)
	check.call(
		is_equal_approx(feet.velocity.length(), game.config.acceleration * DT * 0.45),
		"Gentle analog first step"
	)
	_run(feet, move, 40)
	check.call(is_equal_approx(feet.velocity.length(), feet.run_speed * 0.45), "Gentle analog pace")
	_run(feet, axis, 40)
	check.call(not Human.auto_sprint(feet, axis * 0.88), "Inner stick never requests sprint")
	check.call(Human.auto_sprint(feet, axis * 0.95), "Outer stick requests sprint after run-up")
	_run(feet, axis * 0.95, 10, true)
	check.call(
		(
			feet.velocity.length() > feet.run_speed
			and feet.velocity.length() < feet.run_speed * feet.sprint_limit
		),
		"Outer stick blends sprint speed"
	)
	_run(feet, Vector2.ZERO, 32)
	check.call(feet.velocity.is_zero_approx(), "Release brakes to rest")


func _fine(check: Callable) -> void:
	var game := Match.new()
	var feet := game.human_feet
	feet.reset(ORIGIN)
	var move := Vector2(1, -1)
	feet.preview(move, DT, true, true)
	feet.commit()
	var scale := game.config.fine_speed_ratio
	check.call(
		is_equal_approx(feet.velocity.length(), game.config.acceleration * DT * scale),
		"Fine taps scale the first step"
	)
	for tick in 32:
		feet.preview(move, DT, true, true)
		feet.commit()
	check.call(
		is_equal_approx(feet.velocity.length(), feet.top_speed * scale),
		"No diagonal or sprint bonus in fine mode"
	)


func _sprint_chase(check: Callable) -> void:
	var game := Match.new()
	var runner := game.human_feet
	var cpu := game.cpu_feet
	runner.reset(ORIGIN)
	cpu.reset(-ORIGIN)
	_run(runner, Vector2.UP, 12, true)
	_run(cpu, Vector2.DOWN, 12, true)
	check.call(
		is_equal_approx(-runner.velocity.z, 3.84) and is_equal_approx(cpu.velocity.z, 3.2),
		"Sprint improves the first step without accelerating the CPU"
	)
	runner.reset(ORIGIN)
	runner.energy = 0
	_run(runner, Vector2.UP, 12, true)
	check.call(
		is_equal_approx(-runner.velocity.z, 3.2), "Exhaustion removes the sprint acceleration bonus"
	)
	# Same drop, approach and release. Only sprint changes.
	for sprint in [false, true]:
		game = Match.new()
		game.cpu_enabled = false
		game.human = Vector3(0, 0, 4.9)
		game.bird = Vector3(0, 2.5, -5)
		game.hit(1, 0, 1.65, 1.0, &"drop")
		game.step(62 * DT, Vector2.ZERO, 0, &"")
		game.step(34 * DT, Vector2.UP, 0, &"", sprint)
		game.step(DT, Vector2.UP, 0, &"serve", sprint)
		game.step(DT, Vector2.UP, 0, &"release", sprint)
		game.step(0.8, Vector2.ZERO, 0, &"")
		check.call(
			game.strokes == 2 and game.bird.z < 0,
			"A forward tap picks up the drop with sprint = %s" % sprint
		)


func _dives(check: Callable) -> void:
	var game := Match.new()
	game.cpu_enabled = false
	game.human = ORIGIN
	game.bird = Vector3(2.4, 2.65, -4)
	game.hit(1, 2.4, 5.9, 0.48, &"smash")
	game.bird = ORIGIN + Vector3(2.4, 0.95, 0)
	game.velocity = Vector3(0, -2, 1)
	game.step(DT, Vector2.RIGHT, 0, &"hit")
	var feet := game.human_feet
	check.call(feet.diving and is_equal_approx(feet.energy, 0.8), "A wide defensive dive costs 20%")
	for tick in 24:
		game.step(DT, Vector2.LEFT, 0, &"")
	check.call(
		feet.stroke == &"block" and feet.recovery > 0,
		"A diving save blocks despite reversed steering"
	)
	game.restart()
	check.call(not feet.diving and feet.recovery == 0, "Restart clears a dive")
	game.cpu_enabled = true
	game.cpu = -ORIGIN
	game.bird = Vector3(2.4, 2.65, 4)
	game.hit(0, 2.4, 5.9, 0.48, &"smash")
	game.bird = -ORIGIN + Vector3(2.4, 1.09, 0.35)
	game.velocity = Vector3(0, -2, -1)
	for tick in 45:
		game.step(DT, Vector2.ZERO, 0, &"")
	check.call(
		game.cpu_feet.diving and game.cpu_feet.stroke == &"block", "CPU dives for a wide smash"
	)
	feet.reset(ORIGIN)
	var target := ORIGIN + Vector3(2.4, 0.8, 0)
	feet.prepare(&"hit", 0, target, Vector2.RIGHT)
	feet.try_dive(target, Vector3.UP, false)
	check.call(not feet.diving, "Do not dive at a rising shuttle")
	feet.try_dive(target, Vector3.DOWN, false)
	_run(feet, Vector2.LEFT, 60)
	feet.prepare(&"hit", 0, target, Vector2.RIGHT)
	check.call(
		feet.diving and feet.swing == &"" and feet.velocity.is_zero_approx(),
		"Missed dive locks movement and swing"
	)
	_run(feet, Vector2.LEFT, 100)
	check.call(not feet.diving and feet.velocity.x < 0, "Control returns after standing up")
