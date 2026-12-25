// How both maps color a spot on the planet: its ground, a tint for who owns the zone, and
// lines between zones. Needs one lap in meters and the ground picture.

uniform sampler2D ground : source_color, repeat_enable, filter_linear_mipmap;
uniform float lap = 1200.0;
uniform vec4 owners[9] : source_color;

vec3 planet_color(vec2 spot, float line) {
	vec2 share = spot / lap + 0.5;
	vec3 color = textureLod(ground, share, 0.0).rgb;
	vec2 place = fract(share) * 3.0;
	ivec2 zone = clamp(ivec2(place), ivec2(0), ivec2(2));
	vec4 tint = owners[zone.y * 3 + zone.x];
	color = mix(color, tint.rgb, tint.a);
	vec2 to_line = abs(fract(place + 0.5) - 0.5) * lap / 3.0;
	float edge = 1.0 - smoothstep(line * 0.5, line, min(to_line.x, to_line.y));
	return mix(color, vec3(0.9, 0.97, 0.94), edge * 0.55);
}
