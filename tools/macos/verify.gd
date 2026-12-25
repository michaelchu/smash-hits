extends SceneTree

## Run this external script against the exported pack from an empty directory.
const Game := preload("res://src/app/game.gd")
const DT := 1.0 / 120.0


func _initialize() -> void:
	call_deferred("_check_pack")


func _check_pack() -> void:
	quit(1)
	var paths := OS.get_cmdline_user_args()
	for source in paths:
		var model := load("res://assets/models/" + source.get_file()) as PackedScene
		if not model:
			return
		var instance := model.instantiate()
		var has_mesh := not instance.find_children("*", "MeshInstance3D", true, false).is_empty()
		instance.free()
		if not has_mesh:
			return
	var splash := String(ProjectSettings.get_setting("application/boot_splash/image", ""))
	var logo := Image.new()
	if (
		not FileAccess.file_exists(splash)
		or logo.load_png_from_buffer(FileAccess.get_file_as_bytes(splash)) != OK
		or logo.get_size() != Vector2i(1280, 800)
	):
		push_error("Pack is missing the boot splash PNG.")
		return
	var scene := load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene
	var app := scene.instantiate() as Game
	app.settings_path = ""
	app.career_path = ""
	app.options.sound = false
	root.add_child(app)
	var court := app.court
	var home := app.menu.page == &"home" and not court.is_physics_processing()
	var models := (
		court.view._court.has_node("Court01")
		and court.find_children("*", "Skeleton3D", true, false).size() >= 2
	)
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	_serve(court)
	# A tap can produce a fast flick. Check the rally at the return itself.
	for tick in 190:
		court._physics_process(DT)
		if court.frame.strokes >= 2:
			break
	var live := not app.menu.visible and court.frame.live
	_press(KEY_T)
	_press(KEY_C)
	_press(KEY_P)
	var replay := (
		court.replay.active
		and court.replay.frozen
		and court.frame.strokes >= 2
		and court.view.camera.projection == Camera3D.PROJECTION_ORTHOGONAL
	)
	_press(KEY_T)
	_press(KEY_R)
	court._physics_process(DT)
	var reset := court.frame.ready and court.simulation.score == [0, 0]
	_home()
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	_serve(court)
	var doubles := (
		court.frame.doubles
		and court.frame.live
		and court.find_children("*", "Skeleton3D", true, false).size() == 4
	)
	_home()
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	_press(KEY_SPACE)
	court._physics_process(DT)
	var drill := court.frame.drill == 0 and court.frame.live and court.view.target.visible
	_home()
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	var careers := app.menu.page == &"careers"
	for step in 7:
		_press(KEY_ENTER)
	var season := app.menu.page == &"tour" and app.career.expanded and app.career.rank == 128
	_press(KEY_ENTER)
	var preview := app.menu.page == &"preview"
	_press(KEY_ENTER)
	var tour := careers and season and preview and court.competition and court.frame.ready
	_home()
	_press(KEY_UP)
	_press(KEY_UP)
	_press(KEY_ENTER)
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	_serve(court)
	var pair := court.frame.versus and court.frame.live and court.link == null
	app.free()
	var checks := {
		"title": home,
		"models": models,
		"rally": live,
		"replay": replay,
		"reset": reset,
		"doubles": doubles,
		"drill": drill,
		"tour": tour,
		"keyboard": pair
	}
	if not paths.is_empty() and not checks.values().has(false):
		print(
			(
				(
					"Packed game OK. Verified %d models, splash, title, singles, return, replay,"
					+ " restart, doubles, training, tour and shared keyboard."
				)
				% paths.size()
			)
		)
		quit(0)
	else:
		push_error("Pack check failed. %s" % [checks])


func _serve(court: Game.Court) -> void:
	_press(KEY_SPACE)
	# Advance through preparation before inspecting the live rally.
	for tick in ceili(court.simulation.config.service_windup.x / DT) + 1:
		court._physics_process(DT)
		if court.frame.live:
			break


func _home() -> void:
	_press(KEY_ESCAPE)
	_press(KEY_UP)
	_press(KEY_ENTER)


func _press(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
