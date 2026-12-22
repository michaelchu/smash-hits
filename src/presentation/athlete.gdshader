shader_type spatial;
render_mode diffuse_lambert_wrap, cull_disabled;

void fragment() {
	// glTF vertex paint is linear. Compatibility shades in display space.
	vec3 paint = COLOR.rgb;
	if (OUTPUT_IS_SRGB) {
		paint = mix(paint * 12.92, 1.055 * pow(paint, vec3(1.0 / 2.4)) - 0.055,
				step(0.0031308, paint));
	}
	ALBEDO = paint;
	ROUGHNESS = 0.88;
}
