extends RefCounted

const Match := preload("res://src/simulation/match.gd")
const Shots := preload("res://src/simulation/shots.gd")
const Movement := preload("res://src/simulation/movement.gd")
const DT := 1.0 / 120.0


func run(check: Callable, _root: Window) -> bool:
	_net_kills(check)
	_midcourt(check)
	_placement(check)
	_cpu_errors(check)
	var game := Match.new()
	var c := game.config
	var high := game.human + Vector3.UP * 2.5
	var low := Vector3(0, 0.8, 1.2)
	var feet := game.human_feet
	check.call(Shots.classify(&"clear", low, 0, c) == &"lift", "Low clear becomes a lift")
	check.call(Shots.classify(&"drop", low, 0, c) == &"net", "Low short touch becomes a net shot")
	check.call(
		Shots.classify(&"smash", Vector3(1, 2.2, 1), 0, c) == &"kill",
		"High shot near net becomes a kill"
	)
	var stationary := Shots.resolve(&"clear", 0.0, high, feet, c)
	feet.velocity = Vector3.RIGHT * c.human_speed
	var rushed := Shots.resolve(&"clear", 0.0, high, feet, c)
	check.call(
		(
			stationary.quality == 1
			and rushed.quality < stationary.quality
			and rushed.target_x > 0.0
			and rushed.path.x < stationary.path.x
		),
		"Momentum drags a running clear right and short"
	)
	feet.velocity = Vector3.ZERO
	var wide := Shots.resolve(&"clear", 0, high + Vector3.LEFT * c.reach, feet, c)
	check.call(wide.backhand and wide.quality < stationary.quality, "Wide return uses backhand")
	var late := Shots.resolve(&"smash", 0, Vector3(0, 2, 4.1), feet, c)
	check.call(late.quality < stationary.quality, "A low smash loses power")
	var sample := Vector2(0.45, 0)
	var fresh := Shots.resolve(&"clear", c.aim_width, high, feet, c, 0, 0, &"", sample)
	feet.energy = 0
	var line := Shots.resolve(&"clear", c.aim_width, high, feet, c, 0, 0, &"", sample)
	var safe := Shots.resolve(&"clear", 0, high, feet, c, 0, 0, &"", sample)
	check.call(
		(
			fresh.target_x < c.half_width
			and line.target_x > c.half_width
			and absf(safe.target_x) < c.half_width
		),
		"Exhaustion can push a line clear wide while a central clear stays in"
	)
	var tired := Shots.resolve(&"clear", 0, high, feet, c)
	check.call(
		tired.quality < stationary.quality and not feet.jump(), "Fatigue affects control and jump"
	)

	for action: StringName in [&"drive", &"slice"]:
		game.restart()
		game.receiver = Match.HUMAN
		game.waiting = false
		game.bird = game.human + Vector3.UP * 0.18
		game.step(DT, Vector2.ZERO, 0.0, action)
		check.call(game.receiver == Match.HUMAN, "%s cannot rescue below racket reach" % action)
		game.bird = high
		game.step(DT, Vector2.ZERO, 0.0, action)
		check.call(
			game.receiver == Match.CPU and feet.stroke == action, "%s executes at height" % action
		)
		for i in 150:
			game.step(DT, Vector2.ZERO, 0.0, &"")
			if game.bird.z < 0.0 or game.waiting:
				break
		check.call(game.bird.z < 0.0 and not game.waiting, "%s can clear the tape" % action)
	_automatic(check, game)
	_jump_bonus(check)
	return _jump(check, game)


