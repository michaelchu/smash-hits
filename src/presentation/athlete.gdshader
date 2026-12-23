shader_type spatial;
render_mode diffuse_lambert_wrap, cull_disabled;

uniform bool custom_kit = false;
uniform vec4 old_kit;
uniform vec4 old_trim;
uniform vec4 old_skin;
uniform vec4 old_hair;
uniform vec4 jersey;
uniform vec4 trim_color;
uniform vec4 complexion;
uniform vec4 hair;

void vertex() {
	if (custom_kit) {
		vec3 c = COLOR.rgb;
		if (distance(c, old_kit.rgb) < 0.01) COLOR.rgb = jersey.rgb;
		else if (distance(c, old_trim.rgb) < 0.01) COLOR.rgb = trim_color.rgb;
		else if (distance(c, old_skin.rgb) < 0.01) COLOR.rgb = complexion.rgb;
		else if (distance(c, old_hair.rgb) < 0.01) COLOR.rgb = hair.rgb;
	}
}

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
