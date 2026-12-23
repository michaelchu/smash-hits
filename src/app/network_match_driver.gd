extends RefCounted

## Poll before sampling input. A rematch replaces the game before its first sample.
const Session := preload("res://src/network/session_base.gd")
const Four := preload("res://src/network/four_session.gd")
const Simulation := preload("res://src/simulation/match.gd")
const Command := preload("res://src/simulation/player_command.gd")
const SINGLES_STALL := 0.15
const DOUBLES_STALL := 0.25
var stalled := false
var _wait := 0.0


func poll(link: Session, dt: float) -> Simulation:
	var previous := link.round_id
	link.poll(dt)
	return link.create_match() if previous != link.round_id else null


func advance(
	link: Session, game: Simulation, dt: float, command: Command, present: Callable
) -> void:
	var ticks := link.tick(dt, game, command)
	if ticks:
		_wait = 0.0
		stalled = false
		present.call(dt * ticks)
		if link.catch_up_tick(dt, game):
			present.call(dt)
	elif link is Four:
		_wait += dt
		stalled = link.reconnecting or _wait >= DOUBLES_STALL
	elif link.stalled:
		_wait += dt
		stalled = _wait >= SINGLES_STALL
