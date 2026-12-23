shader_type spatial;
render_mode cull_disabled;
// Chalk rubbed on wet brick: a dry, grainy line. The grain comes from the
// place in the world, so overlapping stretches of a line match.

uniform vec3 color : source_color = vec3(0.93, 0.92, 0.86);

varying vec3 world;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// From further away the grain is too fine to see: a plain line.
	float near = 1.0 - smoothstep(1.5, 4.5, -VERTEX.z);
	float grain = hash(floor(world * 260.0)) * near;
	float edge = smoothstep(0.45, 1.0, abs(UV.x));
	if (grain * 0.55 + edge * mix(0.45, 0.75, near) > 0.62) {
		discard;
	}
	ALBEDO = color * (0.82 + 0.18 * hash(floor(world * 90.0)));
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
	// Pale enough to find again at the edge of the light.
	EMISSION = color * 0.045;
}
