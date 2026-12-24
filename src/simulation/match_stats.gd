extends RefCounted

## Rows contain the totals for sides 0 and 1, regardless of changes of ends.
enum Metric { WINNERS, FORCED, UNFORCED, WIDE, LONG, NET, MISREAD, FAULTS }
const Rules := preload("res://src/simulation/rules.gd")
const Board := preload("res://src/simulation/scoreboard.gd")
const Config := preload("res://src/simulation/config.gd")
const Doubles := preload("res://src/simulation/doubles.gd")

var totals: Array[Vector2i] = []
var pressured := false


func _init() -> void:
	totals.resize(Metric.size())
	totals.fill(Vector2i.ZERO)


func returned(team: int, forced: bool, played_out: bool) -> void:
	pressured = forced
	if played_out:
		totals[Metric.MISREAD][team] += 1


func finish(
	result: Rules.Outcome,
	receiver: int,
	point: Vector3,
	board: Board,
	config: Config,
	left_in: bool
) -> void:
	var loser := 1 - Rules.winner(result, receiver)
	if result == Rules.Outcome.DOWN:
		if left_in:
			totals[Metric.MISREAD][receiver] += 1
			totals[Metric.UNFORCED][receiver] += 1
		else:
			totals[Metric.WINNERS][1 - receiver] += 1
		return
	if result in [Rules.Outcome.SERVICE, Rules.Outcome.RECEIVER_FAULT]:
		totals[Metric.FAULTS][loser] += 1
		return
	totals[Metric.FORCED if pressured else Metric.UNFORCED][loser] += 1
	if result == Rules.Outcome.NET:
		totals[Metric.NET][loser] += 1
	elif result == Rules.Outcome.OUT:
		var width := config.doubles_half_width if board is Doubles else config.half_width
		var wide := absf(point.x) > width + Board.LINE_EPSILON
		totals[Metric.WIDE if wide else Metric.LONG][loser] += 1


func sync_state() -> Array:
	return [totals, pressured]
