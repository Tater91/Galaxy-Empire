// How the planet ends east and west: far ground sinks below the horizon and into the haze, both before the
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

// The storm around each pole. It is the same on both sides of the pole line, because that is
// where you are turned around to the other side of the globe. First how far the pole is from the equator, then where the ice begins.
global uniform vec2 planet_pole;
// How thick it is at the pole: how much of the view each meter takes.
const float STORM = 0.12;
const vec3 STORM_COLOR = vec3(0.76, 0.66, 0.78);

// All the storm between the equator and a place this far north or south, seen straight on.
float storm_until(float z) {
	float pole = planet_pole.x;
	float deep = pole - planet_pole.y;
	float far = abs(z);
	float in_front = max(min(far, pole) - planet_pole.y, 0.0);
	float total = STORM * in_front * in_front * 0.5 / deep;
	if (far > pole) {
		float left = max(deep - (far - pole), 0.0);
		total = STORM * (deep - left * left * 0.5 / deep);
	}
	return total * sign(z);
}

// How much of the view is lost to the storm between two places.
float storm(vec3 from, vec3 to) {
	float across = to.z - from.z;
	if (abs(across) < 0.05) {
		across = across < 0.0 ? -0.05 : 0.05;
	}
	float per_meter = (storm_until(from.z + across) - storm_until(from.z)) / across;
	return 1.0 - exp(-max(per_meter, 0.0) * distance(from, to));
}

vec4 haze(vec3 view_vertex, vec3 camera, mat4 to_world) {
	float away = length(view_vertex);
	float usual = 1.0 - exp(-HAZE_DENSITY * away);
	float last = smoothstep(HAZE_FULL * 0.5, HAZE_FULL, away);
	vec3 near_color = pow(HAZE_COLOR, vec3(2.2));
	vec3 far_color = mix(pow(HORIZON_COLOR, vec3(2.2)), near_color, HAZE_ON_SKY);
	vec3 color = mix(near_color, far_color, last);
	float amount = max(usual, last);
	// Farther storm is seen through the haze in front of it.
	float hidden = storm(camera, (to_world * vec4(view_vertex, 1.0)).xyz);
	vec3 storm_color = mix(pow(STORM_COLOR, vec3(2.2)), far_color, last);
	return vec4(mix(color, storm_color, hidden), max(amount, hidden));
}
