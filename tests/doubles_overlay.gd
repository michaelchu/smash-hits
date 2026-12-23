extends RefCounted

const Court := preload("res://src/app/match_controller.gd")
const Match := preload("res://src/simulation/match.gd")
const Keys := preload("res://tests/scene.gd")
const DT := 1.0 / 120.0


func run(check: Callable, root: Window) -> bool:
	var court := preload("res://scenes/matches/singles.tscn").instantiate() as Court
	court.set_sound(false)
	root.add_child(court)
	var key := InputEventKey.new()
	key.keycode = KEY_F8
	key.pressed = true
	court._unhandled_input(key)
	check.call(court.view.overlay == null, "Singles ignores the doubles inspection key")
	var game := Match.new(11, null, Match.Board.Format.QUICK, 1, 0, Match.Kind.DOUBLES)
	court.start(game)
	court._unhandled_input(key)
	if not OS.is_debug_build():
		check.call(court.view.overlay == null, "Release builds omit the doubles overlay")
		court.free()
		return true
	var overlay := court.view.overlay
	key.echo = true
	court._unhandled_input(key)
	key.echo = false
	Keys.new()._tap(court, KEY_SPACE)
	for tick in 20 + roundi(game.config.service_windup.y / DT):
		court._physics_process(DT)
	check.call(court.view.overlay == overlay and overlay.visible, "F8 toggles once per press")
	var plan := overlay.plan
	check.call(
		overlay._owner == game.lineup.assigned and overlay._owner == game.board.receiver_id(),
		"The inspector marks the legal returner during service"
	)
	for id in 4:
		check.call(
			(
				plan.formations[id % 2] == game.lineup.formation_name(id % 2)
				and plan.roles[id] == game.lineup.role_name(id)
				and plan.targets[id] == game.lineup.cover_target(id)
				and overlay._goals[id].is_finite()
			),
			"The inspector projects the copied assignment for player %d" % id
		)
	check.call(court.start_replay() and not overlay.visible, "Replay hides the live tactics")
	court.stop_replay()
	court.restart()
	check.call(overlay.visible and court.frame.ready, "Restart displays the next service plan")
	court._unhandled_input(key)
	check.call(court.view.overlay == null, "F8 removes the overlay")
	court.free()
	return true
