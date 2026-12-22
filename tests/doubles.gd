extends RefCounted

const Board := preload("res://src/simulation/scoreboard.gd")
const Doubles := preload("res://src/simulation/doubles.gd")
const Coverage := preload("res://src/simulation/doubles_coverage.gd")
const Config := preload("res://src/simulation/config.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Feet := preload("res://src/simulation/footwork.gd")
const Rules := preload("res://src/simulation/rules.gd")


func run(check: Callable, _root: Window) -> bool:
	_service_order(check)
	_boundaries(check)
	_match(check, Doubles.new(), 30, 3)
	_match(check, Doubles.new(Board.Format.FIFTEEN), 21, 3)
	_match(check, Doubles.new(Board.Format.QUICK), 15, 1)
	_coverage(check)
	_passing(check)
	return true


func _service_order(check: Callable) -> void:
	var board := Doubles.new()
	var config := Config.new()
	var wins := [0, 0, 1, 1, 0, 1, 0, 1]
	# Individuals before service at 0–0, 1–0, 2–0, 2–1, 2–2, 3–2, 3–3, 4–3, 4–4.
	var pairs := [
		Vector2i(0, 1),
		Vector2i(0, 3),
		Vector2i(0, 1),
		Vector2i(3, 2),
		Vector2i(3, 0),
		Vector2i(2, 1),
		Vector2i(1, 2),
		Vector2i(0, 3),
		Vector2i(3, 0),
	]
	for index in pairs.size():
		var pair := Vector2i(board.server_id(), board.receiver_id())
		check.call(pair == pairs[index], "Correct server and receiver at %s" % [board.score])
		for id: int in [pair.x, pair.y]:
			var at := board.start_position(id, config)
			var partner := board.start_position(id ^ 2, config)
			check.call(
				(
					board.stance_in(at, id % 2, config)
					and at.x * partner.x < 0.0
					and absf(at.z) < absf(partner.z)
				),
				"Partner leaves player %d a clear diagonal" % id
			)
		if index < wins.size():
			board.award(wins[index])
	check.call(
		not board.set_openers(2, 3) and not board.award(3) and board.server_id() == 3,
		"No mid-game reshuffle or scoring by player ID"
	)
	board.restart(1)
	check.call(board.server_id() == 1 and board.receiver_id() == 0, "Restart resets both pairs")
	check.call(
		(
			not board.set_openers(1, 0)
			and board.set_openers(2, 3)
			and board.server_id() == 3
			and board.receiver_id() == 2
		),
		"Either partner may open"
	)
	board.award(0)
	check.call(
		board.server_id() == 0 and board.receiver_id() == 1, "Custom pairs rotate on transfer"
	)


func _match(check: Callable, board: Doubles, cap: int, games: int) -> void:
	var switches := 0
	for game in games:
		var winner := 1 - game % 2
		var a := board.server_id()
		var b := board.receiver_id()
		var turns := [a, b ^ 2, a ^ 2, b]
		var turn := 0
		var valid := true
		# Alternate service holds and changes until 29-all, 20-all or 14-all.
		for pair in cap - 1:
			for team: int in [pair % 2, 1 - pair % 2]:
				if board.server != team:
					turn = (turn + 1) % 4
				var scored := board.award(team)
				valid = (
					valid and scored and board.server_id() == turns[turn] and not board.game_over
				)
				switches += int(board.changed_ends)
		check.call(
			valid and board.score == [cap - 1, cap - 1],
			"Every transfer follows the four-server order through deuce at cap %d" % cap
		)
		board.award(winner)
		switches += int(board.changed_ends)
		var final_server := board.server_id()
		check.call(
			(
				board.game_over
				and board.score[winner] == cap
				and not board.award(winner)
				and final_server == board.server_id()
			),
			"Completed score freezes service rotation"
		)
		if game + 1 < games:
			check.call(
				(
					board.next_game()
					and board.server_id() == winner
					and board.receiver_id() == 1 - winner
				),
				"Winning side opens the next game"
			)
	check.call(
		(
			board.winner == 1
			and not board.next_game()
			and switches == games
			and board.history.size() == games
		),
		"Full doubles match preserves games and end changes"
	)


func _boundaries(check: Callable) -> void:
	var board := Doubles.new()
	var config := Config.new()
	for server in 2:
		board.restart(server)
		var side := -1 if server == 0 else 1
		for parity in 2:
			var x := side if parity == 0 else -side
			var corner := Vector3(3.05 * x, 0, 5.94 * side)
			var back := Vector3(3.05 * x, 0, 6.70 * side)
			check.call(
				(
					board.service_in(corner, config)
					and board.service_in(Vector3(-0.02 * x, 0, 1.98 * side), config)
				),
				"Doubles serve includes outer lines and full centre stripe"
			)
			for p: Vector3 in [
				Vector3(-0.021, 0, 3),
				Vector3(1, 0, 1.979),
				Vector3(1, 0, 5.941),
				Vector3(3.051, 0, 4),
				Vector3(1, 0, -4)
			]:
				check.call(
					not board.service_in(p * Vector3(x, 1, side), config),
					"Serve outside the doubles box at %s" % p
				)
			check.call(
				(
					(
						Rules.court_landing(back, 1 - server, board, true, config)
						== Rules.Outcome.SERVICE
					)
					and (
						Rules.court_landing(back, 1 - server, board, false, config)
						== Rules.Outcome.DOWN
					)
				),
				"Back alley is out only during service"
			)
			board.award(server)
	board.restart()
	check.call(
		(
			not board.landing_in(Vector3(3.051, 0, 3), 0, config)
			and not board.landing_in(Vector3(1, 0, -6.701), 1, config)
			and not board.landing_in(Vector3.ZERO, 0, config)
		),
		"Rally requires full court and correct end"
	)
	for p: Vector3 in [
		Vector3(0.02, 0, 4), Vector3(3.01, 0, 4), Vector3(1, 0, 2.02), Vector3(1, 0, 5.90)
	]:
		check.call(
			not board.stance_in(p, 0, config), "Server foot cannot touch box paint at %s" % p
		)
	check.call(
		board.stance_in(Vector3(3.009, 0, 5.899), 0, config), "Foot just inside paint is legal"
	)


func _coverage(check: Callable) -> void:
	var config := Config.new()
	var coverage := Coverage.new(config)
	var players: Array[Feet] = []
	for id in 4:
		players.append(Feet.new(config, 1 if id % 2 == 0 else -1, config.cpu_speed))
	var flight := Flight.new(config)
	for team in 2:
		var side := 1 if team == 0 else -1
		var left := Vector3(-1.5, 0, 3.7 * side)
		var right := Vector3(1.5, 0, 3.7 * side)
		var front := Vector3(0, 0, 2 * side)
		var back := Vector3(0, 0, 5.6 * side)
		var start := Vector3(-1, 2.6, -2.9 * side)
		players[team].reset(left)
		players[team + 2].reset(right)
		var deep := flight.launch(start, Vector3(2.4, 0, 6.25 * side), 2.05)
		var short := flight.launch(start, Vector3(0, 0, 1.65 * side), 1.25)
		check.call(
			(
				coverage.chaser(team, players, start, deep) == team + 2
				and coverage.forecast.x > 0.0
				and coverage.forecast.z * side > 5.0
			),
			"Visible crosscourt clear chooses the opposite wing"
		)
		check.call(
			coverage.chaser(team, players, start, deep, -1, team) == team,
			"A serve stays with its designated receiver"
		)
		players[team].reset(front)
		players[team + 2].reset(back)
		check.call(
			(
				coverage.chaser(team, players, start, deep) == team + 2
				and coverage.chaser(team, players, start, short) == team
			),
			"Back player takes clears, front player covers drops"
		)
		var drive := Vector3(0, 1.57, 0.8 * side)
		check.call(
			(
				coverage.chaser(team, players, drive, Vector3(0, 1, 10 * side)) == team
				and coverage.forecast == drive
			),
			"Front player can cut off a rising drive"
		)
		check.call(
			not Coverage.early_window(drive, Vector3(0, 9, 6 * side), config),
			"Front player lets a steep lift through"
		)
		var apart := coverage.steer(team, front, front, Vector2.ZERO)
		check.call(
			(
				not apart.is_zero_approx()
				and apart == -coverage.steer(team + 2, front, front, Vector2.ZERO)
				and coverage.steer(team, left, right, Vector2.RIGHT) == Vector2.RIGHT
			),
			"Overlapping partners separate and distant partners move freely"
		)


func _passing(check: Callable) -> void:
	var config := Config.new()
	var coverage := Coverage.new(config)
	var players: Array[Feet] = []
	for id in 4:
		players.append(Feet.new(config, 1 if id % 2 == 0 else -1, config.cpu_speed))
	var human := Feet.new(config, 1.0, config.human_speed)
	var partner := Feet.new(config, 1.0, config.cpu_speed)
	for depth: float in [0.4, 3.0, 6.5]:
		human.reset(Vector3(2, 0, depth))
		partner.reset(Vector3(-2, 0, depth))
		var closest := INF
		for tick in 90:
			var request := coverage.steer(2, partner.position, human.position, Vector2.RIGHT)
			human.preview(Vector2.LEFT, 1.0 / 120.0, true)
			partner.preview(request, 1.0 / 120.0, true)
			human.commit()
			partner.commit()
			closest = minf(closest, human.position.distance_to(partner.position))
		check.call(
			human.position.x < partner.position.x and closest > 0.55,
			"Partner sidesteps a sprinting human at depth %.1f" % depth
		)
