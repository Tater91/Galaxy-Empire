shader_type canvas_item;
#include "res://scripts/map/planet_map.gdshaderinc"

// Where the middle of the map is, how it is turned, and how many meters it shows each way.
uniform vec2 middle;
uniform float turned;
uniform float reach = 100.0;

void fragment() {
	vec2 from_middle = UV * 2.0 - 1.0;
	float out_from = length(from_middle);
	float c = cos(turned);
	float s = sin(turned);
	vec2 way = vec2(c * from_middle.x - s * from_middle.y, s * from_middle.x + c * from_middle.y);
	vec3 color = planet_color(middle + way * reach, reach * 0.012);
	color = mix(color, vec3(0.05, 0.08, 0.10), smoothstep(0.955, 0.97, out_from));
	COLOR = vec4(color, 0.88 * (1.0 - smoothstep(0.985, 1.0, out_from)));
}
