// Island ground: blends sand / grass / rock / forest floor using the vertex
// colour channels (r, g, b, a) as weights. World-space planar UVs.
shader_type spatial;

uniform sampler2D sand_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D floor_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D floor_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float tile = 0.28;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * tile;
	vec2 uv_far = world_pos.xz * tile * 0.23;
	vec4 w = COLOR;
	w /= max(w.r + w.g + w.b + w.a, 0.001);
	vec3 sand = texture(sand_tex, uv).rgb;
	vec3 grass = mix(texture(grass_tex, uv).rgb, texture(grass_tex, uv_far).rgb, 0.4);
	vec3 rock = texture(rock_tex, uv * 0.5).rgb;
	vec3 fl = mix(texture(floor_tex, uv).rgb, texture(floor_tex, uv_far).rgb, 0.3);
	ALBEDO = sand * w.r + grass * w.g + rock * w.b + fl * w.a;
	vec3 n = texture(sand_n, uv).rgb * w.r + texture(grass_n, uv).rgb * w.g
		+ texture(rock_n, uv * 0.5).rgb * w.b + texture(floor_n, uv).rgb * w.a;
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = 0.95;
}
