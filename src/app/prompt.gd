extends RefCounted

## Reused while composing a frame. Copy the values into replay history.
var text: String
var actionable := false
var auto_shot: StringName
var hit_window: float


func reset(window: float) -> void:
	text = ""
	actionable = false
	auto_shot = &""
	hit_window = window
