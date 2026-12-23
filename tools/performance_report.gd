extends SceneTree

## Run with --headless for CPU timing, or --audio-driver Dummy for graphics.
## Optional arguments after -- are --hz=60, --hz=120, --runs=N and --check.
const SceneTest := preload("res://tests/scene.gd")
const Game := preload("res://src/simulation/match.gd")
const Human := preload("res://src/controllers/human.gd")
const Court := preload("res://src/app/match_controller.gd")
const SINGLES := "res://scenes/matches/singles.tscn"
const SIZE := Vector2i(1280, 800)
const TICKS := 1040 + SceneTest.SERVE_TICKS
const RATE := 120
const DT := 1.0 / RATE
const SIM_MS := 0.5
const SCENE_MS := 2.0


class Samples:
	var ticks := PackedInt64Array()
	var frames := PackedInt64Array()
	var calls: Array[int] = []
	var primitives: Array[int] = []


var _graphics := false
var _hz := 60
var _runs := 3
var _check := false
var _within_budget := true
var _court: Court
var _game: Game
var _solo := Human.new()
var _held: Array = []


func _initialize() -> void:
	call_deferred("_run")


func _configure() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg == "--check":
			_check = true
		elif arg in ["--hz=60", "--hz=120"]:
			_hz = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--runs=") and arg.get_slice("=", 1).is_valid_int():
			_runs = arg.get_slice("=", 1).to_int()
		else:
			push_error("Unknown option %s" % arg)
			return false
	if _runs < 1 or _runs > 100 or Engine.physics_ticks_per_second != RATE:
		push_error("Expected 1 to 100 timed rallies and a 120 Hz project.")
		return false
	_graphics = DisplayServer.get_name() != "headless"
	if _graphics:
		for option in ["--fixed-fps", "--frame-delay", "--write-movie", "--disable-render-loop"]:
			if option in OS.get_cmdline_args():
				push_error("Remove %s for real-time frame measurements." % option)
				return false
		if RenderingServer.get_current_rendering_method() != "gl_compatibility":
			push_error("Select --rendering-method gl_compatibility.")
			return false
		root.size = SIZE
		Engine.max_fps = 0
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print(
		(
			"Godot %s  %s %s  %s"
			% [
				Engine.get_version_info().string,
				OS.get_name(),
				OS.get_version(),
				OS.get_processor_name()
			]
		)
	)
	print("One warmup + %d measured rallies, %d ticks each at %d Hz" % [_runs, TICKS, RATE])
	return true


func _run() -> void:
	if not _configure():
		quit(1)
		return
	var start := Time.get_ticks_usec()
	var scene := load(SINGLES) as PackedScene
	_court = scene.instantiate() as Court
	root.add_child(_court)
	_court.set_physics_process(false)
	_court.start(Game.new(SceneTest.RALLY_SEED))
	_game = _court.simulation
	print("Singles scene load and setup %.2f ms" % ((Time.get_ticks_usec() - start) * 0.001))
	if _graphics:
		print(
			(
				"%s  %s  %s  %dx%d  %d fps workload"
				% [
					RenderingServer.get_video_adapter_name(),
					RenderingServer.get_current_rendering_method(),
					RenderingServer.get_current_rendering_driver_name(),
					SIZE.x,
					SIZE.y,
					_hz
				]
			)
		)
	var valid := await _measure("Scene", SCENE_MS)
	_set_keys([])
	# Keep no strong references. The audio thread retires stopped voices
	# on its next mix, which can fall after a very fast headless run.
	var voices: Array[WeakRef] = []
	for player: AudioStreamPlayer in _court.find_children("*", "AudioStreamPlayer", true, false):
		if player.playing:
			voices.append(weakref(player.get_stream_playback()))
	_court.free()
	_court = null
	if valid and not _graphics:
		_game = Game.new(SceneTest.RALLY_SEED)
		valid = await _measure("Simulation", SIM_MS)
	var deadline := Time.get_ticks_msec() + 200
	for voice in voices:
		while voice.get_ref() and Time.get_ticks_msec() < deadline:
			await process_frame
	if not valid:
		quit(1)
		return
	print("Budget %s" % ("PASS" if _within_budget else "MISS"))
	quit(2 if _check and not _within_budget else 0)


