extends SceneTree

## A fixed keyboard opponent and a real partner play Quick matches.
## Measure the far pair after they have had time to get into formation.
const Game := preload("res://src/simulation/match.gd")
const Bot := preload("res://tools/rally_report.gd")
const DT := 1.0 / 60.0
const SEEDS := [0, 11, 27]

var _cooperate := false


## Follow the same on-court targets as the inspector. React after
## one sixth of a second and tap once per incoming shot.
class PairPlayer:
	extends Bot.Player
	var _last := -1
	var _delay: int

	func _init(rate: int) -> void:
		super()
		_delay = roundi(rate / 6.0)

	func command(game: Game, swing := true) -> StringName:
		var action := super.command(game, swing)
		if game.waiting:
			_last = -1
			return action
		if game.lineup.assigned == 0 and age < _delay:
			return &""
		var goal := game.lineup.cover_target(0)
		steer(game.human, Vector2(goal.x, goal.z))
		if (
			swing
			and game.lineup.assigned == 0
			and _last != game.strokes
			and game.reachable(game.human)
		):
			_last = game.strokes
			aim = -signf(game.cpu.x + game.lineup.players[3].position.x)
			return &"hit"
		return &""


class Sample:
	var score := Vector2i.ZERO
	var returns := PackedInt32Array([0, 0, 0, 0])
	var strokes := 0
	var longest := 0
	var closest := INF
	var short_serves := 0
	var flicks := 0
	var serves := 0
	var net_faults := 0
	var defended := 0
	var lifts := 0
	var pressed := 0
	var attacks := 0
	var shots: Dictionary[StringName, int] = {}

	func shape(game: Game) -> void:
		var hitter := game.lineup.players[game.hitter]
		var partner := game.lineup.players[game.hitter ^ 2]
		var delta := hitter.position - partner.position
		if hitter.stroke in [&"lift", &"clear"]:
			lifts += 1
			defended += int(absf(delta.x) > 1.4 and absf(delta.z) < 1.9)
		elif hitter.stroke in [&"smash", &"drop", &"slice", &"net", &"kill"]:
			attacks += 1
			pressed += int(absf(delta.z) > 1.4)

	func report(level: int) -> void:
		print(
			Game.Tactics.LEVELS[level],
			" points ",
			score,
			" returns by ID ",
			returns,
			(
				" mean %.2f longest %d min gap %.3f"
				% [float(strokes) / maxi(1, score.x + score.y), longest, closest]
			)
		)
		print(
			(
				"  far: defending %d/%d, attacking %d/%d, short %d, flick %d of %d serves, net faults %d"
				% [defended, lifts, pressed, attacks, short_serves, flicks, serves, net_faults]
			)
		)
		print("  far shots ", shots)


func _initialize() -> void:
	quit(1)
	_cooperate = OS.get_cmdline_user_args().has("pair")
	var seeds := SEEDS if OS.get_cmdline_user_args().has("matrix") else [11]
	for tier in Game.Tactics.LEVELS.size():
		var sample := Sample.new()
		for style in Game.Tactics.STYLES.size():
			for seed_value: int in seeds:
				if not _match(sample, seed_value, tier, style):
					push_error(
						(
							"Invalid doubles match at seed %d, tier %d, style %d"
							% [seed_value, tier, style]
						)
					)
					return
		sample.report(tier)
		if 0 in sample.returns or sample.lifts == 0 or sample.attacks == 0:
			return
	quit(0)


func _match(sample: Sample, seed_value: int, tier: int, style: int) -> bool:
	var game := Game.new(seed_value, null, Game.Board.Format.QUICK, tier, style, Game.Kind.DOUBLES)
	var bot: Bot.Player = PairPlayer.new(60) if _cooperate else Bot.Player.new()
	var observed := false
	for tick in 72000:
		var action := bot.command(game)
		if game.serving and game.lineup.assigned == 2:
			action = &""
		var before := game.strokes
		var live := not game.waiting
		game.step(DT, bot.move, bot.aim, action, bot.sprint)
		if not game.bird.is_finite():
			return false
		for id in 2:
			var gap := game.lineup.players[id].position.distance_to(
				game.lineup.players[id + 2].position
			)
			if not is_finite(gap) or gap < game.config.teammate_spacing - 0.0001:
				return false
			sample.closest = minf(sample.closest, gap)
		if game.strokes > before:
			observed = false
			var id := game.hitter
			if game.strokes > 1:
				sample.returns[id] += 1
			if id % 2 == 1:
				var shot := game.lineup.players[id].stroke
				if shot == &"serve":
					sample.serves += 1
					sample.short_serves += int(game.serve_short and not game.flicking())
					sample.flicks += int(game.flicking())
				else:
					sample.shots[shot] = sample.shots.get(shot, 0) + 1
		if (
			not game.waiting
			and not observed
			and game.receiver == 0
			and game.lineup.players[game.hitter].stroke_age >= 0.55
		):
			observed = true
			sample.shape(game)
		if live and game.waiting:
			sample.strokes += game.strokes
			sample.longest = maxi(game.strokes, sample.longest)
			sample.net_faults += int(
				game.outcome == Game.Rules.Outcome.NET and game.hitter % 2 == 1
			)
		if game.board.winner >= 0:
			sample.score += Vector2i(game.score[0], game.score[1])
			return true
	return false