func _automatic(check: Callable, game: Match) -> void:
	game.restart()
	var c := game.config
	var feet := game.human_feet
	var high := feet.position + Vector3.UP * 2.5
	var shoulder := feet.position + Vector3.UP * 1.7
	check.call(Shots.resolve(&"hit", 0, high, feet, c).kind == &"smash", "Set overhead Hit attacks")
	check.call(
		Shots.resolve(&"hit", 0, shoulder, feet, c).kind == &"drive", "Set shoulder Hit drives"
	)
	check.call(
		Shots.resolve(&"hit", 0, shoulder + Vector3.LEFT * c.reach, feet, c).kind == &"clear",
		"Stretching forces a defensive clear"
	)
	feet.velocity = Vector3.RIGHT * c.human_speed
	var running := Shots.resolve(&"hit", 0, high, feet, c)
	check.call(
		running.kind == &"clear" and running.path.x < c.clear.x,
		"A running Hit falls short of a clean clear"
	)
	check.call(
		Shots.resolve(&"smash", 0, high, feet, c).kind == &"smash",
		"Manual smash overrides automatic defense"
	)
	feet.velocity = Vector3.ZERO
	feet.energy = 0
	check.call(Shots.resolve(&"hit", 0, high, feet, c).kind == &"clear", "Fatigue limits attack")
	feet.energy = 1
	feet.recovery = 1
	check.call(Shots.resolve(&"hit", 0, high, feet, c).kind == &"clear", "Recovery limits attack")
	feet.reset(Vector3(0, 0, 1))
	var touch := feet.position + Vector3.UP * 1.2
	check.call(Shots.resolve(&"hit", 0, touch, feet, c).kind == &"net", "Balanced forecourt touch")
	check.call(
		Shots.resolve(&"hit", 0, touch + Vector3.UP, feet, c).kind == &"kill", "High forecourt kill"
	)
	var standing := Shots.resolve(&"hit", 0, touch, feet, c)
	feet.velocity = Vector3.FORWARD * c.human_speed
	var running_touch := Shots.resolve(&"hit", 0, touch, feet, c)
	check.call(
		(
			running_touch.kind == &"net"
			and running_touch.quality < standing.quality
			and running_touch.path.x > standing.path.x
		),
		"A controlled run plays a looser net shot"
	)
	feet.velocity = Vector3.RIGHT * c.human_speed
	check.call(
		Shots.resolve(&"hit", 0, touch, feet, c).kind == &"lift", "A sideways scramble still lifts"
	)
	feet.velocity = Vector3.FORWARD * c.human_speed
	game.bird = Vector3(0, c.min_contact, c.net_standoff)
	var lift := Shots.resolve(&"hit", c.aim_width, game.bird, feet, c)
	check.call(lift.kind == &"lift" and lift.path.x < c.lift.x, "Tight late lift sacrifices depth")
	game.hit(Match.HUMAN, lift.target_x, lift.path.x, lift.path.y, lift.kind)
	for i in 120:
		game.step(DT, Vector2.ZERO, 0, &"")
		if game.bird.z < 0.0 or game.waiting:
			break
	check.call(
		game.bird.z < 0 and not game.clipped_tape and not game.waiting,
		"Low late lift clears the tape"
	)


func _midcourt(check: Callable) -> void:
	for side: float in [1, -1]:
		var game := Match.new()
		game.cpu_enabled = false
		game.waiting = false
		game.receiver = Match.HUMAN
		game.human = Vector3(0, 0, 3.8)
		game.bird = Vector3(side * 0.15, 2.20, 2.8)
		game.velocity = Vector3(0, -1, 3)
		var feet := game.human_feet
		var c := game.config
		var point := game.bird * Vector3(1, 1, side)
		var body := game.human * Vector3(1, 1, side)
		check.call(
			(
				Shots.automatic(
					point - Vector3.UP * 0.06, point.slide(Vector3.UP), Vector3.ZERO, 0, 1, 0, c
				)
				== &"drive"
			),
			"Drive instead of smashing a marginal reply into the tape"
		)
		check.call(
			Shots.automatic(point, body, Vector3.ZERO, 0, 1, 0, c, &"block") == &"smash",
			"Put away a floated block from either end"
		)
		check.call(
			Shots.automatic(point, body, Vector3.ZERO, 0, 1, 0.5, c) == &"clear",
			"Recovery prevents the follow-up smash"
		)
		check.call(
			Shots.resolve(&"hit", 0, game.bird - Vector3.UP, feet, c).kind == &"lift",
			"Low replies still need lift"
		)
		game.step(DT, Vector2.ZERO, 0, &"hit")
		check.call(feet.stroke == &"smash" and game.velocity.y < 0, "Midcourt Hit attacks downward")
		for tick in 120:
			game.step(DT, Vector2.ZERO, 0, &"")
			if game.waiting:
				break
		check.call(
			game.score == [1, 0] and not game.clipped_tape,
			"Unopposed midcourt putaway clears the tape and lands in"
		)


