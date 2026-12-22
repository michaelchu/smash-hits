extends SceneTree

## Run in a window with --disable-vsync --audio-driver Dummy. This
## deliberately includes first-use rendering and the complete title.
const App := preload("res://src/app/game.gd")
const Main := preload("res://scenes/game.tscn")
var app: App


func _initialize() -> void:
	call_deferred("_run")


func _elapsed(start: int) -> float:
	return (Time.get_ticks_usec() - start) * 0.001


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Startup timing needs a visible rendering window.")
		quit(1)
		return
	var start := Time.get_ticks_usec()
	app = Main.instantiate()
	app.settings_path = ""
	app.career_path = ""
	root.add_child(app)
	print(
		(
			"Engine before scene %.1f ms, setup including initial court %.1f ms"
			% [start * 0.001, _elapsed(start)]
		)
	)
	await RenderingServer.frame_post_draw
	print("First title draw at %.1f ms" % _elapsed(0))
	var valid := app.menu.page == &"home" and not app.court.is_physics_processing()
	for mode: StringName in [&"singles", &"doubles"]:
		app._choose(mode, 1)
		for i in 24:
			await process_frame
		start = Time.get_ticks_usec()
		app._choose(&"start", 1)
		await RenderingServer.frame_post_draw
		print("Start match to first %s draw %.1f ms" % [mode, _elapsed(start)])
		valid = valid and app.court.frame.ready and app.mode == mode and not app.menu.visible
		for i in 15:
			await process_frame
		app._home()
		for i in 15:
			await process_frame
	print("Startup and transitions ", "PASS" if valid else "FAIL")
	quit(0 if valid else 1)
