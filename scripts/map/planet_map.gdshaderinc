// How both maps color a spot on the planet: its ground, a tint for who owns the zone, and
// lines between zones. Needs the planet's size in meters and the ground picture.

uniform sampler2D ground : source_color, repeat_enable, filter_linear_mipmap;
// Around the planet, and from pole to pole.
uniform vec2 planet = vec2(1600.0, 800.0);
uniform vec4 owners[9] : source_color;
// Which zone each spot is in, and how far it is from the border: 1 is this many meters.
uniform sampler2D zones : repeat_enable, filter_nearest;
uniform sampler2D borders : repeat_enable, filter_linear;
const float BORDER = 50.0;

// `line` is how wide the lines are, in meters.
vec3 planet_color(vec2 spot, float line) {
	vec2 share = spot / planet + 0.5;
	share.y = clamp(share.y, 0.002, 0.998);
	vec3 color = textureLod(ground, share, 0.0).rgb;
	int zone = int(round(textureLod(zones, share, 0.0).r * 255.0));
	vec4 tint = owners[clamp(zone, 0, 8)];
	color = mix(color, tint.rgb, tint.a);
	float edge = 1.0 - smoothstep(line * 0.5, line, textureLod(borders, share, 0.0).r * BORDER);
	return mix(color, vec3(0.9, 0.97, 0.94), edge * 0.55);
}