func _net_kills(check: Callable) -> void:
	var game := Match.new()
	var c := game.config
	var feet := game.human_feet
	feet.reset(Vector3(0, 0, 0.8))
	var point := Vector3(0, 1.90, c.kill_depth)
	var high := Vector3(0, 2.2, 0.35)
	var kill := Shots.profile(&"kill", 0, high, c)
	var smash := Shots.profile(&"smash", 0, high, c)
	check.call(kill.x < smash.x and kill.y < smash.y, "A wrist kill lands shorter and sooner")
	for side: float in [1, -1]:
		feet.reset(Vector3(0, 0, side * 0.8))
		point.z = side * c.kill_depth
		check.call(
			Shots.resolve(&"hit", 0, point, feet, c).kind == &"kill",
			"Hit takes a loose net reply on either side"
		)
		check.call(
			Shots.resolve(&"drop", 0, point, feet, c).kind == &"net", "Manual touch stays soft"
		)
	# The shuttle rises into reach only after leaving the low kill zone.
	feet.reset(Vector3(0, 0, 0.8))
	feet.human_controlled = false
	feet.preview(Vector2.ZERO, DT)
	var start := Vector3(0, 1.66, 0.59)
	var end := Vector3(0, 1.72, 0.63)
	check.call(
		Movement.racket_fraction(feet, start, end, DT, &"smash", c) < 0,
		"Check kill depth at contact, not tick start"
	)
	for contact: Vector3 in [
		Vector3(0, 1.90, 0.60),
		Vector3(0, 1.71, 0.45),
		Vector3(0, 1.69, 0.45),
		Vector3(0, 1.90, 0.61)
	]:
		game = Match.new()
		game.cpu_enabled = false
		game.human_feet.reset(Vector3(0, 0, 0.8))
		game.bird = contact
		game.waiting = false
		game.receiver = Match.HUMAN
		game.velocity = Vector3(0, -1, 2)
		game.step(DT, Vector2.ZERO, 0, &"smash")
		if contact.y < 1.70 or contact.z > 0.601:
			check.call(
				(
					game.strokes == 1
					and game.human_feet.stroke != &"kill"
					and game.human_feet.quality <= 0.6
				),
				"An unavailable kill becomes a pressured return"
			)
			continue
		check.call(
			game.human_feet.stroke == &"kill" and game.velocity.y < 0, "Manual kill leaves downward"
		)
		for tick in 100:
			if game.waiting:
				break
			game.step(DT, Vector2.ZERO, 0, &"")
		check.call(
			game.score == ([1, 0] if contact.y > 1.8 else [0, 1]),
			"Early kill clears the tape and late kill hits the net"
		)


# Compare identical clean contacts at different points in a real jump.
func _jump_return(ticks: int, action: StringName, side := 0) -> Match:
	var game := Match.new()
	game.cpu_enabled = false
	var feet := game.lineup.players[side]
	feet.reset(Vector3(0, 0, 4.1 if side == 0 else -4.1))
	feet.jump()
	for tick in ticks:
		feet.preview(Vector2.ZERO, DT)
		feet.commit()
	game.bird = feet.position + Vector3.UP * 2.95
	feet.prepare(action, 0, game.bird, Vector2.ZERO)
	game._return_shot(side)
	return game


func _jump_bonus(check: Callable) -> void:
	var early := _jump_return(18, &"smash")
	var rising := _jump_return(25, &"smash")
	var peak := _jump_return(36, &"smash")
	var falling := _jump_return(48, &"smash")
	var late := _jump_return(54, &"smash")
	var auto := _jump_return(36, &"hit")
	var far := _jump_return(36, &"hit", 1)
	check.call(
		(
			early.launch_speed < rising.launch_speed
			and rising.launch_speed < peak.launch_speed
			and peak.launch_speed > falling.launch_speed
			and falling.launch_speed > late.launch_speed
			and is_equal_approx(early.launch_speed, late.launch_speed)
		),
		"Jump smash power rises and falls with timing around the apex"
	)
	check.call(
		(
			absf(peak.launch_speed / early.launch_speed - 1.16) < 0.001
			and peak.velocity.normalized().y < early.velocity.normalized().y
			and peak.launch_speed <= peak.config.max_launch_speed * 1.16 + 0.001
		),
		"Clean peak contact is faster and steeper within the jump speed limit"
	)
	check.call(
		(
			peak.velocity == auto.velocity
			and auto.velocity.is_equal_approx(far.velocity.bounce(Vector3.BACK))
		),
		"Hit and manual jump smashes match on either side of the net"
	)
	for game: Match in [early, peak]:
		for tick in 120:
			game.step(DT, Vector2.ZERO, 0.0, &"")
			if game.waiting:
				break
		check.call(
			game.score == [1, 0] and not game.clipped_tape, "Jump smash clears the net and lands in"
		)
	check.call(
		peak.point_contact.z > early.point_contact.z + 0.4, "Peak smash lands closer to the net"
	)


