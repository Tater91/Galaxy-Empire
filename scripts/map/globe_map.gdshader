shader_type canvas_item;
#include "res://scripts/map/planet_map.gdshaderinc"

// The planet as a real globe seen from far off: each place is on it once, and you see one half.

// Which way the globe is turned: from the globe as drawn to the globe itself.
uniform mat3 turned;

void fragment() {
	// The ball fills most of the square, and leaves room for its air.
	vec2 at = (UV * 2.0 - 1.0) * 1.12;
	float out_from = length(at);
	float inside = 1.0 - smoothstep(0.992, 1.0, out_from);
	float air = exp(-max(out_from - 1.0, 0.0) * 26.0) * (1.0 - smoothstep(1.04, 1.12, out_from));
	float height = sqrt(max(1.0 - out_from * out_from, 0.0));
	// Right, up and toward you.
	vec3 drawn = normalize(vec3(at.x, -at.y, height));
	vec3 point = turned * drawn;
	float up = clamp(point.y, -1.0, 1.0);
	vec2 spot = vec2(atan(point.x, point.z) / (2.0 * PI) * planet.x, -asin(up) / PI * planet.y);
	vec3 color = planet_color(spot, 5.0);
	float sun = clamp(dot(vec3(at, height), normalize(vec3(-0.45, -0.5, 0.8))), 0.0, 1.0);
	color *= 0.35 + 0.85 * sun;
	color = mix(color, vec3(0.62, 0.50, 0.80), pow(1.0 - height, 3.0) * 0.5);
	COLOR = vec4(mix(vec3(0.62, 0.50, 0.85), color, inside), max(inside, air * 0.55));
}
