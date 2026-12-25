shader_type spatial;
render_mode cull_disabled;
#include "res://scripts/world/horizon.gdshaderinc"

uniform float sway = 0.0;
uniform float fade : hint_range(0.0, 1.0) = 0.0;

float dither(vec2 pixel) {
	return fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float bend = sway * max(VERTEX.y, 0.0);
	VERTEX.x += sin(TIME * 1.1 + root.x * 0.35 + root.z * 0.2) * bend;
	VERTEX.z += cos(TIME * 0.9 + root.z * 0.3) * bend * 0.6;
	VERTEX.y -= sink(MODEL_MATRIX, VERTEX, CAMERA_POSITION_WORLD) / max(length(MODEL_MATRIX[1].xyz), 0.001);
}

void fragment() {
	if (fade > 0.0 && dither(FRAGCOORD.xy) < fade) {
		discard;
	}
	vec3 color = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = color;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	EMISSION = color * COLOR.a * 2.5;
	FOG = haze(VERTEX, CAMERA_POSITION_WORLD, INV_VIEW_MATRIX);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
