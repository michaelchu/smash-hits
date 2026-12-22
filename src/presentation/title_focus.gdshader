shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never;

uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;

void fragment() {
	vec2 offset = 1.5 / VIEWPORT_SIZE;
	vec3 backdrop = vec3(0.0);
	float weight = 0.0;
	for (int x = -1; x < 2; x++) {
		for (int y = -1; y < 2; y++) {
			vec2 sample_uv = SCREEN_UV + offset * vec2(float(x), float(y));
			// With reverse Z, nearer texels have higher depth. Excluding the
			// foreground keeps bright shirt colours from bleeding into the crowd.
			float behind = step(texture(depth, sample_uv).r, FRAGCOORD.z + 0.0001);
			backdrop += texture(scene, sample_uv).rgb * behind;
			weight += behind;
		}
	}
	float glow = max(0.0, 1.0 - length((SCREEN_UV - vec2(0.78, 0.4)) * vec2(1.75, 1.55)));
	vec3 sky = vec3(0.047, 0.132, 0.208) + vec3(0.128, 0.370, 0.411) * pow(glow, 1.6);
	ALBEDO = backdrop / max(weight, 1.0) * 0.56 + sky * 0.59;
}
