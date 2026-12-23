extends RefCounted

const Game := preload("res://src/simulation/match.gd")
const Builder := preload("res://src/app/frame_builder.gd")
const Frame := preload("res://src/presentation/match_frame.gd")
const Athlete := preload("res://src/presentation/athlete.gd")
const DT := 1.0 / 120.0


func run(check: Callable, root: Window) -> bool:
	_paired_aim(check)
	_tactics(check)
	_movement_grace(check)
	for far: bool in [false, true]:
		var actor := Athlete.new(Athlete.Art.GOLD if far else Athlete.Art.MINT, far)
		root.add_child(actor)
		for short: bool in [false, true]:
			for id: int in [1, 3]:
				_serve(check, actor, far, short, id)
		actor.free()
	var game := Game.new()
	game.step(0.12, Vector2.ZERO, 1, &"serve")
	game.restart()
	game.step(0.5, Vector2.ZERO, 0, &"")
	check.call(
		game.waiting and game.serve_remaining == 0 and game.strokes == 0,
		"Restart cancels pending service"
	)
	return true


func _tactics(check: Callable) -> void:
	for kind in [Game.Kind.SINGLES, Game.Kind.DOUBLES]:
		var game := Game.new(11, null, Game.Board.Format.QUICK, 2, 0, kind)
		game.board.restart(1)
		game.reset_point()
		var seat := game.lineup.assigned
		var doubles: bool = kind == Game.Kind.DOUBLES
		var depth := game.lineup.players[seat].position.z
		var history := game.service
		var base := history.adjustment(seat, depth, 2, doubles)
		history.returned_short(seat, depth, &"smash")
		check.call(
			history.adjustment(seat, depth, 2, doubles) > base and history.pressure[seat ^ 2] == 0,
			"Aggressive short returns encourage flicks against that receiver"
		)
		for i in 4:
			history.launched(1, true, false)
		check.call(
			history.adjustment(seat, depth, 2, doubles) > base + game.config.flick_weights.z,
			"Repeated shorts encourage a change of length"
		)
		game.config.flick_weights = Vector3(0, 0, 1)
		game.step(DT, Vector2.ZERO, 0, &"serve")
		game.step(game.serve_remaining, Vector2.ZERO, 0, &"")
		var landing := game.lineup.target.landing
		check.call(
			(
				game.serving
				and game.flicking()
				and game.board.service_in(landing, game.config)
				and landing.z > game.config.serve.x
			),
			"CPU flick lands deep in the diagonal service box"
		)
		check.call(
			(
				Game.Service.choose(0.99, 0.3, 0.8, history.adjustment(seat, depth, 2, doubles))
				!= &"flick"
			),
			"No consecutive flicks"
		)
		game.restart()
		check.call(
			game.service.pressure == Vector4.ZERO and game.service.sequence == Vector2i.ZERO,
			"Restart clears service history"
		)


func _serve(check: Callable, actor: Athlete, far: bool, short: bool, id: int) -> void:
	var game := Game.new(
		11,
		null,
		Game.Board.Format.QUICK,
		1,
		0,
		Game.Kind.VERSUS,
		Game.Lineup.Pair.OPEN,
		PackedInt32Array([id, id])
	)
	game.board.restart(int(far))
	game.reset_point()
	var hand := -1.0 if game.lineup.players[int(far)].stats.left else 1.0
	var racket := int(hand > 0)
	var frame := Frame.new()
	var idle := Game.Command.new()
	var action := Game.Command.new(Vector2.ZERO, 0.65, &"drop" if short else &"serve")
	var ticks := 18 if short else 48
	var kit := actor.kit
	var label := "short=%s far=%s hand=%d" % [short, far, hand]
	var held_error := 0.0
	var ready := Vector3.ZERO
	for tick in range(0, ticks + 50):
		if tick > 0:
			game.step_pair(DT, idle if far else action, action if far else idle)
			action = Game.Command.new()
			if tick == 2:
				action = Game.Command.new(Vector2.ZERO, -1.0, &"serve" if short else &"drop")
		frame.capture(game, "")
		var pose := frame.far_pose if far else frame.near_pose
		actor.sync(
			frame.position_of(int(far)), frame.bird, frame.velocity, 0 if tick == 0 else DT, pose
		)
		var centre := kit.racket.global_transform * (Vector3.UP * Athlete.Kit.GRIP_TO_CENTRE)
		var free := kit.palms[1 - racket].global_position
		var stance := kit.shoes[racket].position.z - kit.shoes[1 - racket].position.z
		if tick == 0:
			ready = frame.bird
			check.call(
				(
					stance < -0.15
					and centre.distance_to(ready) < 0.12
					and kit.racket.basis.y.x * hand < -0.75
				),
				"Compact low hold " + label
			)
		if tick < ticks and pose.preparation <= (0.79 if short else 0.45):
			var feathers := frame.bird + frame.held_axis.normalized() * 0.14
			held_error = maxf(held_error, free.distance_to(feathers))
		if tick == ticks - 1:
			check.call(
				(
					not frame.live
					and game.strokes == 0
					and game.velocity == Vector3.ZERO
					and game.serve_aim == 0.65
				),
				"Wait for contact and retain initial aim " + label
			)
		if tick == ticks:
			check.call(
				(
					frame.live
					and game.strokes == 1
					and pose.short_serve == short
					and frame.bird.distance_to(centre) < 0.005
					and pose.contact == frame.bird
				),
				"String bed meets cork on launch " + label
			)
			check.call(
				held_error < 0.085 and free.distance_to(frame.bird) > 0.2,
				"Feathers held until release " + label + " error=%f" % held_error
			)
			check.call(stance < -0.15 if short else stance > 0.35, "Correct front foot " + label)
		if tick == ticks + 17:
			check.call(
				centre.y < 1.5 if short else centre.y > 1.8, "Distinct follow-through " + label
			)
	check.call(actor._service.weight == 0.0, "Recover from service " + label)


