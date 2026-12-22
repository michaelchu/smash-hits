extends RefCounted

enum Outcome { LIVE, NET, SHORT, DOWN, OUT, SERVICE, RECEIVER_FAULT }

const Config := preload("res://src/simulation/config.gd")
const Board := preload("res://src/simulation/scoreboard.gd")
const MAX_SERVE_HEIGHT := 1.15
const SHUTTLE_LENGTH := 0.09


static func court_landing(
	point: Vector3, receiver: int, board: Board, serving: bool, config: Config
) -> Outcome:
	if landing(point.z, receiver) == Outcome.SHORT:
		return Outcome.SHORT
	if serving and not board.service_in(point, config):
		return Outcome.SERVICE
	if not board.landing_in(point, receiver, config):
		return Outcome.OUT
	return Outcome.DOWN


static func landing(z: float, receiver: int) -> Outcome:
	# The human receives on +Z. A shot that never made it across is a fault.
	var landed_across := z > 0.0 if receiver == 0 else z < 0.0
	return Outcome.DOWN if landed_across else Outcome.SHORT


static func winner(result: Outcome, receiver: int) -> int:
	assert(result != Outcome.LIVE)
	return 1 - receiver if result in [Outcome.DOWN, Outcome.RECEIVER_FAULT] else receiver
