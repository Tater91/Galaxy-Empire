shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
// Leaves, grass and small plants. COLOR.rgb is the tint and UV2.y how far up the plant a point is, for wind.

uniform sampler2D picture : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform float cutout = 0.0;
uniform float sway = 0.05;
uniform float fade : hint_range(0.0, 1.0) = 0.0;
uniform float gloss = 0.65;

float dither(vec2 pixel) {
	return fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
}

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = sin(TIME * 1.3 + at.x * 0.25 + at.z * 0.18) + 0.4 * sin(TIME * 3.7 + at.x * 1.3 + at.z);
	VERTEX.x += gust * sway * UV2.y;
	VERTEX.z += gust * sway * 0.5 * UV2.y;
}

void fragment() {
	vec4 leaf = texture(picture, UV);
	if (leaf.a < cutout || (fade > 0.0 && dither(FRAGCOORD.xy) < fade)) {
		discard;
	}
	ALBEDO = leaf.rgb * COLOR.rgb;
	ROUGHNESS = gloss;
	SPECULAR = 0.25;
	BACKLIGHT = leaf.rgb * COLOR.rgb * 0.4;
	AO = mix(0.35, 1.0, clamp(UV2.x, 0.0, 1.0));
	AO_LIGHT_AFFECT = 0.6;
}
