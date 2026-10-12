// Campfire flame on a camera-independent crossed quad. Two layers of noise
// scroll upward through a teardrop mask; the colour runs from deep orange at
// the edges to a pale yellow core. Additive, so overlapping quads glow.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 core_color : source_color = vec4(1.0, 0.86, 0.5, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.28, 0.04, 1.0);
uniform float speed = 1.2;
uniform float intensity = 2.4;
uniform float seed = 0.0;

void vertex() {
	// The tip sways and licks; the base stays put.
	float up = 1.0 - UV.y;
	VERTEX.x += sin(TIME * 3.1 + seed * 7.0) * 0.05 * up * up;
	VERTEX.z += cos(TIME * 2.3 + seed * 3.0) * 0.03 * up * up;
}

void fragment() {
	float up = 1.0 - UV.y;
	float n1 = texture(noise_tex, vec2(UV.x * 0.7 + seed, UV.y * 0.8 + TIME * speed)).r;
	float n2 = texture(noise_tex, vec2(UV.x * 1.5 - seed, UV.y * 1.6 + TIME * speed * 1.8)).r;
	float n = n1 * 0.6 + n2 * 0.4;
	float x = abs(UV.x - 0.5) * 2.0 + (n - 0.5) * 0.35 * up;
	float width = mix(0.85, 0.04, pow(up, 0.75));
	float shape = 1.0 - smoothstep(width - 0.3, width, x);
	float body = shape * smoothstep(0.0, 0.1, up) * (1.0 - smoothstep(0.45, 0.95, up + (n - 0.5) * 0.6));
	float flame = clamp(body * (0.55 + n) - up * 0.2, 0.0, 1.0);
	vec3 col = mix(edge_color.rgb, core_color.rgb, smoothstep(0.35, 0.9, flame));
	ALBEDO = col * intensity;
	ALPHA = flame;
}
