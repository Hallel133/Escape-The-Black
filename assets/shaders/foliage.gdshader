// Two-sided, alpha-cut foliage with a gentle wind sway (works in Compatibility).
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float alpha_cut = 0.45;
uniform float sway = 0.06;
uniform float sway_height = 4.0;
uniform float roughness = 0.85;
uniform float glow = 0.0;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = clamp(VERTEX.y / sway_height, 0.0, 1.0);
	float t = TIME * 1.4 + world.x * 0.35 + world.z * 0.27;
	VERTEX.x += sin(t) * sway * h;
	VERTEX.z += cos(t * 0.83) * sway * h;
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = c.rgb * tint.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = roughness;
	EMISSION = c.rgb * glow;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
