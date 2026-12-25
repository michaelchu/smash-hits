extends RefCounted

## Replies to a smash, played with the same inputs as a thumb or a keyboard.
const Game := preload("res://src/simulation/match.gd")
const Human := preload("res://src/controllers/human.gd")
const Command := preload("res://src/simulation/player_command.gd")
const DT := 1.0 / 120.0


func run(check: Callable, _root: Window) -> bool:
	for touch: Command.Gesture in [Command.Gesture.HIT, Command.Gesture.NONE]:
		var name := "touch" if touch == Command.Gesture.HIT else "keys"
		_early(check, touch, name)
		_wide(check, touch, name)
	_soft(check)
	_turn(check)
	_aim_away(check)
	_takeover(check)
	return true


## Press Hit at a time relative to the opponent's stroke and hold it for a
## while. Push toward the shuttle after a reaction. Return the reply, if any.
func _reply(
	press: float,
	hold: float,
	react: float,
	width: float,
	touch: Command.Gesture,
	kind: StringName = &"smash",
	run := 0.0
) -> StringName:
	var game := Game.new(1)
	game.cpu_enabled = false
	game.human = Vector3(0, 0, 4.3)
	game.bird = Vector3(0, 1.5, 4)
	game.hit(Game.HUMAN, 0, 4.6, 1.1, &"clear")
	for tick in range(-60, 120):
		if tick == 0:
			game.human = Vector3(0, 0, 4.3)
			game.human_feet.velocity = Vector3.ZERO
			game.bird = Vector3(0, 2.7, -4.6)
			var path := Game.Shots.smash(width, game.bird, game.config, &"smash")
			game.hit(Game.CPU, width, path.x, path.y, kind)
		var stick := Vector2.ZERO
		if tick >= roundi(react / DT):
			stick = Vector2(signf(width), 0)
		elif tick >= 0:
			stick = Vector2(run, 0)
		var action := &""
		var start := roundi(press / DT)
		var end := roundi((press + hold) / DT)
		if tick == start:
			action = &"serve"
		elif tick > start and tick <= end:
			action = &"hold" if tick < end else &"release"
		var sprint := Human.auto_sprint(game.human_feet, stick)
		game.step(DT, stick, stick.x, action, sprint, false, touch)
		if tick >= 0 and game.receiver == Game.CPU:
			return game.human_feet.stroke
		if game.waiting:
			break
	return &""


func _early(check: Callable, touch: Command.Gesture, name: String) -> void:
	for press: float in [-0.19, -0.1, -0.02]:
		for width: float in [0.1, 1.2, 1.9]:
			var reply := _reply(press, 0.4, 0.2, width, touch)
			check.call(reply == &"block", "A held early Hit defends (%s %s)" % [name, width])
	for press: float in [-0.4, -0.25]:
		var reply := _reply(press, 0.8, 0.2, 0.1, touch)
		check.call(reply == &"", "Holding Hit all rally does not defend (%s)" % name)
	check.call(
		_reply(-0.15, 0.08, 0.2, 0.1, touch) == &"", "A Hit let go before the smash is spent"
	)


# The shuttle is still in front when the stick and Hit land together. A step
# toward it, or one taken too soon, falls short of where it passes.
func _wide(check: Callable, touch: Command.Gesture, name: String) -> void:
	for gap: float in [0.0, 0.03, 0.05]:
		var reply := _reply(0.21 + gap, 0.08, 0.21, 1.9, touch)
		check.call(reply == &"block", "Push and tap reach a wide smash (%s)" % name)
	for react: float in [0.1, 0.15]:
		check.call(_reply(react, 0.08, react, 2.1, touch) != &"", "A quick start goes wider")
	check.call(_reply(0.25, 0.08, 0.25, 2.1, touch) == &"", "A slow start still loses the point")


# Only a smash is too fast to press again for.
func _soft(check: Callable) -> void:
	check.call(
		_reply(-0.1, 1.0, 0.2, 0.1, Command.Gesture.HIT, &"clear") == &"",
		"An early Hit ignores other shots"
	)


func _turn(check: Callable) -> void:
	var reply := _reply(-0.05, 0.4, 0.12, 1.7, Command.Gesture.NONE, &"smash", -1.0)
	check.call(reply == &"block", "A new key can turn an early defense toward the smash")


# Aim keys may point away from the smash without pulling the player off it.
func _aim_away(check: Callable) -> void:
	for away: Vector2 in [Vector2.LEFT, Vector2.UP]:
		var game := Game.new(1)
		game.cpu_enabled = false
		game.human = Vector3(0, 0, 4.3)
		game.bird = Vector3(0, 2.7, -4.6)
		var path := Game.Shots.smash(1.9, game.bird, game.config, &"smash")
		game.hit(Game.CPU, 1.9, path.x, path.y, &"smash")
		game.step(DT, Vector2.RIGHT, 1, &"serve")
		for tick in 6:
			game.step(DT, Vector2.RIGHT, 1, &"hold")
		check.call(game.human_feet.velocity.x > 0.5, "Keys keep running to a wide smash")
		for tick in 10:
			game.step(DT, away, away.x, &"hold")
		var feet := game.human_feet
		check.call(
			feet.velocity.length() < 0.01 and feet.swing_aim == away.x,
			"Keys aim away without running away: %s" % feet.velocity
		)


# A CPU that takes over a seat must not time its lunge by an old smash.
func _takeover(check: Callable) -> void:
	var feet := Game.new().human_feet
	feet.position = Vector3(0, 0, 4)
	feet.threat = Vector3(0, 0, 1)
	var bird := Vector3(1.6, 1, 3.5)
	check.call(not feet.start_lunge(bird, Vector2.RIGHT, true), "A human lunge waits")
	feet.human_controlled = false
	check.call(feet.start_lunge(bird, Vector2.RIGHT, true), "A CPU lunge ignores an old smash")
