extends RefCounted

const Game := preload("res://src/simulation/match.gd")
const Frame := preload("res://src/presentation/match_frame.gd")
const Athlete := preload("res://src/presentation/athlete.gd")
const DT := 1.0 / 120.0


func run(check: Callable, root: Window) -> bool:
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
