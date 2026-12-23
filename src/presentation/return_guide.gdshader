shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;

uniform vec4 cue : source_color;
uniform vec4 jump_cue : source_color;
uniform float progress : hint_range(0.0, 1.0);
uniform bool swing;

// Four open arcs become one bright ring when a tap can connect. The
// translucent centre keeps court lines and the shuttle shadow legible.
void fragment() {
	vec2 p = (UV - 0.5) * 2.2;
	float r = length(p);
	float aa = max(fwidth(r) * 0.5, 0.001);
	float angle = fract(atan(p.x, -p.y) / TAU + 1.0);
	float gap = min(abs(p.x), abs(p.y));
	float arc = swing ? 1.0 : smoothstep(0.11 - aa, 0.11 + aa, gap);
	float edge = abs(r - 0.94);
	float outline = 1.0 - smoothstep(0.12 - aa, 0.12 + aa, edge);
	float width = swing ? 0.082 : 0.055;
	float rim = 1.0 - smoothstep(width - aa, width + aa, edge);
	vec3 accent = swing || angle < progress ? cue.rgb : vec3(0.52, 0.61, 0.67);
	vec3 ink = vec3(0.03, 0.09, 0.14);
	float fill = (swing ? 0.46 : 0.17) * (1.0 - smoothstep(0.84, 0.9, r));
	ALBEDO = mix(cue.rgb, mix(ink, accent, rim), outline * arc);
	ALPHA = max(fill, outline * arc);
	if (jump_cue.a > 0.0) {
		// Flank the player's feet and keep the chevrons upright for either end camera.
		float x = abs(abs(p.x) - 0.57);
		float y = p.y * sign(INV_VIEW_MATRIX[3].z);
		float edge_distance = max(x - 0.18, abs(abs(y + 0.17 - x) - 0.16) - 0.055);
		float mark = 1.0 - smoothstep(-aa, aa, edge_distance);
		float border = 1.0 - smoothstep(0.034 - aa, 0.034 + aa, edge_distance);
		ALBEDO = mix(ALBEDO, mix(ink, jump_cue.rgb, mark), border);
		ALPHA = max(ALPHA, border);
	}
}
