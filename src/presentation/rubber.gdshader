shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec4 tint : source_color = vec4(0.047, 0.48, 0.418, 1.0);

// Subtle joined rolls of rubber under the hall lights.
void fragment() {
	vec2 p = UV - vec2(0.5);
	float roll = floor(UV.x * 6.0);
	float brightness = 1.075 - dot(p, p) * 0.60 + 0.027 * mod(roll, 2.0);
	float line = abs(fract(UV.x * 6.0) - 0.5);
	float seam = smoothstep(0.494, 0.5, line);
	ALBEDO = tint.rgb * (brightness - 0.065 * seam);
	ROUGHNESS = 0.86;
}
