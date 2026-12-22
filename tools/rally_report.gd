extends SceneTree

## godot --headless --script tools/rally_report.gd
## Run a scripted player against the CPU. These are samples, not win probabilities.
const Match := preload("res://src/simulation/match.gd")
const Rules := preload("res://src/simulation/rules.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const HZ := 60
const DT := 1.0 / HZ
const SECONDS := 300
const OPENINGS := 32
const SESSION_SEED := 27


class Totals:
	var wins := Vector2i.ZERO
	var replies: Dictionary[StringName, int] = {}
	var faults := 0
	var strokes := 0
	var longest := 0
	var jumps := 0
	var tired_ticks := 0
	var live_ticks := 0

	func movement() -> String:
		return (
			"CPU jumps %d, fatigued %.1f%% of play"
			% [jumps, 100.0 * tired_ticks / maxi(1, live_ticks)]
		)

	func report(tier: int, style: int) -> void:
		var attacks: int = replies.get(&"attack_clear", 0)
		var fast: int = replies.get(&"fast_drop", 0)
		var half: int = replies.get(&"half_smash", 0)
		var jump: int = replies.get(&"jump_smash", 0)
		var clears: int = replies.get(&"clear", 0) + replies.get(&"lift", 0) + attacks
		var drops: int = (
			replies.get(&"drop", 0) + replies.get(&"slice", 0) + replies.get(&"net", 0) + fast
		)
		var smashes: int = replies.get(&"smash", 0) + replies.get(&"kill", 0) + half + jump
		print(
			(
				"%s/%s  human %d CPU %d, clears %d, drops %d, smashes %d, drives %d, faults %d, strokes %d"
				% [
					Tactics.LEVELS[tier],
					Tactics.STYLES[style],
					wins.x,
					wins.y,
					clears,
					drops,
					smashes,
					replies.get(&"drive", 0),
					faults,
					strokes
				]
			),
			(
				", attack clears %d, fast drops %d, half smashes %d, jump smashes %d, "
				% [attacks, fast, half, jump]
			),
			movement(),
			(
				", strokes per point mean %.2f, longest %d"
				% [strokes / float(wins.x + wins.y), longest]
			)
		)


# The player moves in eight directions, follows drops to the net and aims
# away from the opponent. The steering and swing delays use a separate seed.
class Player:
	var move := Vector2.ZERO
	var sprint := false
	var aim := 0.0
	var age := 0
	var in_reach := 0
	var base := 3.5
	var lag := 0
	var timing := 0
	var attempted := false
	var rng := RandomNumberGenerator.new()

	func _init() -> void:
		rng.seed = 47

	func command(game: Match, swing := true) -> StringName:
		if game.waiting or game.receiver == Match.CPU:
			age = 0
			attempted = false
			in_reach = 0
			if game.waiting:
				base = 3.5
				aim = 0.0
				move = Vector2.ZERO
				sprint = false
				return &"serve" if game.pause <= 0.0 else &""
			steer(game.human, Vector2(0, base))
			return &""

		age += 1
		if age == 1:
			lag = rng.randi_range(10, 21)
			timing = rng.randi_range(2, 11)
		if age >= lag and (age - lag) % 5 == 0:
			# Read a high clear early and follow the shuttle on descent.
			var target := game.bird + 0.16 * game.velocity
			if game.bird.z < 0.0:
				target.z = 5.4 if game.bird.y > 3.0 or game.velocity.y > 5.0 else 1.6
			steer(game.human, Vector2(target.x, target.z))

		if not swing or attempted:
			return &""
		in_reach = in_reach + 1 if game.reachable(game.human) else 0
		if in_reach == 0 and game.bird.z > 0 and game.bird.y < game.config.lunge_height:
			var offset := game.bird - game.human
			var gap := Vector2(offset.x, offset.z).length() - game.config.reach
			if gap > 0.0 and gap <= game.config.lunge_distance and game.velocity.y < 0:
				steer(game.human, Vector2(game.bird.x, game.bird.z))
				aim = 0.0
				attempted = true
				return &"clear"
		if in_reach <= timing or (game.velocity.y > 0 and game.bird.y < 2.25):
			return &""
		return _choose_shot(game)

	func _choose_shot(game: Match) -> StringName:
		attempted = true
		aim = -signf(game.cpu.x) if absf(game.cpu.x) > 0.3 else -aim
		if aim == 0.0:
			aim = 1.0
		base = 3.5
		var plan := rng.randf()
		if game.bird.y >= game.config.smash_height and (plan < 0.4 or game.bird.z < 2.5):
			return &"smash"
		if plan > 0.7:
			return &"clear"
		base = 1.6
		return &"drop"

	func steer(body: Vector3, target: Vector2) -> void:
		var offset := target - Vector2(body.x, body.z)
		sprint = offset.length() > 2.0
		move = (
			Vector2(
				signf(offset.x) if absf(offset.x) > 0.3 else 0.0,
				signf(offset.y) if absf(offset.y) > 0.3 else 0.0
			)
			. normalized()
		)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	quit(1)
	if OS.get_cmdline_user_args().has("matrix"):
		for tier in Tactics.LEVELS.size():
			for style in Tactics.STYLES.size():
				var aggregate := Totals.new()
				for value: int in [0, 11, 27, 42]:
					if not _session(value, tier, style, aggregate):
						return
				aggregate.report(tier, style)
		print("60 paired five-minute sessions complete")
		quit(0)
		return
	_openings()
	if _session():
		quit(0)


func _openings() -> void:
	# Follow each first reply without swinging. Measure the longest unbroken
	# window, since separate chances may be too short for one swing.
	var reach: Array[int] = []
	var high: Array[int] = []
	for index in OPENINGS:
		var game := Match.new(index)
		var player := Player.new()
		game.step(DT, Vector2.ZERO, 0.0, &"serve")
		var run := Vector2i.ZERO
		var longest := Vector2i.ZERO
		var replied := false
		for tick in 8 * HZ:
			if game.waiting:
				break
			player.command(game, false)
			if game.receiver == Match.HUMAN:
				replied = true
				var ready := game.reachable(game.human)
				run.x = run.x + 1 if ready else 0
				run.y = run.y + 1 if ready and game.bird.y >= game.config.smash_height else 0
				longest = longest.max(run)
			game.step(DT, player.move, 0.0, &"", player.sprint)
		if replied:
			reach.append(longest.x)
			high.append(longest.y)
	print("First reply to %d serves, seeds 0–%d, sampled at %d Hz" % [OPENINGS, OPENINGS - 1, HZ])
	_window("Reach", reach)
	_window("Smash height", high)


func _window(label: String, frames: Array[int]) -> void:
	if frames.is_empty():
		print(label, " unavailable, no CPU replies")
		return
	frames.sort()
	var mid := floori(frames.size() * 0.5)
	var median := (frames[mid] + frames[frames.size() - 1 - mid]) * 0.5
	print(
		(
			"%s %d/%d, min/median/max %.0f/%.0f/%.0f ms including misses"
			% [
				label,
				frames.size() - frames.count(0),
				frames.size(),
				frames.front() * DT * 1000,
				median * DT * 1000,
				frames.back() * DT * 1000
			]
		)
	)


func _session(value := SESSION_SEED, tier := 1, style := 0, aggregate: Totals = null) -> bool:
	var game := Match.new(value, null, Match.Board.Format.CLASSIC, tier, style)
	var replay := Match.new(value, null, Match.Board.Format.CLASSIC, tier, style)
	var player := Player.new()
	var shots: Dictionary[StringName, int] = {}
	var totals := aggregate if aggregate != null else Totals.new()
	var replies: Dictionary[StringName, int] = {}
	var wins := Vector2i.ZERO
	var faults := 0
	var longest := 0
	var length := 0
	var total := 0
	for tick in SECONDS * HZ:
		var action := player.command(game)
		var live := not game.waiting
		var human_age := game.human_feet.stroke_age
		var cpu_age := game.cpu_feet.stroke_age
		var airborne := game.cpu_feet.airborne()
		game.step(DT, player.move, player.aim, action, player.sprint)
		if live:
			totals.live_ticks += 1
			if game.cpu_feet.energy < game.config.fatigue_threshold:
				totals.tired_ticks += 1
			if not airborne and game.cpu_feet.airborne():
				totals.jumps += 1
		# Compare the same inputs at both rates. Only repeat held keys.
		replay.step(DT / 2, player.move, player.aim, action, player.sprint)
		replay.step(DT / 2, player.move, player.aim, &"", player.sprint)
		if (
			game.receiver != replay.receiver
			or game.waiting != replay.waiting
			or game.outcome != replay.outcome
			or game.score != replay.score
			or game.board.games != replay.board.games
			or game.board.winner != replay.board.winner
			or game.server != replay.server
			or game.strokes != replay.strokes
			or game.human != replay.human
			or game.cpu != replay.cpu
			or game.cpu_feet.energy != replay.cpu_feet.energy
			or game.cpu_feet.jump_height != replay.cpu_feet.jump_height
			or game.bird != replay.bird
			or game.velocity != replay.velocity
		):
			push_error("60/120 Hz disagreement at input %d, action '%s'" % [tick, action])
			return false
		if not game.bird.is_finite() or not game.velocity.is_finite():
			push_error("Invalid shuttle state at input %d" % tick)
			return false
		if not live and not game.waiting:
			length = 1
		# A lunge can complete after its keypress. Count actual contacts.
		if live and game.human_feet.stroke_age < human_age:
			length += 1
			var kind := game.human_feet.stroke
			shots[kind] = shots.get(kind, 0) + 1
		if live and game.cpu_feet.stroke_age < cpu_age:
			length += 1
			var kind := game.cpu_feet.stroke
			replies[kind] = replies.get(kind, 0) + 1
		if live and game.waiting:
			wins[game.server] += 1
			total += length
			longest = maxi(longest, length)
			if game.outcome == Rules.Outcome.NET:
				faults += 1
	var points := wins.x + wins.y
	if points == 0 or shots.is_empty() or replies.is_empty():
		push_error("No completed points or a player never returned a shot")
		return false
	if aggregate != null:
		aggregate.wins += wins
		aggregate.faults += faults
		aggregate.strokes += total
		aggregate.longest = maxi(aggregate.longest, longest)
		for kind: StringName in replies:
			aggregate.replies[kind] = aggregate.replies.get(kind, 0) + replies[kind]
		return true
	print(
		"%d s, seed %d, human %d CPU %d, %d net faults" % [SECONDS, value, wins.x, wins.y, faults]
	)
	print(
		(
			"Strokes per completed point including serve, mean %.2f, longest %d"
			% [total / float(maxi(1, points)), longest]
		)
	)
	print("Human returns ", shots)
	print("CPU returns ", replies)
	print(totals.movement())
	print("60/120 Hz positions and outcomes agree for %d inputs" % (SECONDS * HZ))
	return true
