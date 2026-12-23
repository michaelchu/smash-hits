extends RefCounted

const Stage := preload("res://src/presentation/title_stage.gd")
const MatchView := preload("res://src/presentation/match_view.gd")
const Frame := preload("res://src/presentation/match_frame.gd")
const Game := preload("res://src/simulation/match.gd")


func run(check: Callable, root: Window) -> bool:
	var game := Game.new()
	var frame := Frame.new()
	frame.capture(game, "")
	var view := MatchView.new()
	root.add_child(view)
	view.setup(game.config)
	view.sync(frame, 0.0)
	var stage := Stage.new()
	var actor := view._actors._human
	var kit := actor.kit
	var before := actor.transform
	var serve := kit.racket.global_transform
	var layer := kit.skin.layers
	var mask := view.light.light_cull_mask
	var energy := view.light.light_energy
	var children := view.get_child_count()
	var rigs := view.find_children("*", "Skeleton3D", true, false)
	stage.enter(view)
	var camera := root.get_camera_3d()
	check.call(
		camera != view.camera and view.find_children("*", "Skeleton3D", true, false) == rigs,
		"Title camera reuses the existing players"
	)
	check.call(
		(
			not view._hud.visible
			and not view._actors._cpu.visible
			and not view._actors._shuttle.visible
			and not view._actors._marker.visible
			and not view._court._service_box.visible
		),
		"Title clears gameplay overlays and the rival"
	)
	var size := root.get_visible_rect().size
	var ready := kit.head.global_position
	var movement := 0.0
	var framed := true
	for tick in 80:
		stage.animate(0.1)
		var eyes := kit.head.global_transform * Vector3(0, 0.123, -0.163)
		var face := camera.unproject_position(eyes) / size
		framed = framed and face.x > 0.68 and face.x < 0.78 and face.y > 0.2 and face.y < 0.43
		for point in 16:
			var angle := TAU * point / 16
			var edge := Vector3(0.135 * cos(angle), 0.515 + 0.17 * sin(angle), 0)
			var rim := camera.unproject_position(kit.racket.global_transform * edge) / size
			framed = framed and rim.x > 0.47 and rim.x < 0.70 and rim.y > 0.035 and rim.y < 0.44
		movement = maxf(movement, kit.head.global_position.distance_to(ready))
	check.call(framed, "Face and entire racket rim stay clear of the left menu throughout the idle")
	check.call(movement > 0.003 and movement < 0.055, "Title breathes with a subtle weight shift")
	for id in [0, 3, 1, 0]:
		stage.select_player(false, id)
		var index := 1 - kit._off_hand
		var connected := true
		for tick in 32:
			stage.animate(0.1)
			var wrist := kit.forearms[index].transform * (Vector3.DOWN * Stage.Athlete.FOREARM)
			connected = (
				connected
				and wrist.distance_to(kit.racket.position) < 0.001
				and kit.palms[index].transform.is_equal_approx(kit.racket.transform)
				and kit.thumbs[index].position.distance_to(wrist) < 0.06
			)
		check.call(connected, "Title hand follows the wrist and handle for profile %d" % id)
	stage.leave()
	view.sync(frame, 0.0)
	check.call(
		(
			root.get_camera_3d() == view.camera
			and view.get_child_count() == children
			and view.light.light_cull_mask == mask
			and view.light.light_energy == energy
			and kit.skin.layers == layer
		),
		"Leaving removes portrait effects and restores match lighting"
	)
	check.call(
		(
			actor.transform.is_equal_approx(before)
			and kit.racket.global_transform.is_equal_approx(serve)
			and view._hud.visible
			and view._actors._cpu.visible
			and view._actors._shuttle.visible
			and view._actors._marker.visible
			and view._court._service_box.visible
		),
		"First sync after the title restores the original service pose and HUD"
	)
	view._hud.hide()
	view.guide.show()
	stage.enter(view)
	stage.enter(view)
	stage.leave()
	stage.leave()
	check.call(
		not view._hud.visible and view.guide.visible and view.get_child_count() == children,
		"Repeated menu transitions respect the caller's visibility choices"
	)
	view.free()
	return true