func _jump(check: Callable, game: Match) -> bool:
	game.restart()
	game.waiting = false
	game.receiver = Match.HUMAN
	game.bird = game.human + Vector3.UP * 3.35
	game.velocity = Vector3.UP * 0.2
	var feet := game.human_feet
	feet.jump()
	game.step(DT, Vector2.ZERO, 0, &"")
	check.call(feet.airborne() and not feet.jump(), "One jump per take-off")
	for tick in 35:
		game.step(DT, Vector2.RIGHT, 0, &"")
	check.call(
		absf(feet.jump_height - game.config.jump_height) < 0.001, "Jump follows a gravity-based arc"
	)
	check.call(absf(game.human.x - game.config.service_stance) < 0.0001, "Cannot steer in midair")
	check.call(
		game.bird.y > game.config.max_contact and game.reachable(game.human),
		"Jump opens a higher contact window"
	)
	check.call(
		Shots.resolve(&"hit", 0, game.bird, feet, game.config).kind == &"jump_smash",
		"A balanced jump opens the automatic jump smash"
	)
	game.step(DT, Vector2.ZERO, -1.0, &"smash")
	check.call(
		feet.stroke == &"jump_smash" and game.receiver == Match.CPU,
		"High interception produces a jump smash"
	)
	for i in 37:
		game.step(DT, Vector2.ZERO, 0, &"")
	check.call(
		not feet.airborne() and feet.jump_height == 0 and feet.recovery > 0.0,
		"Landing requires a recovery step"
	)
	return true


func _placement(check: Callable) -> void:
	var game := Match.new(234)
	var feet := game.human_feet
	var c := game.config
	var first := game.placement_sample(0)
	game.restart()
	check.call(
		first == game.placement_sample(0) and first != game.placement_sample(1),
		"Restart repeats independent placement samples"
	)
	var point := game.human + Vector3(0, 2.4, 0)
	var clean := Shots.resolve(&"clear", 0, point, feet, c, 0, 0, &"", Vector2.ONE)
	check.call(clean.target_x == 0 and clean.path == c.clear, "Clean contact has no scatter")
	feet.energy = 0.0
	feet.velocity = Vector3.RIGHT * 6
	point.x += 1.25
	var wide := Shots.resolve(&"clear", c.aim_width, point, feet, c, 1, 0, &"", Vector2.ONE)
	check.call(
		wide.target_x > c.half_width and wide.path.x > c.half_length,
		"Poor contact can miss wide and long"
	)
	var inside := Shots.resolve(&"clear", c.aim_width, point, feet, c, 1, 0, &"", -Vector2.ONE)
	check.call(
		inside.target_x < wide.target_x and inside.path.x < wide.path.x, "Errors vary on both axes"
	)

	# Isolate scatter from the existing drift by comparing with nominal aim.
	feet.velocity = Vector3.FORWARD * 5
	point.x = feet.position.x
	var center := Shots.resolve(&"drive", 0, point, feet, c, 0, 0, &"", Vector2.ONE)
	var edge := Shots.resolve(&"drive", c.aim_width, point, feet, c, 0, 0, &"", Vector2.ONE)
	check.call(
		center.target_x < edge.target_x - c.aim_width and center.path.x < c.half_length,
		"Center aim protects the baseline and sidelines"
	)
	feet.pickup = true
	var rescue := Shots.resolve(&"drive", 0, point, feet, c, 0, 0, &"", Vector2.ONE)
	check.call(rescue.target_x < center.target_x, "Assisted pickup reduces scatter")
	var easy := Match.new(11, null, Match.Board.Format.CLASSIC, 0)
	var hard := Match.new(11, null, Match.Board.Format.CLASSIC, 2)
	check.call(
		(
			easy.placement_sample(1).length() > hard.placement_sample(1).length()
			and hard.placement_sample(1) != Vector2.ZERO
		),
		"Hard CPU reduces but retains errors"
	)
	check.call(
		easy.placement_sample(0) == hard.placement_sample(0),
		"Opponent difficulty never changes human precision"
	)


func _cpu_clear(seed_value: int, level: int, feed := false) -> Match:
	var game := Match.new(seed_value, null, Match.Board.Format.QUICK, level)
	game.board.rally_practice = feed
	game.cpu = Vector3(0, 0, -4)
	game.bird = game.cpu + Vector3.UP * 2.4
	game.cpu_feet.prepare(&"clear", 0, game.bird, Vector2.ZERO)
	game._return_shot(1)
	return game


func _cpu_errors(check: Callable) -> void:
	var misses := PackedInt32Array([0, 0, 0])
	var reference := _cpu_clear(11, 1, true).launch_speed
	for seed_value in 128:
		for level in 3:
			var game := _cpu_clear(seed_value, level)
			if game.launch_speed < reference:
				misses[level] += 1
	check.call(
		misses[0] > misses[1] and misses[1] > misses[2] and misses[0] < 40,
		"Off-centre CPU clears lose speed more often at lower levels %s" % [misses]
	)
	var normal := _cpu_clear(11, 1)
	check.call(
		normal.cpu_feet.quality == 1.0 and normal.velocity == _cpu_clear(11, 1).velocity,
		"Clean CPU placement repeats with the match seed"
	)
	check.call(
		_cpu_clear(11, 0, true).velocity == _cpu_clear(42, 2, true).velocity,
		"Clean practice feeds stay consistent"
	)
