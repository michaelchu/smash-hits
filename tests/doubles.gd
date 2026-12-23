extends RefCounted

const Board := preload("res://src/simulation/scoreboard.gd")
const Doubles := preload("res://src/simulation/doubles.gd")
const Coverage := preload("res://src/simulation/doubles_coverage.gd")
const Config := preload("res://src/simulation/config.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Feet := preload("res://src/simulation/footwork.gd")
const Game := preload("res://src/simulation/match.gd")
const Command := preload("res://src/simulation/player_command.gd")
const DT := 1.0 / 120.0
const Rules := preload("res://src/simulation/rules.gd")


func run(check: Callable, _root: Window) -> bool:
	_service_order(check)
	_boundaries(check)
	_match(check, Doubles.new(), 30, 3)
	_match(check, Doubles.new(Board.Format.FIFTEEN), 21, 3)
	_match(check, Doubles.new(Board.Format.QUICK), 15, 1)
	_coverage(check)
	_passing(check)
	_four_players(check)
	_calls(check)
	_mixed_rooms(check)
	_takeover(check)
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


func _room() -> Game:
	return Game.new(
		17,
		null,
		Board.Format.QUICK,
		2,
		0,
		Game.Kind.DOUBLES,
		Game.Lineup.Pair.MIXED_MAN,
		PackedInt32Array([2, 1, 3, 5])
	)


func _players(mask := 15) -> Array[Command]:
	var samples: Array[Command] = []
	for id in 4:
		samples.append(Command.new() if mask & (1 << id) else null)
	return samples


func _four_players(check: Callable) -> void:
	var game := _room()
	for id in 4:
		var inputs := _players()
		game.board.restart(id % 2)
		game.board.set_openers(id if id % 2 == 0 else 0, id if id % 2 == 1 else 1)
		game.reset_point()
		inputs[id ^ 2].action = &"serve"
		game.step_four(DT, inputs)
		check.call(game.waiting and game.server_id == id, "Only seat %d owns this serve" % id)
		inputs[id].action = &"charge_drop" if id >= 2 else &"serve"
		game.step_four(DT, inputs)
		game.step_four(game.serve_remaining, _players())
		check.call(game.hitter == id and game.serving, "Each slot serves by athlete ID")
		var wrong := game.lineup.assigned ^ 2
		inputs = _players()
		inputs[wrong].action = &"mine"
		game.step_four(DT, inputs)
		check.call(
			game.lineup.call_id == -1 and game.lineup.assigned == game.board.receiver_id(),
			"Calls cannot override service order"
		)
		game.bird = game.lineup.players[wrong].position + Vector3.UP * 1.5
		inputs[wrong].action = &"clear"
		game.step_four(DT, inputs)
		check.call(
			game.outcome == Rules.Outcome.RECEIVER_FAULT, "Wrong receiver faults from either team"
		)

		# A non-serve interception can come from either partner on either side.
		game.reset_point()
		game.hit(id ^ 1, 0, 4.0, 1.6)
		game.lineup.assigned = id ^ 2
		inputs = _players()
		inputs[id] = Command.new(Vector2.UP if id % 2 == 0 else Vector2.DOWN, 1, &"charge_clear")
		game.step_four(DT, inputs)
		var feet := game.lineup.players[id]
		check.call(
			feet.charging and feet.swing_depth == 1 and feet.swing_aim == 1,
			"Seat %d can charge and aim deep" % id
		)
		inputs[id].action = &"hold"
		game.step_four(0.2, inputs)
		game.bird = feet.position + Vector3.UP * 1.6
		inputs[id].action = &"release"
		game.step_four(DT, inputs)
		check.call(game.hitter == id and game.strokes == 2, "Seat %d intercepts on release" % id)
		check.call(inputs[id].movement.length() > 0, "Simulation leaves received samples untouched")

	# Opposing sprint commands cannot push partners through each other.
	game.restart()
	var all := _players()
	for id in 4:
		var x := game.lineup.players[id].position.x
		game.lineup.players[id].position.z = 3 if id % 2 == 0 else -3
		all[id] = Command.new(Vector2.LEFT if x > 0 else Vector2.RIGHT, 0, &"", true)
	game.hit(0, 0, 6, 2)
	game.step_four(0.7, all)
	for team in 2:
		var a := game.lineup.players[team]
		var b := game.lineup.players[team + 2]
		check.call(
			(
				a.position.distance_to(b.position) >= game.config.teammate_spacing - 0.0001
				and (a.position.x - b.position.x) * game.board.service_sign(team) > 0
			),
			"Manual teammates cannot cross through each other"
		)


func _calls(check: Callable) -> void:
	for id in 4:
		var game := _room()
		var inputs := _players(15 ^ (1 << (id ^ 2)))
		game.step_four(DT, inputs)
		game.hit(id ^ 1, 0, 6, 2)
		var partner := game.lineup.players[id ^ 2]
		partner.prepare(&"clear", 0, game.bird, Vector2.ZERO)
		inputs[id].action = &"mine"
		game.step_four(DT, inputs)
		check.call(
			game.lineup.call_id == id and game.lineup.assigned == id and partner.swing == &"",
			"Mine calls off either AI partner"
		)
		inputs[id].action = &"yours"
		game.step_four(DT, inputs)
		check.call(
			game.lineup.call_action == &"yours" and game.lineup.assigned == id ^ 2,
			"Yours hands a shot to either AI partner"
		)
		inputs[id].action = &""
		game.step_four(game.config.doubles_call_duration + DT, inputs)
		check.call(
			game.lineup.call_id == -1 and game.lineup.call_time == 0,
			"Calls expire in simulation time"
		)


func _mixed_rooms(check: Callable) -> void:
	# Compare through the first point or 20 seconds of sustained exchanges.
	for mask in 16:
		var a := _room()
		var b := _room()
		var inputs := _players(mask)
		if inputs[0]:
			inputs[0].action = &"serve"
		var same := true
		for tick in 1200:
			a.step_four(DT * 2, inputs)
			b.step_four(DT, inputs)
			if inputs[0]:
				inputs[0].action = &""
			b.step_four(DT, inputs)
			same = same and a.bird == b.bird and a.hitter == b.hitter and a.score == b.score
			if a.pause > 0:
				break
		for id in 4:
			var feet := a.lineup.players[id]
			var stats := feet.stats.motion
			var speed := stats.human_speed if inputs[id] else stats.cpu_speed
			same = (
				same
				and feet.position == b.lineup.players[id].position
				and feet.top_speed == speed
				and a.lineup.controllers[id].difficulty == a.difficulty
			)
		check.call(
			same and (a.pause > 0 or a.strokes > 1),
			"Mixed doubles mask %d agrees at 60/120 Hz" % mask
		)


func _takeover(check: Callable) -> void:
	var game := _room()
	var inputs := _players()
	inputs[0] = null
	game.step_four(game.config.doubles_serve_delay - DT, inputs)
	check.call(game.waiting, "AI takeover waits before serving")
	game.step_four(DT, inputs)
	game.step_four(game.serve_remaining, inputs)
	check.call(game.hitter == 0 and game.serving, "AI can serve from the host seat")
	inputs[1].action = &"serve"
	game.step_four(DT, inputs)
	var receiver := game.lineup.players[1]
	check.call(receiver.charging, "Receiver starts preparing")
	inputs[1] = null
	game.step_four(DT, inputs)
	check.call(
		not receiver.charging and receiver.top_speed == receiver.stats.motion.cpu_speed,
		"AI takeover cancels pending human charge"
	)
	game.reset_point()
	inputs = _players()
	game.step_four(2.0, inputs)
	check.call(
		game.waiting and receiver.top_speed == receiver.stats.motion.human_speed,
		"Returning players resume manual control"
	)
	for point in 11:
		game.board.award(0)
	inputs[3].action = &"serve"
	game.step_four(DT, inputs)
	check.call(game.board.winner == 0, "A lone serve does not start a rematch")

	var classic := Game.new(8, null, Board.Format.CLASSIC, 1, 0, Game.Kind.DOUBLES)
	for point in 21:
		classic.board.award(1)
	classic.step_four(DT, inputs)
	check.call(
		classic.score == [0, 0] and classic.board.games == [0, 1] and classic.server_id == 1,
		"An online player can advance to game two without losing the service rotation"
	)
