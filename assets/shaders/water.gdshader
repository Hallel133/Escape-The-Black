// Night sea: two scrolling normal maps and a fresnel tint so the moon glints on it.
shader_type spatial;

uniform sampler2D wave_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 deep : source_color = vec4(0.03, 0.08, 0.1, 1.0);
uniform vec4 shallow : source_color = vec4(0.1, 0.2, 0.22, 1.0);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(world_pos.x * 0.15 + TIME * 0.8) * 0.05 + cos(world_pos.z * 0.12 + TIME * 0.6) * 0.05;
}

void fragment() {
	vec2 uv = world_pos.xz * 0.04;
	vec3 n1 = texture(wave_n, uv + vec2(TIME * 0.006, TIME * 0.004)).rgb;
	vec3 n2 = texture(wave_n, uv * 1.9 + vec2(-TIME * 0.008, TIME * 0.005)).rgb;
	NORMAL_MAP = mix(n1, n2, 0.5);
	NORMAL_MAP_DEPTH = 0.7;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(deep.rgb, shallow.rgb, fres);
	ROUGHNESS = 0.06;
	METALLIC = 0.3;
	SPECULAR = 0.9;
	EMISSION = deep.rgb * 0.25 + shallow.rgb * 0.15 * fres;
}