func _measure(label: String, tick_limit: float) -> bool:
	var sample := Samples.new()
	for run in _runs + 1:
		var warmup := run == 0
		var data := Samples.new() if warmup else sample
		if not await _point(data):
			return false
		if warmup:
			_times(label + " warmup tick", data.ticks)
			if _graphics:
				_times("Graphics warmup frame", data.frames, 0.0, true)
	_times(label + " tick", sample.ticks, tick_limit)
	if _graphics:
		_times("Graphics frame", sample.frames, 1000.0 / _hz, true)
		print(
			(
				"Per frame  draw calls %d–%d  primitives %d–%d"
				% [
					sample.calls.min(),
					sample.calls.max(),
					sample.primitives.min(),
					sample.primitives.max()
				]
			)
		)
	if _court:
		print(
			(
				"Memory  Godot static %s  peak %s  renderer %s  textures %s  buffers %s"
				% [
					_mib(OS.get_static_memory_usage()),
					_mib(OS.get_static_memory_peak_usage()),
					_mib(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
					_mib(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
					_mib(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED))
				]
			)
		)
	return true


func _point(data: Samples) -> bool:
	if _court:
		_set_keys([KEY_R])
		_court._physics_process(DT)
		_set_keys([])
	else:
		_game.restart()
	var per_frame := 2 if _hz == 60 else 1
	if _graphics:
		# Align the first interval with a real engine frame after the restart.
		await process_frame
	var camera := root.get_camera_3d()
	var transform := camera.global_transform if camera else Transform3D.IDENTITY
	var first_draw := Engine.get_frames_drawn()
	var previous := Time.get_ticks_usec()
	for tick in TICKS:
		if SceneTest.RALLY.has(tick):
			_set_keys(SceneTest.RALLY[tick])
		data.ticks.append(_tick())
		if _graphics and (tick + 1) % per_frame == 0:
			await process_frame
			var now := Time.get_ticks_usec()
			data.frames.append(now - previous)
			previous = now
			data.calls.append(
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			)
			data.primitives.append(
				int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			)
	if (
		_game.score != [1, 0]
		or _game.strokes != 7
		or absf(_game.point_contact.z + 5.9) > 0.02
		or _game.point_contact.x <= 2.0
		or _game.point_contact.x >= 2.59
	):
		push_error("Rally diverged. Expected seven strokes and a 1–0 finish in the rear court.")
		return false
	if (
		_court
		and (not camera or camera != root.get_camera_3d() or transform != camera.global_transform)
	):
		push_error("Expected the fixed singles camera for the entire rally.")
		return false
	if _graphics:
		var size := Vector2i(root.get_texture().get_size())
		var drawn := Engine.get_frames_drawn() - first_draw
		if drawn * per_frame != TICKS or size != SIZE or data.calls.min() == 0:
			push_error(
				(
					"Invalid render sample. Drew %d frames at %s with up to %d calls."
					% [drawn, size, data.calls.max()]
				)
			)
			return false
	return true


func _tick() -> int:
	if _court:
		var start := Time.get_ticks_usec()
		_court._physics_process(DT)
		return Time.get_ticks_usec() - start
	var move := _solo.movement()
	var aim := _solo.aim()
	var action := _solo.take_action()
	var sprint := Human.auto_sprint(_game.human_feet, move)
	var start := Time.get_ticks_usec()
	_game.step(DT, move, aim, action, sprint)
	return Time.get_ticks_usec() - start


func _set_keys(next: Array) -> void:
	for pressed in [false, true]:
		for code: int in next if pressed else _held:
			var event := InputEventKey.new()
			event.physical_keycode = code
			event.pressed = pressed
			if not _court:
				_solo.capture(event)
			Input.parse_input_event(event)
		Input.flush_buffered_events()
	_held = next


func _times(label: String, values: PackedInt64Array, budget := 0.0, frames := false) -> void:
	var total := 0
	var worst := 0
	for index in values.size():
		total += values[index]
		if values[index] > values[worst]:
			worst = index
	values.sort()
	var count := values.size()
	var mean := total * 0.001 / count
	var median := values[ceili(0.50 * count) - 1] * 0.001
	var p95 := values[ceili(0.95 * count) - 1] * 0.001
	var p99 := values[ceili(0.99 * count) - 1] * 0.001
	var note := ""
	if budget > 0.0:
		var passed := mean <= budget and p95 <= budget and p99 <= 1.5 * budget
		_within_budget = _within_budget and passed
		note = "  %s (%.3f ms)" % ["PASS" if passed else "MISS", budget]
	if frames and budget > 0.0:
		var late := count - values.bsearch(floori(1000.0 * budget), false)
		note += "  %.1f fps  %d over budget" % [1000.0 / mean, late]
	var tick := worst * (2 if frames and _hz == 60 else 1) % TICKS
	print(
		(
			"%s  n=%d  mean %.3f  p50 %.3f  p95 %.3f  p99 %.3f  max %.3f ms at tick %d%s"
			% [label, count, mean, median, p95, p99, values[-1] * 0.001, tick, note]
		)
	)


func _mib(bytes: float) -> String:
	return "%.1f MiB" % (bytes / 1048576.0) if bytes > 0.0 else "n/a"
