extends RefCounted

const Strategy := preload("res://src/controllers/singles_strategy.gd")
const Feet := preload("res://src/simulation/footwork.gd")
const CONFIG := preload("res://data/match.tres")
const HIGH := Vector3(0, 2.5, -3.5)
const LOW := Vector3(0, 0.8, -1.2)
const INCOMING := Vector3(0, -2, -7)

var _cpu := Feet.new(CONFIG, -1, CONFIG.cpu_speed)
var _human := Feet.new(CONFIG, 1, CONFIG.human_speed)
var _rng := RandomNumberGenerator.new()


func run(check: Callable, _root: Window) -> bool:
	_rng.seed = 125
	_cpu.reset(HIGH.slide(Vector3.UP))
	_human.reset(Vector3(0, 0, 3.5))
	_shots(check)
	_follow_up(check)
	_serves(check)
	_memory(check)
	_cpu.reset(Vector3(0, 0, -0.8))
	var bot := Strategy.new(CONFIG, 2, _cpu, _human)
	var kills := 0
	for i in 40:
		if bot.choose(Vector3(0, 1.9, -0.4), INCOMING, false, _rng) == &"smash":
			kills += 1
		check.call(
			bot.choose(Vector3(0, 1.9, -0.7), INCOMING, false, _rng) != &"smash",
			"CPU respects the kill zone"
		)
	check.call(kills > 0, "CPU attacks loose replies below overhead height")
	return true


func _shots(check: Callable) -> void:
	var bot := Strategy.new(CONFIG, 2, _cpu, _human)
	_human.position.x = 1.8
	bot.choose(HIGH, INCOMING, false, _rng)
	check.call(bot.aim < 0 and bot.target.x < 0, "Singles finds the uncovered wing")
	_human.position.x = 0.4
	_human.velocity.x = -5
	bot.choose(HIGH, INCOMING, false, _rng)
	check.call(
		bot.aim > 0 and bot.intent == "Reverse direction", "Singles can wrong-foot a moving rival"
	)
	_human.reset(Vector3(0, 0, 3.5))
	_cpu.jump_height = CONFIG.jump_height
	var shot := bot.choose(HIGH + Vector3.UP * CONFIG.jump_height, INCOMING, false, _rng)
	check.call(
		shot == &"smash" and bot.state == "Finishing", "A clean jump converts the short high ball"
	)
	_cpu.jump_height = 0.0
	_human.stroke = &"smash"
	bot.observe(LOW, INCOMING, true)
	check.call(bot.state == "Defending", "Read the opponent's attack")
	shot = bot.choose(LOW, INCOMING, true, _rng)
	check.call(
		shot == &"clear" and bot.state == "Recovering",
		"A stretched low defence buys time with a lift"
	)
	_human.position.z = 1.2
	var push := _count(bot, Strategy.DEEP)
	_human.position.z = 5.8
	var pull := _count(bot, Strategy.SOFT)
	check.call(
		push > 80 and pull > 80, "Move a stranded opponent between the front and back corners"
	)
	_human.reset(Vector3(0, 0, 3.5))
	var attacker := Strategy.new(CONFIG, 2, _cpu, _human, Vector4(1, 1, 8, 3))
	var defender := Strategy.new(CONFIG, 2, _cpu, _human, Vector4(8, 2, 1, 2))
	check.call(
		_count(attacker, Strategy.POWER) > _count(defender, Strategy.POWER) + 40,
		"Style changes the attack rate"
	)


func _count(bot: Strategy, family: Array) -> int:
	var count := 0
	for sample in 200:
		bot.reset_point()
		if bot.choose(HIGH, INCOMING, false, _rng) in family:
			count += 1
	return count


func _follow_up(check: Callable) -> void:
	var bot := Strategy.new(CONFIG, 2, _cpu, _human)
	_human.stroke = &"lift"
	var baseline := _count(bot, Strategy.POWER)
	var attacks := 0
	var tight := Vector3(0, 1.4, -1.4)
	for sample in 200:
		bot.reset_point()
		_cpu.position = tight.slide(Vector3.UP)
		_human.position.z = 5.6
		# Start from a soft net shot, then feed a lift to the same contact.
		for attempt in 10:
			if bot.choose(tight, INCOMING, false, _rng) == &"drop":
				break
		_human.position.z = 3.5
		_cpu.position = HIGH.slide(Vector3.UP)
		if bot.choose(HIGH, INCOMING, false, _rng) in Strategy.POWER:
			attacks += 1
	check.call(attacks > baseline + 15, "Attack a lift after setting up with a net shot")
	_cpu.energy = 0.0
	check.call(_count(bot, Strategy.POWER) < baseline, "Fatigue reduces attacks")
	_cpu.energy = 1.0
	_cpu.jump_height = CONFIG.jump_height
	_human.recovery = 1.0
	bot.choose(HIGH + Vector3.UP * CONFIG.jump_height, INCOMING, false, _rng)
	check.call(bot.intent == "Jam the body" and absf(bot.aim) < 0.1, "Jam a recovering rival")
	_cpu.jump_height = 0.0
	_human.recovery = 0.0


func _serves(check: Callable) -> void:
	var bot := Strategy.new(CONFIG, 2, _cpu, _human)
	var counts := Vector2i.ZERO
	var legal := true
	for side in 2:
		_human.position.z = 2.2 if side == 0 else 5.7
		for sample in 80:
			var sign_x := -1 if sample % 2 == 0 else 1
			if bot.serve(sign_x, _rng) == &"short":
				counts[side] += 1
			legal = legal and bot.target.x * sign_x > 0 and absf(bot.aim) < 1.0
	check.call(
		legal and counts.y > counts.x + 20,
		"Serve diagonally and use short serves against a deep receiver"
	)
	_human.stroke = &"serve"
	bot.observe(HIGH, INCOMING, true)
	check.call(bot.state == "Receiving", "Read an incoming serve")
	_human.reset(Vector3(1.9, 0, 4.1))


func _memory(check: Callable) -> void:
	var bot := Strategy.new(CONFIG, 2, _cpu, _human)
	var easy := Strategy.new(CONFIG, 0, _cpu, _human)
	_human.stroke = &"smash"
	_human.contact = _human.position + Vector3.UP * 2.3
	for player: Strategy in [bot, easy]:
		for rally in 4:
			player.reset_point()
			player.serve(1, _rng)
			for frame in 10:
				player.observe(HIGH, INCOMING, true)
			if rally == 0:
				check.call(player.tendency != "Straight smash", "Count one observation per shot")
		player.reset_point()
		player.observe(HIGH, -INCOMING, false)
	check.call(
		bot.tendency == "Straight smash" and bot.anticipation > 0.3,
		"Straight smash history biases coverage across points"
	)
	check.call(easy.anticipation == 0, "Easy plays without learned anticipation")
	bot.restart()
	for rally in 3:
		bot.reset_point()
		bot.choose(LOW, INCOMING, true, _rng)
		bot.finish_point(true)
	check.call(bot.tendency == "Deep left", "Repeated misses identify a weak corner")
	bot.restart()
	bot.observe(HIGH, -INCOMING, false)
	check.call(
		bot.tendency == "Observing" and bot.anticipation == 0 and not bot.target.is_finite(),
		"Restart clears match memory"
	)