func _paired_aim(check: Callable) -> void:
	for kind in [Game.Kind.VERSUS, Game.Kind.DOUBLES]:
		var game := Game.new(11, null, Game.Board.Format.QUICK, 1, 0, kind)
		game.board.restart(1)
		if kind == Game.Kind.DOUBLES:
			game.score[1] = 1
		game.reset_point()
		var server := game.server_id
		var commands: Array[Game.Command] = [
			Game.Command.new(), Game.Command.new(), Game.Command.new(), Game.Command.new()
		]
		commands[server].action = &"serve"
		for tick in 65:
			if tick == 1:
				commands[server] = Game.Command.new(Vector2.DOWN, 1, &"hold")
				commands[0].action = &"release"
			if kind == Game.Kind.DOUBLES:
				game.step_four(DT, commands)
			else:
				game.step_pair(DT, commands[0], commands[1])
		var builder := Builder.new(game)
		var replay := Builder.Replay.new()
		var link: Builder.Session = (
			Builder.Four.new()
			if kind == Game.Kind.DOUBLES
			else preload("res://src/network/session.gd").new()
		)
		link.side = 0
		check.call(
			not builder.capture(replay, null, link, false, true).charging,
			"Opponent cannot preview a network serve"
		)
		link.side = server
		var frame := builder.capture(replay, null, link, false, true)
		var target := frame.charge_target
		var limit := (
			game.config.long_service if kind == Game.Kind.DOUBLES else game.config.half_length
		)
		check.call(
			(
				frame.aiming_serve
				and frame.charge_ready
				and target.z > game.config.serve.x
				and target.z < limit
			),
			"Far server can aim deep within the service box"
		)
		if kind == Game.Kind.VERSUS:
			check.call(
				builder.capture(replay, null, null, false, true).charge_key == "ENTER",
				"Shared Player 2 sees Enter"
			)
		game.restart()
		check.call(
			game.serve_input == Game.ServeInput.LOCKED and game.serve_depth == 0,
			"Restart clears held service"
		)


func _movement_grace(check: Callable) -> void:
	for action: StringName in [&"serve", &"charge_drop"]:
		var game := Game.new()
		game.cpu_enabled = false
		var start := game.human
		var aim := Vector2(-1, -1).normalized()
		game.step(DT, Vector2.ZERO, 0, action)
		game.step(DT, aim, -1, &"hold")
		game.step(game.serve_remaining, aim, -1, &"release")
		game.step(0.15, aim, -1, &"")
		check.call(
			game.serving and game.human == start, "Held diagonal does not move server after contact"
		)
		game.step(0.06, aim, -1, &"")
		check.call(
			game.human.z < start.z and game.human.x < start.x,
			"Continued movement resumes after grace"
		)
		game.restart()
		game.step(DT, Vector2.ZERO, 0, action)
		game.step(DT, Vector2.UP, 0, &"hold")
		game.step(game.serve_remaining, Vector2.UP, 0, &"release")
		game.step(DT, Vector2(1, -1).normalized(), 1, &"")
		check.call(
			game.human.x > start.x and game.human.z == start.z,
			"New side step is immediate even with W held"
		)
		game.step(DT, Vector2.ZERO, 0, &"")
		game.step(DT, Vector2.UP, 0, &"")
		check.call(game.human.z < start.z, "Repressing the original direction moves immediately")
