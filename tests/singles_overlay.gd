extends RefCounted

const Court := preload("res://src/app/match_controller.gd")
const Match := preload("res://src/simulation/match.gd")
const Keys := preload("res://tests/scene.gd")
const DT := 1.0 / 120.0


func run(check: Callable, root: Window) -> bool:
	var court := preload("res://scenes/matches/singles.tscn").instantiate() as Court
	court.set_sound(false)
	root.add_child(court)
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F8
	event.pressed = true
	court._unhandled_input(event)
	if not OS.is_debug_build():
		check.call(not court.view.singles_overlay, "A release game omits the tactical inspector")
		court.free()
		return true
	var overlay := court.view.singles_overlay
	event.echo = true
	court._unhandled_input(event)
	event.echo = false
	Keys.new()._tap(court, KEY_SPACE)
	for tick in 80:
		court._physics_process(DT)
	check.call(
		overlay == court.view.singles_overlay and overlay.visible, "F8 shows singles AI once"
	)
	var ai := court.simulation.lineup.controllers[1]
	var plan := overlay.plan
	check.call(
		(
			plan.state == ai.singles.state
			and plan.intent == ai.singles.intent
			and plan.tendency == ai.singles.tendency
			and plan.shot == String(ai.planned_shot).capitalize()
			and plan.target == ai.singles.target
			and plan.recovery == ai.recovery_target
			and plan.interception == ai.interception
		),
		"The singles inspector copies the CPU's plan"
	)
	check.call(overlay._points.size() == 3, "Inspector handles all three targets")
	for kind: StringName in [&"half_smash", &"fast_drop", &"attack_clear"]:
		var name := String(kind).replace("_", " ").to_upper()
		check.call(overlay.measure(name, 14, overlay.bold) <= 120, "HUD fits " + name)
	check.call(court.start_replay() and not overlay.visible, "Hide AI targets in replay")
	court.stop_replay()
	court.restart()
	check.call(overlay.visible and court.frame.ready, "Restart restores the AI inspector")
	court._unhandled_input(event)
	check.call(not court.view.singles_overlay, "F8 hides the singles AI inspector")
	var game := Match.new()
	court.start(game, Court.Training.new(game))
	court._unhandled_input(event)
	check.call(not court.view.singles_overlay, "No AI inspection key during drills")
	court.start(Match.new(11, null, Match.Board.Format.QUICK, 1, 0, Match.Kind.VERSUS))
	court._unhandled_input(event)
	check.call(not court.view.singles_overlay, "No AI inspection key in versus")
	court.free()
	return true
