shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec4 tint : source_color = vec4(0.047, 0.48, 0.418, 1.0);

uniform bool deck = false;
uniform vec3 overhead_direction = vec3(0.0);
varying vec2 floor_position;

void vertex() {
	floor_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

// Subtle joined rolls of rubber under the hall lights.
void fragment() {
	float roll = floor(UV.x * 6.0);
	float brightness = 1.0 + 0.027 * mod(roll, 2.0);
	float line = abs(fract(UV.x * 6.0) - 0.5);
	float seam = smoothstep(0.494, 0.5, line);
	ALBEDO = tint.rgb * (deck ? 1.0 : brightness - 0.065 * seam);
	ROUGHNESS = 0.86;
}

// Feather only the overhead light across the entire floor, leaving fill and shadows intact.
void light() {
	float coverage = 1.0;
	vec3 world_light = mat3(INV_VIEW_MATRIX) * LIGHT;
	if (dot(world_light, overhead_direction) > 0.999) {
		vec2 edge = smoothstep(vec2(0.55, 4.5), vec2(9.6, 12.5), abs(floor_position));
		coverage = (1.0 - edge.x) * (1.0 - edge.y);
	}
	DIFFUSE_LIGHT += LIGHT_COLOR * (max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * coverage / PI);
}
