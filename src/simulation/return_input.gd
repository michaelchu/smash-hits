extends RefCounted

const Command := preload("res://src/simulation/player_command.gd")
const Footwork := preload("res://src/simulation/footwork.gd")
const ReturnTarget := preload("res://src/simulation/return_target.gd")


## Apply the return to the lineup's private command copy. A release can schedule
## a jump on this tick, which changes whether held directions steer or move.
static func prepare(
	feet: Footwork,
	command: Command,
	team: int,
	target: ReturnTarget,
	bird: Vector3,
	incoming: StringName,
	dt: float,
	new_press: bool
) -> void:
	# A swipe can change on the release sample itself. Snapshot it before
	# release_charge commits the shot and keep the other thumb free to move.
	var independent := is_finite(command.swipe_depth)
	if independent and feet.charging:
		_swipe(feet, command)
	_control(feet, command, bird, incoming, new_press)
	_time_jump(feet, target, dt)
	if independent:
		# A defensive swing starts on press, so keep reading its swipe.
		var defending := (
			feet.swing == &"hit" and not feet.charge_armed and command.action == &"hold"
		)
		if feet.charging or defending or command.action == &"release":
			_swipe(feet, command)
	else:
		_aim(feet, command, team)


## A vertical swipe picks the stroke, which keeps its natural depth.
static func _swipe(feet: Footwork, command: Command) -> void:
	feet.swing_aim = command.aim
	feet.swing_depth = 0.0
	if feet.charging or feet.swing == &"hit":
		feet.intent = _intent(feet, command.swipe_depth)


## A tap avoids the smash, a hold asks for one and a vertical swipe picks the
## soft or deep stroke. Swiping late can still disguise a held smash.
static func _intent(feet: Footwork, depth: float) -> Footwork.Intent:
	if depth > 0.0:
		return Footwork.Intent.CLEAR
	if depth < 0.0:
		return Footwork.Intent.DROP
	# A committed charge keeps the hold time measured at release.
	if feet.charge_time + Footwork.TIME_EPSILON >= feet.stats.motion.touch_smash_hold:
		return Footwork.Intent.SMASH
	return Footwork.Intent.PLACE


static func _control(
	feet: Footwork, command: Command, bird: Vector3, incoming: StringName, new_press: bool
) -> void:
	# A press starts preparation only on a live return. Holding a serve
	# through the opponent's shot cannot start a second stroke.
	if command.action in [&"mine", &"yours"]:
		command.action = &"hold" if feet.charging else &""
	if new_press and feet.charging and command.action not in [&"hold", &"release"]:
		feet.cancel_swing()
	match command.action:
		var action when Command.CHARGES.has(action):
			feet.begin_charge(
				command.movement,
				Command.CHARGES[action],
				bird,
				incoming,
				is_finite(command.swipe_depth)
			)
		&"release":
			feet.release_charge(bird, incoming)
			if feet.charge_armed:
				feet.approach = command.movement
		&"", &"hold":
			if (feet.swing == &"hit" or feet.pickup) and not feet.charge_armed:
				feet.try_rescue(bird, feet.approach, incoming)
		_:
			feet.prepare(command.action, command.aim, bird, command.movement, incoming)


static func _time_jump(feet: Footwork, target: ReturnTarget, dt: float) -> void:
	feet.jump_pending = false
	if feet.queue_age < 0 or feet.swing not in [&"hit", &"smash"]:
		return
	var wait := target.jump_wait(feet)
	if not is_finite(wait):
		return
	if wait > dt * 0.5:
		feet.jump_pending = true
	elif feet.jump():
		# Lock the attack so small reach changes cannot turn it into a clear.
		feet.swing = &"smash"
		feet.jump_error = absf(target.peak_offset() - feet.queue_age)


static func _aim(feet: Footwork, command: Command, team: int) -> void:
	# A jump can have a long delay between release and contact. Keep
	# steering the racket throughout that delay, including takeoff.
	var jumping := feet.jump_pending or (feet.airborne() and feet.swing == &"smash")
	if feet.charge_armed and not jumping:
		# A direction still held from aiming must not pull the player
		# away during an early release. A fresh direction can move them.
		if command.movement == feet.approach:
			command.movement = Vector2.ZERO
			command.sprint = false
		else:
			feet.approach = Vector2.ZERO
	elif feet.charging or feet.swing != &"":
		# Releasing the direction keys keeps the last jump target.
		if not jumping or command.aim != 0.0 or command.movement.y != 0.0:
			feet.swing_aim = command.aim
			feet.swing_depth = command.depth_aim(team)
		command.movement = Vector2.ZERO
		command.sprint = false
