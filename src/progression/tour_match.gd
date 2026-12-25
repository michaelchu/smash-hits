extends RefCounted

## Off-court matches share the live scoreboard. Only the rally outcome is sampled.
const Board := preload("res://src/simulation/scoreboard.gd")
const Roster := preload("res://src/players/roster.gd")
const STAT := Roster.Profile.Stat
const SIZE := 64
const ROUNDS := ["Round of 64", "Round of 32", "Round of 16", "Quarterfinal", "Semifinal", "Final"]
const LABELS := ["R64", "R32", "R16", "QF", "SF", "F"]
const POINTS := [2, 4, 6, 10, 20, 40]
# One seed per eighth, with the top two in opposite halves.
const SEEDS := [0, 63, 31, 32, 16, 47, 48, 15]


static func rating(id: int) -> float:
	if Roster.Teams.valid(id):
		return (
			(Roster.player(id).overall() + Roster.player(id ^ 1).overall()) * 0.5
			+ (Roster.Teams.chemistry(id) - 80) * 0.15
		)
	return Roster.player(id).overall()


static func _attribute(id: int, stat: int) -> float:
	var value := Roster.player(id).ratings[stat]
	if Roster.Teams.valid(id):
		return (value + Roster.player(id ^ 1).ratings[stat]) * 0.5
	return value


static func simulate(a: int, b: int, mode: Board.Format, rng: RandomNumberGenerator) -> Board:
	var board := Board.new(mode)
	var edge := rating(a) - rating(b)
	var endurance := _attribute(a, STAT.STAMINA) - _attribute(b, STAT.STAMINA)
	var rallies := 0
	while board.winner < 0:
		if board.game_over:
			board.next_game()
		var late := minf(1.0, rallies / 40.0)
		var chance := clampf(0.5 + edge * 0.005 + late * endurance * 0.001, 0.3, 0.7)
		board.award(0 if rng.randf() < chance else 1)
		rallies += 1
	return board


static func scoreline(board: Board) -> String:
	var games := PackedStringArray()
	for game in board.history:
		games.append("%d–%d" % [game[board.winner], game[1 - board.winner]])
	return ", ".join(games)
