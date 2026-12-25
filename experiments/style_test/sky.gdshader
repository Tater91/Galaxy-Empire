shader_type sky;
// Photographed clouds, colored for Verath, with a ringed neighbor planet drawn behind them.

uniform sampler2D clouds : source_color, filter_linear_mipmap, repeat_enable;
uniform float turn = 0.0;
uniform float dusk : hint_range(0.0, 1.0) = 0.0;
uniform vec3 planet_at = vec3(-0.52, 0.36, -0.78);
uniform float planet_size = 0.17;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.99, 78.23, 37.72))) * 43758.55);
}

void sky() {
	vec3 way = EYEDIR;
	float up = max(way.y, 0.0);
	vec2 at = vec2(fract(atan(way.x, -way.z) / TAU + 0.5 + turn), 1.0 - clamp(asin(up) / (PI * 0.5), 0.004, 0.996));
	vec3 photo = textureLod(clouds, at, 0.0).rgb;
	float white = clamp((min(photo.r, min(photo.g, photo.b)) - 0.12) / 0.6, 0.0, 1.0);
	vec3 high = mix(vec3(0.07, 0.09, 0.30), vec3(0.015, 0.015, 0.06), dusk);
	vec3 low = mix(vec3(0.62, 0.42, 0.58), vec3(0.75, 0.25, 0.16), dusk);
	vec3 clear = mix(low, high, pow(up, mix(0.45, 0.55, dusk)));
	vec3 lit = mix(vec3(1.05, 0.88, 0.90), mix(vec3(0.62, 0.22, 0.20), vec3(0.10, 0.07, 0.14), smoothstep(0.0, 0.5, up)), dusk);
	// The planet sits behind the air, so the haze washes it out near the ground.
	vec3 middle = normalize(planet_at);
	vec3 right = normalize(cross(vec3(0, 1, 0), middle));
	vec3 over = cross(middle, right);
	vec2 flat_at = vec2(dot(way, right), dot(way, over)) / planet_size;
	float front = step(0.0, dot(way, middle));
	float far = length(flat_at);
	vec3 space = clear;
	if (front > 0.5 && far < 2.6) {
		vec2 ring_at = mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94)) * flat_at;
		float ring = length(vec2(ring_at.x, ring_at.y * 4.2));
		float band = smoothstep(1.35, 1.42, ring) * smoothstep(2.35, 2.2, ring) * (0.45 + 0.35 * sin(ring * 34.0) * sin(ring * 11.0));
		if (far < 1.0) {
			vec3 bulge = vec3(flat_at, sqrt(1.0 - far * far));
			float light = clamp(dot(bulge, normalize(vec3(0.75, 0.45, 0.45))), 0.0, 1.0);
			float stripes = 0.5 + 0.5 * sin(ring_at.y * 13.0 + sin(ring_at.x * 3.0 + ring_at.y * 9.0) * 0.6);
			vec3 body = mix(vec3(0.52, 0.30, 0.38), vec3(0.82, 0.60, 0.52), stripes);
			space = mix(space, clear * 0.55 + body * light * 0.9, smoothstep(1.0, 0.985, far) * 0.9);
		}
		float in_front = step(ring_at.y, 0.0);
		space += vec3(0.75, 0.58, 0.60) * band * max(in_front, step(1.0, far)) * 0.55;
	}
	space += vec3(step(0.9985, hash(floor(way * 260.0)))) * dusk * smoothstep(0.15, 0.6, up);
	vec3 result = mix(space, lit, white * smoothstep(0.0, 0.06, up) * mix(1.0, 0.8, dusk));
	COLOR = result;
}
