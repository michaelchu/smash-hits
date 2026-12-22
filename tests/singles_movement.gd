extends RefCounted

const Game := preload("res://src/simulation/match.gd")
const Planner := preload("res://src/controllers/singles_movement.gd")
const DT := 1.0 / 120.0


func run(check: Callable, _root: Window) -> bool:
	var game := Game.new()
	var feet := game.cpu_feet
	var planner := Planner.new(game.config, feet, 2, 3.45, 1.0)
	var bird := Vector3(0, 2.4, -4)
	var velocity := Vector3(6, 0, 14)
	feet.strike(&"smash", bird)
	var attack := planner.recovery(bird, velocity, game.human, 0)
	check.call(attack.x > 0 and attack.z > -3, "Follow a straight block after a smash to the right")
	planner.read_shot(RandomNumberGenerator.new())
	feet.strike(&"lift", bird)
	var defence := planner.recovery(bird, Vector3(-6, 3, 12), game.human, 0)
	check.call(defence.x < 0 and defence.z < attack.z, "Cover the left lane deeper after a lift")
	var bias := planner.recovery(bird, velocity, game.human, -1)
	check.call(
		bias.x < defence.x and defence.x - bias.x < game.config.reach,
		"Habit shifts base within reach"
	)
	_jump(check, false)
	_jump(check, true)
	return true


func _jump(check: Callable, reserve: bool) -> void:
	var config := Game.DEFAULTS.duplicate() as Game.Config
	config.singles_jump_chance = Vector3.ONE
	if reserve:
		config.singles_jump_reserve = 1.0
	var game := Game.new(11, config)
	game.step(DT, Vector2.ZERO, 0, &"serve")
	var jumped := false
	var paid := false
	for tick in 260:
		var before := game.cpu_feet.energy
		game.step(DT, Vector2.ZERO, 0, &"")
		if not jumped and game.cpu_feet.airborne():
			jumped = true
			paid = before - game.cpu_feet.energy > config.jump_cost * 0.9
		if game.strokes == 2:
			break
	check.call(game.strokes == 2, "A reachable high serve gets a reply")
	if reserve:
		check.call(not jumped, "A jump must leave enough stamina to recover")
	else:
		check.call(
			jumped and paid and game.cpu_feet.stroke == &"jump_smash",
			"A prepared CPU spends stamina to jump smash"
		)
	game.restart()
	var ai := game.lineup.controllers[1]
	check.call(
		(
			not game.cpu_feet.airborne()
			and ai.interception == Vector3.INF
			and ai.recovery_target == Vector3.INF
		),
		"Restart discards jump and positional forecasts"
	)
