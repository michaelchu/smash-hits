extends RefCounted

## Fits drawing to the physical screen. Menus and text use every pixel the
## browser provides while the court keeps a fixed rendering budget.
const COURT_PIXELS := 1280.0 * 800.0
const PHONE := "matchMedia('(pointer: coarse) and (max-height: 500px)').matches"


static func court_scale(pixels: Vector2) -> float:
	return clampf(sqrt(COURT_PIXELS / maxf(1.0, pixels.x * pixels.y)), 0.1, 1.0)


## No keyboard to describe, so name the on-screen controls instead.
static func is_touch() -> bool:
	return (
		OS.has_feature("web")
		and bool(JavaScriptBridge.eval("matchMedia('(pointer: coarse)').matches", true))
	)


static func is_phone() -> bool:
	return OS.has_feature("web") and bool(JavaScriptBridge.eval(PHONE, true))
