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
var action: StringName
var sprint: bool


func _init(move := Vector2.ZERO, target := 0.0, shot: StringName = &"", fast := false) -> void:
	movement = move.limit_length()
	aim = clampf(target, -1.0, 1.0)
	action = shot
	sprint = fast


static func continued_action(edge: StringName) -> StringName:
	return &"hold" if edge == &"hold" or CHARGES.has(edge) else &""
