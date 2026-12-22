extends RefCounted

const Board := preload("res://src/simulation/scoreboard.gd")
const Config := preload("res://src/simulation/config.gd")


func run(check: Callable, _root: Window) -> bool:
	_classic(check)
	_decider(check, Board.new(), 21, 11)
	_decider(check, Board.new(Board.Format.FIFTEEN), 15, 8)
	_quick(check)
	_cap(check, Board.new(), 30)
	_cap(check, Board.new(Board.Format.FIFTEEN), 21)
	_cap(check, Board.new(Board.Format.QUICK), 15)
	_courts(check)
	return true


func _classic(check: Callable) -> void:
	var board := Board.new()
	check.call(
		board.score == [0, 0] and board.winner == -1 and not board.next_game(),
		"Match starts live and cannot skip a game"
	)
	check.call(
		not board.award(-1) and not board.award(2) and board.score == [0, 0],
		"Unknown sides cannot score"
	)
	for i in 20:
		board.award(0)
		board.award(1)
	board.award(1)
	check.call(board.score == [20, 21] and not board.game_over, "Deuce requires a two-point lead")
	board.award(1)
	check.call(
		board.game_over and board.games == [0, 1] and board.winner == -1,
		"A 22–20 win earns one game"
	)
	check.call(not board.award(0) and board.score == [20, 22], "Game score held until advancement")
	check.call(
		board.next_game() and board.server == 1 and board.score == [0, 0],
		"Game winner serves first at love-all"
	)
	for i in 21:
		board.award(1)
	check.call(
		board.winner == 1 and board.games == [0, 2] and not board.changed_ends,
		"Straight games end the match without a further switch"
	)
	check.call(
		board.history == [Vector2i(20, 22), Vector2i(0, 21)],
		"Each final score remains in side order"
	)
	check.call(
		not board.next_game() and not board.award(0) and board.score == [0, 21],
		"Match result is final"
	)
	board.restart(1)
	check.call(
		(
			board.score == [0, 0]
			and board.games == [0, 0]
			and board.history.is_empty()
			and board.winner == -1
			and not board.game_over
			and board.server == 1
			and not board.ends_swapped
			and not board.changed_ends
		),
		"Restart clears history, ends and result and accepts either first server"
	)


func _decider(check: Callable, board: Board, target: int, halfway: int) -> void:
	for side in 2:
		for i in target - 1:
			board.award(side)
		check.call(
			not board.game_over and board.ends_swapped == (side == 1),
			"No mid-game switch before a deciding game to %d" % target
		)
		board.award(side)
		check.call(
			board.game_over and board.changed_ends and board.ends_swapped == (side == 0),
			"Switch ends before game %d of a match to %d" % [side + 2, target]
		)
		check.call(
			board.next_game() and not board.changed_ends and board.server == side,
			"Advancing keeps service with the winner"
		)
	for i in halfway - 1:
		board.award(1)
	check.call(not board.ends_swapped, "No early switch in decider to %d" % target)
	board.award(1)
	check.call(
		board.changed_ends and board.ends_swapped and board.server == 1,
		"First to %d changes ends, retaining service" % halfway
	)
	for i in halfway:
		board.award(0)
	check.call(not board.changed_ends and board.ends_swapped, "Tying midway cannot switch twice")
	for i in target - halfway:
		board.award(0)
	check.call(
		board.winner == 0 and board.games == [2, 1] and board.history.size() == 3,
		"Decider to %d settles match" % target
	)


func _quick(check: Callable) -> void:
	var board := Board.new(Board.Format.QUICK)
	for i in 6:
		board.award(0)
	check.call(board.changed_ends and board.ends_swapped, "Quick changes ends at six")
	for i in 4:
		board.award(0)
	check.call(not board.game_over, "Ten is short in Quick")
	board.award(0)
	check.call(board.winner == 0 and board.games == [1, 0], "A single game wins Quick")


func _cap(check: Callable, board: Board, cap: int) -> void:
	for i in cap - 1:
		board.award(1)
		board.award(0)
	check.call(
		not board.game_over and board.score == [cap - 1, cap - 1],
		"Extended deuce continues until %d-all" % (cap - 1)
	)
	board.award(0)
	check.call(
		board.game_over and board.games == [1, 0] and board.score == [cap, cap - 1],
		"Winning by one is enough at the cap of %d" % cap
	)


func _courts(check: Callable) -> void:
	var c := Config.new()
	var board := Board.new()
	for server in 2:
		board.restart(server)
		for parity in 2:
			var direction := 1 if server == 0 else -1
			var server_x := direction if parity == 0 else -direction
			var receiver := 1 - server
			check.call(
				(
					board.service_sign(server) == server_x
					and board.service_sign(receiver) == -server_x
				),
				"Server %d, parity %d gives opposite service boxes" % [server, parity]
			)
			var start := Vector3(server_x, 0, direction * 4)
			check.call(
				(
					board.stance_in(start, server, c)
					and board.stance_in(-start, receiver, c)
					and not board.stance_in(start, receiver, c)
				),
				"Both players stand diagonally"
			)
			check.call(
				(
					board.service_in(-start, c)
					and not board.service_in(start, c)
					and not board.service_in(Vector3(server_x, 0, -direction * 4), c)
				),
				"Only the diagonally opposite service box counts"
			)
			board.award(server)
	board.restart()
	board.award(0)
	board.award(0)
	board.award(1)
	check.call(
		board.server == 1 and board.service_sign(1) == 1,
		"Service changes to the receiver's odd score at 2–1"
	)
	board.restart()
	check.call(
		board.service_in(Vector3(-2.59, 0, -6.70), c), "Back singles corner is in for service"
	)
	check.call(
		board.service_in(Vector3(0.02, 0, -1.98), c), "Whole centre stripe and short line count"
	)
	check.call(not board.service_in(Vector3(0.021, 0, -3), c), "Beyond centre paint is a fault")
	check.call(not board.service_in(Vector3(-1, 0, -1.979), c), "One millimetre short is a fault")
	check.call(Board.singles_in(Vector3(2.59, 0, 0.01), 0, c), "Short and wide rally landing is in")
	check.call(not Board.singles_in(Vector3(2.591, 0, 2), 0, c), "Doubles alley is out")
	check.call(not Board.singles_in(Vector3(0, 0, -6.701), 1, c), "Beyond back line is out")
	check.call(not Board.singles_in(Vector3.ZERO, 1, c), "Landing under the net never crossed")
	for p: Vector3 in [
		Vector3(0.02, 0, 4),
		Vector3(2.55, 0, 4),
		Vector3(1, 0, 2.02),
		Vector3(1, 0, 6.66),
	]:
		check.call(not board.stance_in(p, 0, c), "Foot on boundary paint at %s is illegal" % p)
	check.call(
		(
			board.stance_in(Vector3(0.021, 0, 2.021), 0, c)
			and board.stance_in(Vector3(2.549, 0, 6.659), 0, c)
		),
		"Foot just inside the paint is legal"
	)
