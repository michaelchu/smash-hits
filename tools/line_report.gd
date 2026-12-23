extends SceneTree

## Run with godot --headless --script tools/line_report.gd
## Same near-side scripts, settings and seeds for each revision.
const Game := preload("res://src/simulation/match.gd")
const Solo := preload("res://tools/rally_report.gd")
const Pairs := preload("res://tools/doubles_report.gd")
const SEEDS := [0, 11, 27, 42, 123, 901]
const DT := 1.0 / 60.0


class Sample:
	var score := Vector2i.ZERO
	var strokes := 0
	var projected_out := Vector2i.ZERO
	var out := 0
	var net := 0
	var totals: Array[Vector2i] = []

	func record(game: Game) -> void:
		score += Vector2i(game.score[0], game.score[1])
		# Older revisions only expose the score and landing outcome.
		var stats: RefCounted = game.get("stats")
		if stats:
			if totals.is_empty():
				totals.resize(stats.totals.size())
				totals.fill(Vector2i.ZERO)
			for row in totals.size():
				totals[row] += stats.totals[row]

	func report(kind: int, level: int) -> void:
		var points := score.x + score.y
		print(
			(
				"%s %s points=%s strokes=%d mean=%.2f out=%d net=%d"
				% [
					Game.Kind.keys()[kind],
					Game.Tactics.LEVELS[level],
					score,
					strokes,
					float(strokes) / points,
					out,
					net
				]
			)
		)
		print("  projected out ", projected_out)
		if not totals.is_empty():
			print("  winners, forced, unforced, wide, long, net, misreads, faults ", totals)


func _initialize() -> void:
	quit(1)
	var levels := OS.get_cmdline_user_args()
	var doubles_only := "--doubles" in levels
	if doubles_only:
		levels.remove_at(levels.find("--doubles"))
	for level in levels:
		if level not in Game.Tactics.LEVELS:
			push_error("Expected Easy, Normal or Hard")
			return
	for kind in [Game.Kind.SINGLES, Game.Kind.DOUBLES]:
		if doubles_only and kind != Game.Kind.DOUBLES:
			continue
		for level in Game.Tactics.LEVELS.size():
			if not levels.is_empty() and Game.Tactics.LEVELS[level] not in levels:
				continue
			var sample := Sample.new()
			for style in Game.Tactics.STYLES.size():
				for value: int in SEEDS:
					if not _play(
						Game.new(value, null, Game.Board.Format.QUICK, level, style, kind), sample
					):
						push_error(
							"Invalid or unfinished match %d/%d/%d/%d" % [kind, level, style, value]
						)
						return
			sample.report(kind, level)
	quit(0)


func _play(game: Game, sample: Sample) -> bool:
	var bot: Solo.Player = (
		Pairs.PairPlayer.new(60) if game.kind == Game.Kind.DOUBLES else Solo.Player.new()
	)
	for tick in 432000:
		var action := bot.command(game)
		if game.serving and game.lineup.assigned == 2:
			action = &""
		var live := not game.waiting
		var before := game.strokes
		game.step(DT, bot.move, bot.aim, action, bot.sprint)
		if not game.bird.is_finite():
			return false
		if game.strokes > before and not game.serving:
			var point := game.lineup.target.landing
			if (
				point != Vector3.ZERO
				and (
					Game.Rules.court_landing(point, game.receiver, game.board, false, game.config)
					== Game.Rules.Outcome.OUT
				)
			):
				sample.projected_out[1 - game.receiver] += 1
		if live and game.waiting:
			sample.strokes += game.strokes
			sample.out += int(game.outcome == Game.Rules.Outcome.OUT)
			sample.net += int(game.outcome == Game.Rules.Outcome.NET)
		if game.board.winner >= 0:
			sample.record(game)
			return true
	return false
