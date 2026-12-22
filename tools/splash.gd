extends SceneTree

## Rebuild the startup image from the game's own vector wordmark at
## 1280 × 800. This requires a rendering window, not a headless import.
const Canvas := preload("res://src/ui/canvas.gd")


class Logo:
	extends Canvas

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("071929"))
		var px := 84
		var width := 1.8 * px + measure("SMASH HITS", px, italic)
		wordmark((size.x - width) * 0.5, size.y * 0.5 + px * 0.35, px)


func _initialize() -> void:
	call_deferred("_render")


func _render() -> void:
	if DisplayServer.get_name() == "headless":
		quit(1)
		return
	root.size = Vector2i(1280, 800)
	var logo := Logo.new()
	root.add_child(logo)
	await RenderingServer.frame_post_draw
	var splash := root.get_texture().get_image()
	logo.free()
	if splash.get_size() != Vector2i(1280, 800):
		quit(1)
		return
	quit(splash.save_png("res://assets/splash.png"))
