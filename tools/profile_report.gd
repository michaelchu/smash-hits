extends SceneTree

## Matched seeds on both sides of a scripted singles benchmark. Do not
## infer human win rates from the scripted runner's fixed decision policy.
const Game := preload("res://src/simulation/match.gd")
const Roster := preload("res://src/players/roster.gd")
const Bot := preload("res://tools/rally_report.gd")
const DT := 1.0 / 60.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	quit(1)
	var total := 0
	for id in Roster.ALL.size():
		var points := Vector2i.ZERO
		var conceded := Vector2i.ZERO
		for side in 2:
			for seed_value in [27, 91, 178]:
				var game := _play(id, side, seed_value)
				if game == null:
					push_error("Invalid match for %d / %d / %d" % [id, side, seed_value])
					return
				points[side] += game.score[side]
				conceded[side] += game.score[1 - side]
				total += 1
		print(
			(
				"%s   runner %d-%d   CPU %d-%d"
				% [Roster.player(id).title, points.x, conceded.x, points.y, conceded.y]
			)
		)
	print("%d Quick matches complete" % total)
	quit(0)


func _play(id: int, side: int, seed_value: int) -> Game:
	var profiles := PackedInt32Array([0, 0])
	profiles[side] = id
	var game := Game.new(
		seed_value,
		null,
		Game.Board.Format.QUICK,
		1,
		0,
		Game.Kind.SINGLES,
		Game.Lineup.Pair.OPEN,
		profiles
	)
	var player := Bot.Player.new()
	for tick in 60 * 1200:
		var action := player.command(game)
		game.step(DT, player.move, player.aim, action, player.sprint)
		if not game.bird.is_finite() or not game.velocity.is_finite():
			return null
		if game.board.winner >= 0:
			return game
	print("timeout ", game.score, game.strokes, game.bird)
	return null
