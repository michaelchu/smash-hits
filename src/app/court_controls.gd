extends RefCounted

const Game := preload("res://src/simulation/match.gd")
const Session := preload("res://src/network/session_base.gd")
const Seats := preload("res://src/simulation/seats.gd")

var dual: bool
var swapped: bool
var _game: Game


func _init(game: Game, two_devices: bool, swap: bool) -> void:
	_game = game
	dual = two_devices
	swapped = swap


func return_seat(link: Session) -> int:
	if link:
		return link.side
	return _game.lineup.assigned if _game.local_second >= 0 else _game.receiver


func controls_return(seat: int) -> bool:
	return Seats.team_of(seat) == _game.receiver and _game.lineup.players[seat].human_controlled


func shared_device(seat: int, link: Session) -> int:
	if dual or link or (_game.kind != Game.Kind.VERSUS and _game.local_second < 0):
		return -1
	return device(seat, swapped)


static func device(seat: int, swap: bool) -> int:
	return int(seat != 0) ^ int(swap)
