extends RefCounted

## A single sampled input, expressed in the shared court coordinate system.
var movement: Vector2
var aim: float
var action: StringName
var sprint: bool


func _init(move := Vector2.ZERO, target := 0.0, shot: StringName = &"", fast := false) -> void:
	movement = move.limit_length()
	aim = clampf(target, -1.0, 1.0)
	action = shot
	sprint = fast
