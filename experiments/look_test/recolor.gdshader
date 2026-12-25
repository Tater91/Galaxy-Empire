shader_type spatial;
// Swaps a downloaded model's colors for the game's own: warm paint becomes the accent,
// everything else runs from the dark color to the light one.

uniform sampler2D picture : source_color, hint_default_white;
uniform vec4 paint : source_color = vec4(1.0);
uniform vec3 dark : source_color;
uniform vec3 light : source_color;
uniform vec3 accent : source_color;

void fragment() {
	vec3 was = pow(texture(picture, UV).rgb * paint.rgb, vec3(1.0 / 2.2));
	float high = max(was.r, max(was.g, was.b));
	float low = min(was.r, min(was.g, was.b));
	float colorful = smoothstep(0.30, 0.45, (high - low) / max(high, 0.01)) * smoothstep(0.15, 0.3, high) * step(was.g, was.r * 0.92);
	vec3 plain = mix(dark, light, smoothstep(0.2, 0.9, dot(was, vec3(0.30, 0.59, 0.11))));
	ALBEDO = mix(plain, accent * mix(0.6, 1.1, high), colorful);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
