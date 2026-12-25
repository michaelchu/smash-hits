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
	new_press: bool,
	flight := Vector3.ZERO
) -> void:
	var smashed := feet.stats.motion.is_smash(incoming)
	feet.threat = flight if smashed else Vector3.ZERO
	feet.chasing = false
	if smashed and new_press:
		_early_defense(feet, command)
	# The stick and swipe can change on the release sample itself. Read them
	# before release_charge commits the shot.
	var touch := command.gesture != Command.Gesture.NONE
	if touch and feet.charging:
		feet.intent = _intent(feet, command.gesture)
		_steer(feet, command, team)
	_control(feet, command, bird, incoming, new_press)
	_time_jump(feet, target, dt)
	if touch:
		if command.action == &"release":
			feet.flicked = _flick(feet, command, incoming)
		_touch(feet, command, team)
	else:
		_aim(feet, command, team)


## A Hit held since just before the smash defends as it is struck. An older one
## stays spent, so holding Hit all rally cannot defend by itself.
static func _early_defense(feet: Footwork, command: Command) -> void:
	if command.action == &"hold" and feet.early_press <= feet.stats.motion.defense_early_press:
		command.action = &"serve"
	feet.early_press = INF


## Remember a Hit pressed while the shuttle is on its way to the opponent.
static func watch(feet: Footwork, command: Command, dt: float, new_press: bool) -> void:
	feet.early_press += dt
	if new_press and command.action != &"hold":
		feet.early_press = 0.0 if command.action == &"serve" else INF


## A run carried into a quick swipe keeps going, so a wide shot can still be
## chased. Replies to a smash stay mobile too.
static func _flick(feet: Footwork, command: Command, incoming: StringName) -> bool:
	return (
		command.gesture != Command.Gesture.HIT
		and feet.swing == &"hit"
		and not feet.charge_armed
		and not feet.pickup
		and not feet.stats.motion.is_smash(incoming)
		and _steering(feet, command.movement)
	)


## The right thumb picks the stroke and the stick aims it. Quick taps and
## defensive swings keep the feet moving. A hold or a swipe plants them.
static func _touch(feet: Footwork, command: Command, team: int) -> void:
	var jumping := _jumping(feet)
	var releasing := command.action == &"release"
	# A defensive swing starts on press, so keep reading its swipe.
	var defending := feet.swing == &"hit" and not feet.charge_armed and command.action == &"hold"
	if feet.charging or (feet.swing == &"hit" and (defending or releasing)):
		feet.intent = _intent(feet, command.gesture)
	var planted := false
	if (feet.charge_armed or feet.flicked) and not jumping:
		# Release locks the aim. A direction still held from aiming must not
		# pull the player away before contact, but a new one can.
		if releasing or (feet.held_aim != Vector2.ZERO and feet.carried == Vector2.ZERO):
			feet.carried = command.movement
		planted = not _steering(feet, command.movement)
	elif feet.charging or feet.swing != &"":
		_steer(feet, command, team)
		var chosen := command.gesture != Command.Gesture.HIT
		planted = (
			jumping or (feet.charging and (chosen or feet.charge_time >= feet.charge_threshold))
		)
	feet.steering = planted
	feet.held_aim = command.movement.sign() if planted else Vector2.ZERO
	if planted:
		command.movement = Vector2.ZERO
		command.sprint = false


static func _steer(feet: Footwork, command: Command, team: int) -> void:
	var jumping := _jumping(feet)
	if _steering(feet, command.movement):
		# Letting go of the stick keeps the last jump target.
		if not jumping or command.movement != Vector2.ZERO:
			feet.swing_aim = command.aim
			feet.swing_depth = command.depth_aim(team)
	elif not jumping:
		feet.swing_aim = 0.0
		feet.swing_depth = 0.0


## A run carried into the press is not an aim. Centring the stick or clearly
## changing its direction makes it one.
static func _steering(feet: Footwork, movement: Vector2) -> bool:
	var change := feet.stats.motion.touch_steer_change
	if movement == Vector2.ZERO or movement.distance_to(feet.carried) > change:
		feet.carried = Vector2.ZERO
	return feet.carried == Vector2.ZERO


# A jump can have a long delay between release and contact. Keep steering the
# racket throughout that delay, including takeoff.
static func _jumping(feet: Footwork) -> bool:
	return feet.jump_pending or (feet.airborne() and feet.swing == &"smash")


## A tap avoids the smash, a hold asks for one and a swipe picks the stroke.
## Swiping late can still disguise a held smash.
static func _intent(feet: Footwork, gesture: Command.Gesture) -> Footwork.Intent:
	match gesture:
		Command.Gesture.CLEAR:
			return Footwork.Intent.CLEAR
		Command.Gesture.DROP:
			return Footwork.Intent.DROP
		Command.Gesture.DRIVE:
			return Footwork.Intent.DRIVE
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
				command.gesture != Command.Gesture.NONE
			)
			feet.carried = command.movement
		&"release":
			feet.release_charge(bird, incoming)
			if feet.charge_armed:
				feet.approach = command.movement
			elif feet.threat != Vector3.ZERO and feet.swing == &"hit":
				feet.try_rescue(bird, feet.approach, incoming, command.movement)
		&"", &"hold":
			if (feet.swing == &"hit" or feet.pickup) and not feet.charge_armed:
				feet.try_rescue(bird, feet.approach, incoming, command.movement)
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
	var jumping := _jumping(feet)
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
		if not feet.chasing:
			command.movement = Vector2.ZERO
			command.sprint = false
