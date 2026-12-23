extends SceneTree

## Exercise the actual host/join menu and court controller, on loopback only.
const Main := preload("res://scenes/game.tscn")
const App := preload("res://src/app/game.gd")
const DT := 1.0 / 120.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	quit(1)
	var host := _create()
	var guest := _create()
	for app: App in [host, guest]:
		app._choose(&"players", 1)
		app._choose(&"athlete", 1 if app == host else -1)
		app._choose(&"confirm_players", 1)
	host.lobby.port = 0
	host._choose(&"host", 1)
	host._choose(&"listen", 1)
	var pair := host.lobby.link as App.Lobby.Session
	if pair == null or pair.port <= 0:
		push_error("Could not bind the loopback test socket")
		return
	guest.lobby.port = pair.port
	guest._choose(&"join", 1)
	guest._choose(&"connect", 1)
	for tick in 500:
		host._physics_process(DT)
		guest._physics_process(DT)
		if host.mode == &"network" and guest.mode == &"network":
			break
	if host.court.frame.network_side != 0 or guest.court.frame.network_side != 1:
		push_error("Host and guest roles were not assigned")
		return
	for app: App in [host, guest]:
		if app.court.frame.near_pose.profile_id != 1 or app.court.frame.far_pose.profile_id != 8:
			push_error("Lobby did not apply both profiles")
			return
	_serve(host)
	var next := false
	for tick in 1000:
		if tick == 30:
			guest._pause()
		if tick == 44:
			guest._resume()
		if tick < 60 or tick >= 81:
			host.court._physics_process(DT)
		guest.court._physics_process(DT)
		if guest.court.simulation.score == [1, 0] and guest.court.frame.ready and not next:
			_serve(host)
			next = true
		if host.court.link == null or guest.court.link == null:
			push_error("Connection dropped during play")
			return
		if host.court.simulation.score == [2, 0] and guest.court.simulation.score == [2, 0]:
			break
	if host.court.simulation.score != [2, 0] or guest.court.simulation.score != [2, 0]:
		push_error("Peers did not agree after two serves")
		return
	host._pause()
	host._choose(&"home", 1)
	for tick in 1000:
		guest.court._physics_process(DT)
		if not guest.court.link:
			break
	if guest.menu.page != &"disconnected" or guest.court.link != null or host.lobby.link != null:
		push_error("Leaving a network match must release both courts")
		return
	host.free()
	guest.free()
	print("Loopback lobby, delayed commands, shared score, exit and disconnection passed")
	quit(0)


func _serve(host: App) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_SPACE
	for down in [true, false]:
		event.pressed = down
		host.court._unhandled_input(event)


func _create() -> App:
	var app := Main.instantiate() as App
	app.settings_path = ""
	app.career_path = ""
	root.add_child(app)
	app.court.set_sound(false)
	app._choose(&"multiplayer", 1)
	return app
