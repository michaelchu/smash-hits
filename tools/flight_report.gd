extends SceneTree

## Repeatable placement sweep for comparing physics and tuning changes.
## Run from the repository root with godot --headless --script tools/flight_report.gd.
enum Result { LOW, NET, SHORT, RETURN, WINNER, ERROR }

const Match := preload("res://src/simulation/match.gd")
const Rules := preload("res://src/simulation/rules.gd")
const HEIGHTS := [0.4, 1.2, 1.96, 2.5, 2.64]
const DEPTHS := [1.2, 3.5, 5.5, 6.5]
const WIDTHS := [-2.0, 0.0, 2.0]
const AIMS := [-1.0, 0.0, 1.0]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	quit(1)
	var mismatches := 0
	var errors := 0
	var cases := 0
	print("Each row uses 180 placements at 60 and 120 Hz with a centred defender.")
	print("Shot     Low   Net   Short   Returned   Winner")
	for action: StringName in [&"clear", &"drop", &"smash"]:
		var counts: Array[int] = [0, 0, 0, 0, 0, 0]
		for x: float in WIDTHS:
			for y: float in HEIGHTS:
				for z: float in DEPTHS:
					for aim: float in AIMS:
						var contact := Vector3(x, y, z)
						var slow := _play(contact, action, aim, 60)
						var fast := _play(contact, action, aim, 120)
						counts[fast] += 1
						cases += 1
						if slow == Result.ERROR or fast == Result.ERROR:
							errors += 1
						if slow != fast:
							mismatches += 1
							print("Disagreement ", action, " ", contact, " aim ", aim)
		print(
			(
				"%-6s %5d %5d %7d %10d %8d"
				% [
					action,
					counts[Result.LOW],
					counts[Result.NET],
					counts[Result.SHORT],
					counts[Result.RETURN],
					counts[Result.WINNER]
				]
			)
		)
	print("%d cases, %d disagreements, %d errors" % [cases, mismatches, errors])
	quit(0 if errors == 0 and mismatches == 0 else 1)


func _play(point: Vector3, action: StringName, aim: float, hz: int) -> Result:
	var game := Match.new(42)
	game.waiting = false
	game.cpu.x = 0.0
	game.receiver = Match.HUMAN
	game.human = Vector3(point.x, 0, point.z)
	game.bird = point
	game.step(1.0 / hz, Vector2.ZERO, aim, action)
	if game.receiver == Match.HUMAN:
		if action == &"smash" and point.y < game.config.smash_height:
			return Result.LOW
		return Result.ERROR
	return _follow_flight(game, hz)


func _follow_flight(game: Match, hz: int) -> Result:
	for tick in 3 * hz:
		if game.waiting:
			match game.outcome:
				Rules.Outcome.NET:
					return Result.NET
				Rules.Outcome.SHORT:
					return Result.SHORT
				Rules.Outcome.DOWN:
					return Result.WINNER
		if game.receiver == Match.HUMAN:
			return Result.RETURN
		game.step(1.0 / hz, Vector2.ZERO, 0, &"")
	return Result.ERROR
