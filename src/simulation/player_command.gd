extends RefCounted

## What the thumb on touch Hit asks for. NONE is a keyboard, while HIT is a
## touch without a swipe. The order is part of the network format.
enum Gesture { NONE, HIT, CLEAR, DROP, DRIVE }

## A single sampled input, expressed in the shared court coordinate system.
# Keyboard preparation is distinct from an immediate stroke requested
# by a simulation caller. Space also starts service between points.
const CHARGES := {
	&"serve": &"hit",
	&"charge_clear": &"clear",
	&"charge_drop": &"drop",
	&"charge_smash": &"smash",
	&"charge_drive": &"drive",
	&"charge_slice": &"slice",
}

var movement: Vector2
var aim: float
var gesture := Gesture.NONE
var action: StringName
var sprint: bool
var fine: bool


func _init(
	move := Vector2.ZERO, target := 0.0, shot: StringName = &"", fast := false, precise := false
) -> void:
	movement = move.limit_length()
	aim = clampf(target, -1.0, 1.0)
	action = shot
	fine = precise
	sprint = fast and not fine


func depth_aim(team: int) -> float:
	var away := -1 if team == 0 else 1
	if gesture != Gesture.NONE:
		return square(movement).y * away
	return signf(movement.y) * away


## Stretch a round stick so its diagonals reach the corners, like two keys.
static func square(stick: Vector2) -> Vector2:
	var longest := maxf(absf(stick.x), absf(stick.y))
	return stick * (stick.length() / longest) if longest > 0.0 else Vector2.ZERO


static func continued_action(edge: StringName) -> StringName:
	return &"hold" if edge == &"hold" or CHARGES.has(edge) else &""
