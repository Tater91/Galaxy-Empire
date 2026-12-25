shader_type canvas_item;
#include "res://scripts/map/planet_map.gdshaderinc"

// Draws the flat, looping ground as a ball seen from space. The spot in the middle faces you
// and the ground curves away from it, so turning the ball any way brings you back around.

uniform vec2 middle;
// Meters from the middle of the ball to its rim.
uniform float rim = 700.0;

void fragment() {
	// The ball fills most of the square, and leaves room for its air.
	vec2 at = (UV * 2.0 - 1.0) * 1.12;
	float out_from = length(at);
	float inside = 1.0 - smoothstep(0.992, 1.0, out_from);
	float air = exp(-max(out_from - 1.0, 0.0) * 26.0) * (1.0 - smoothstep(1.04, 1.12, out_from));
	float along = asin(min(out_from, 1.0)) / (PI * 0.5) * rim;
	vec2 way = out_from > 0.0001 ? at / out_from : vec2(0.0);
	float height = sqrt(max(1.0 - out_from * out_from, 0.0));
	vec3 color = planet_color(middle + way * along, 5.0);
	float sun = clamp(dot(vec3(at, height), normalize(vec3(-0.45, -0.5, 0.8))), 0.0, 1.0);
	color *= 0.35 + 0.85 * sun;
	color = mix(color, vec3(0.62, 0.50, 0.80), pow(1.0 - height, 3.0) * 0.5);
	COLOR = vec4(mix(vec3(0.62, 0.50, 0.85), color, inside), max(inside, air * 0.55));
}
