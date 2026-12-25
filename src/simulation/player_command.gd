extends RefCounted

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
# Touch only. Up (1) asks for a clear, down (-1) for a drop or short serve.
# INF retains keyboard steering from movement.
var swipe_depth := INF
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
	if is_finite(swipe_depth):
		return clampf(swipe_depth, -1.0, 1.0)
	return signf(movement.y) * (-1 if team == 0 else 1)


static func continued_action(edge: StringName) -> StringName:
	return &"hold" if edge == &"hold" or CHARGES.has(edge) else &""
