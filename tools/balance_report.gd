extends SceneTree

## godot --headless --script tools/balance_report.gd [-- first_seed_index count]
## One row per Quick 11 game. Each seed plays both opening servers in all 18 pairings.

const Game := preload("res://src/simulation/match.gd")
const AI := preload("res://src/controllers/tactics.gd")


# Lineup mirrors the ball and steering inputs. The singles planner also reads
# both athletes directly. Put those reads in the same far-side coordinates
# during each decision, restoring world coordinates before physics resumes.
class Near:
	extends AI

	func _mirror_depth() -> void:
		for player: Footwork in [singles._own, singles._other]:
			player.position.z *= -1
			player.velocity.z *= -1

	func choose_serve(sign_x := 1.0, adjustment := 0.0) -> StringName:
		_mirror_depth()
		var result := super.choose_serve(sign_x, adjustment)
		_mirror_depth()
		return result

	func observe(
		dt: float,
		receiving: bool,
		bird: Vector3,
		velocity: Vector3,
		own: Vector3,
		opponent: Vector3,
		incoming: StringName = &""
	) -> void:
		_mirror_depth()
		super.observe(dt, receiving, bird, velocity, own, opponent, incoming)
		_mirror_depth()


func play(mode: int, near: int, far: int, first: int, seed_value: int) -> bool:
	var game := Game.new(
		seed_value,
		null,
		Game.Board.Format.QUICK,
		far,
		0,
		Game.Kind.DOUBLES if mode else Game.Kind.SINGLES
	)
	var lineup := game.lineup
	var inputs: Array[Game.Command] = [null, null, null, null]
	if mode:
		lineup.set_controls(inputs, game.board)
		for seat in [0, 2]:
			lineup.controllers[seat].difficulty = near
		lineup._coverage = Game.Lineup.Coverage.new(game.config, far, near)
		lineup._strategy = Game.Lineup.Strategy.new(game.config, far, near)
	else:
		lineup._manual = 0
		game.human_feet.human_controlled = false
		game.human_feet.top_speed = game.human_feet.stats.motion.cpu_speed
		var bot := Near.new(game.human_feet.stats.motion, lineup._player_seed(0), near, 0)
		bot.configure_singles(game.human_feet, game.cpu_feet)
		lineup.controllers[0] = bot
	game.restart()
	game.board.restart(first)
	game.reset_point()
	var samples := 0
	var tired := 0
	var low := 1.0
	var shots := 0
	var longest := 0
	var holds := 0
	var points := 0
	var short_points := 0
	var rally_server := first
	for tick in 216000:
		if game.waiting and game.pause == 0:
			rally_server = game.server
			game._cpu_serve()
		if mode:
			game.step_four(1.0 / 60, inputs)
		else:
			game.step_pair(1.0 / 60, null, null)
		if not game.waiting:
			for feet in lineup.players:
				samples += 1
				tired += int(feet.energy < game.config.fatigue_threshold)
				low = minf(low, feet.energy)
		if game.waiting and game.score[0] + game.score[1] > points:
			points += 1
			shots += game.strokes
			longest = maxi(longest, game.strokes)
			holds += int(game.server == rally_server)
			short_points += int(game.strokes <= 2)
			if not mode:
				lineup.controllers[0].singles.finish_point(game.server == 0)
			if game.board.game_over:
				var result := [
					mode,
					near,
					far,
					first,
					seed_value,
					game.score[0],
					game.score[1],
					shots,
					longest,
					holds,
					short_points,
					samples,
					tired,
					low
				]
				print(",".join(result.map(str)))
				return true
	push_error(
		(
			"Game timed out for mode %d, levels %d/%d, server %d, seed %d"
			% [mode, near, far, first, seed_value]
		)
	)
	return false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var start := int(args[0]) if args.size() > 0 else 0
	var count := int(args[1]) if args.size() > 1 else 12
	if start < 0 or count < 1:
		quit(1)
		return
	print(
		(
			"mode,near,far,server,seed,near_score,far_score,shots,longest,holds,"
			+ "short_points,samples,tired,low"
		)
	)
	for i in range(start, start + count):
		for mode in 2:
			for near in 3:
				for far in 3:
					for first in 2:
						if not play(mode, near, far, first, 105031 + i * 1543):
							quit(1)
							return
	quit()
