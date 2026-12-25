extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# Default to failure if a script error interrupts a suite.
	quit(1)
	for path: String in [
		"res://tests/flight.gd",
		"res://tests/profiles.gd",
		"res://tests/contacts.gd",
		"res://tests/footwork.gd",
		"res://tests/shots.gd",
		"res://tests/auto_hit.gd",
		"res://tests/keyboard_aim.gd",
		"res://tests/aim_depth.gd",
		"res://tests/charge_forecast.gd",
		"res://tests/charge.gd",
		"res://tests/gestures.gd",
		"res://tests/defense.gd",
		"res://tests/scoreboard.gd",
		"res://tests/doubles.gd",
		"res://tests/doubles_strategy.gd",
		"res://tests/doubles_tactics.gd",
		"res://tests/doubles_overlay.gd",
		"res://tests/teams.gd",
		"res://tests/network.gd",
		"res://tests/versus.gd",
		"res://tests/match_rules.gd",
		"res://tests/tactics.gd",
		"res://tests/lines.gd",
		"res://tests/singles_strategy.gd",
		"res://tests/singles_movement.gd",
		"res://tests/singles_variations.gd",
		"res://tests/singles_overlay.gd",
		"res://tests/rallies.gd",
		"res://tests/timing.gd",
		"res://tests/scene.gd",
		"res://tests/return_guide.gd",
		"res://tests/shuttle_view.gd",
		"res://tests/athlete.gd",
		"res://tests/racket_contact.gd",
		"res://tests/service.gd",
		"res://tests/replay.gd",
		"res://tests/training.gd",
		"res://tests/progression.gd",
		"res://tests/title_stage.gd",
		"res://tests/app.gd",
		"res://tests/phone.gd",
		"res://tests/audio.gd",
	]:
		var suite: Script = load(path)
		if not suite or not suite.can_instantiate():
			return
		if suite.new().run(check, root) != true:
			return
	print("%d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 and checks > 0 else 1)


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)
