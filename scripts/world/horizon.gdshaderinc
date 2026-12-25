// How the planet ends: far ground sinks below the horizon and into the haze, both before the
// spot where the ground is moved around to your other side. Nobody sees that happen.

// Nothing within this distance is moved, so what you can shoot at is where it looks to be.
const float SINK_FROM = 190.0;
const float SINK = 0.0005;
// The first two are the same as the plain fog in verath_patch.gd, which everything else gets.
const vec3 HAZE_COLOR = vec3(0.42, 0.40, 0.55);
const float HAZE_DENSITY = 0.0045;
// The sky at the horizon, and how much plain fog lies over it. Far ground ends in this color,
// so there is no line where the ground stops.
const vec3 HORIZON_COLOR = vec3(0.72, 0.50, 0.68);
const float HAZE_ON_SKY = 0.25;
// By here there is only haze left.
const float HAZE_FULL = 530.0;

float sink(mat4 model, vec3 vertex, vec3 camera) {
	float past = max(distance((model * vec4(vertex, 1.0)).xz, camera.xz) - SINK_FROM, 0.0);
	return past * past * SINK;
}

vec4 haze(vec3 view_vertex) {
	float away = length(view_vertex);
	float usual = 1.0 - exp(-HAZE_DENSITY * away);
	float last = smoothstep(HAZE_FULL * 0.5, HAZE_FULL, away);
	vec3 near_color = pow(HAZE_COLOR, vec3(2.2));
	vec3 far_color = mix(pow(HORIZON_COLOR, vec3(2.2)), near_color, HAZE_ON_SKY);
	return vec4(mix(near_color, far_color, last), max(usual, last));
}
