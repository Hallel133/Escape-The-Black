// Night sea (and the sewer channels): two scrolling normal maps, a fresnel
// tint so the moon glints on it, foam where it laps against the shore and
// clearer water in the shallows (from the depth buffer), and a slow swell.
shader_type spatial;
render_mode depth_draw_always, cull_back;

uniform sampler2D wave_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform vec4 deep : source_color = vec4(0.03, 0.08, 0.1, 1.0);
uniform vec4 shallow : source_color = vec4(0.1, 0.2, 0.22, 1.0);
uniform vec4 foam_color : source_color = vec4(0.55, 0.62, 0.66, 1.0);
uniform float foam_width = 0.9;
uniform float swell = 0.05;
uniform float flow_speed = 1.0;
uniform vec2 flow = vec2(0.006, 0.004);
uniform float uv_scale = 0.04;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += (sin(world_pos.x * 0.15 + TIME * 0.8) + cos(world_pos.z * 0.12 + TIME * 0.6)) * swell;
}

void fragment() {
	vec2 uv = world_pos.xz * uv_scale;
	float t = TIME * flow_speed;
	vec3 n1 = texture(wave_n, uv + flow * t).rgb;
	vec3 n2 = texture(wave_n, uv * 1.9 + vec2(-flow.x * 1.3, flow.y * 1.2) * t).rgb;
	NORMAL_MAP = mix(n1, n2, 0.5);
	NORMAL_MAP_DEPTH = 0.7;

	// How much water lies between the surface and whatever is under it.
	float raw = texture(depth_tex, SCREEN_UV).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	vec4 under = INV_PROJECTION_MATRIX * ndc;
	under.xyz /= under.w;
	float thickness = clamp(VERTEX.z - under.z, 0.0, 60.0);

	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 col = mix(deep.rgb, shallow.rgb, fres);
	col = mix(shallow.rgb * 1.3, col, smoothstep(0.0, 2.5, thickness));
	// Broken foam line where it meets sand and rock.
	float wob = texture(wave_n, uv * 6.0 + vec2(t * 0.02, 0.0)).r;
	float foam = (1.0 - smoothstep(0.0, foam_width * (0.6 + wob * 0.8), thickness)) * step(0.001, thickness);
	col = mix(col, foam_color.rgb, foam * 0.8);
	ALBEDO = col;
	ALPHA = mix(0.55, 0.97, smoothstep(0.0, 1.6, thickness));
	ROUGHNESS = mix(0.05, 0.4, foam);
	METALLIC = 0.3;
	SPECULAR = 0.9;
	EMISSION = deep.rgb * 0.25 + shallow.rgb * 0.15 * fres + foam_color.rgb * foam * 0.06;
}
