shader_type spatial;

uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float fade : hint_range(0.0, 1.0) = 0.0;

float dither(vec2 pixel) {
	return fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
}

void fragment() {
	if (fade > 0.0 && dither(FRAGCOORD.xy) < fade) {
		discard;
	}
	vec3 bits = texture(arm_map, UV).rgb;
	ALBEDO = texture(color_map, UV).rgb * vec3(0.72, 0.55, 0.72);
	AO = bits.r;
	ROUGHNESS = bits.g;
	NORMAL_MAP = texture(normal_map, UV).rgb;
}
