// Island ground: sand / grass / rock / forest floor, scanned PBR sets
// (colour, normal, AO-roughness-metal). The vertex colour channels
// (r, g, b, a) are the blend weights; the blend is sharpened by each
// layer's own height (bright = high), so grass gives way to sand between
// the clumps instead of fading. Tiling is broken up by mixing a rotated,
// larger copy and a slow tint variation.
shader_type spatial;

uniform sampler2D sand_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_arm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_arm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_arm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D floor_arm : hint_default_white, filter_linear_mipmap, repeat_enable;
// Metres per repeat.
uniform float sand_m = 3.0;
uniform float grass_m = 2.5;
uniform float rock_m = 4.0;
uniform float floor_m = 3.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 rot(vec2 p, float a) {
	float c = cos(a), s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

void fragment() {
	vec2 p = world_pos.xz;
	vec2 us = p / sand_m;
	vec2 ug = p / grass_m;
	vec2 ur = p / rock_m;
	vec2 uf = p / floor_m;
	// A second, rotated and larger sampling hides the repeats.
	vec2 us2 = rot(p, 1.1) / (sand_m * 2.7);
	vec2 ug2 = rot(p, 0.7) / (grass_m * 3.1);
	vec2 uf2 = rot(p, 2.3) / (floor_m * 2.9);
	vec3 sand = mix(texture(sand_tex, us).rgb, texture(sand_tex, us2).rgb, 0.35);
	vec3 grass = mix(texture(grass_tex, ug).rgb, texture(grass_tex, ug2).rgb, 0.4);
	vec3 rock = texture(rock_tex, ur).rgb;
	vec3 fl = mix(texture(floor_tex, uf).rgb, texture(floor_tex, uf2).rgb, 0.35);

	vec4 w = max(COLOR, vec4(0.0));
	// Height-based blend: each layer's brightness acts as its height.
	vec4 h = vec4(lum(sand), lum(grass), lum(rock), lum(fl));
	vec4 hw = w * (0.35 + h);
	float mx = max(max(hw.r, hw.g), max(hw.b, hw.a));
	hw = max(hw - (mx - 0.18), vec4(0.0));
	hw /= max(hw.r + hw.g + hw.b + hw.a, 0.0001);

	vec3 albedo = sand * hw.r + grass * hw.g + rock * hw.b + fl * hw.a;
	// Slow, large variation in tone (patches of damper, darker ground).
	float var = texture(floor_tex, p / 41.0).g;
	albedo *= mix(0.82, 1.1, var);
	ALBEDO = albedo;
	vec3 n = texture(sand_n, us).rgb * hw.r + texture(grass_n, ug).rgb * hw.g
		+ texture(rock_n, ur).rgb * hw.b + texture(floor_n, uf).rgb * hw.a;
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 1.0;
	vec3 arm = texture(sand_arm, us).rgb * hw.r + texture(grass_arm, ug).rgb * hw.g
		+ texture(rock_arm, ur).rgb * hw.b + texture(floor_arm, uf).rgb * hw.a;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = clamp(arm.g, 0.35, 1.0);
}
