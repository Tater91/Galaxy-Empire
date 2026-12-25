shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled;
// Faint 2 m build squares on the level being laid out, fading away from the middle.

varying vec3 spot;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = spot.xz / 2.0;
	vec2 near = abs(fract(at - 0.5) - 0.5) / fwidth(at);
	ALBEDO = vec3(0.55, 0.8, 0.9);
	ALPHA = (1.0 - min(min(near.x, near.y), 1.0)) * 0.16 * (1.0 - smoothstep(0.2, 0.5, distance(UV, vec2(0.5))));
}
