// How rock, grass and ore look. Shared by the ground and by the sharp corners added to it.
// Everything above this height is hidden, so you can look down into a mine.
// Shared by every piece of ground: the add-on gives each piece its own copy of this material.
global uniform float slice_height;
// Ore pockets: x, y, z and radius.
uniform vec4 pockets[64];
uniform int pocket_count = 0;

varying vec3 spot;

float patches(vec2 at) {
	return 0.5 + 0.25 * sin(at.x * 0.13 + 1.7 * sin(at.y * 0.07)) + 0.25 * sin(at.y * 0.11 + 1.3 * sin(at.x * 0.09));
}

float speck(vec3 at) {
	return fract(sin(dot(floor(at), vec3(12.99, 78.23, 37.72))) * 43758.5);
}

float lumps(vec3 at) {
	vec3 cell = floor(at);
	vec3 part = smoothstep(0.0, 1.0, fract(at));
	float low = mix(mix(speck(cell), speck(cell + vec3(1, 0, 0)), part.x), mix(speck(cell + vec3(0, 1, 0)), speck(cell + vec3(1, 1, 0)), part.x), part.y);
	float high = mix(mix(speck(cell + vec3(0, 0, 1)), speck(cell + vec3(1, 0, 1)), part.x), mix(speck(cell + vec3(0, 1, 1)), speck(cell + vec3(1, 1, 1)), part.x), part.y);
	return mix(low, high, part.z);
}

void fragment() {
	if (spot.y > slice_height) {
		discard;
	}
	vec3 facet = normalize(cross(dFdy(spot), dFdx(spot)));
	if (!FRONT_FACING && slice_height < 900.0) {
		// Inside solid rock: only seen where the top is sliced away.
		ALBEDO = vec3(0.0);
		EMISSION = vec3(0.030, 0.024, 0.042);
	} else {
		vec3 grass = mix(vec3(0.018, 0.115, 0.022), vec3(0.055, 0.016, 0.10), smoothstep(0.45, 0.85, patches(spot.xz)));
		vec3 rock = mix(vec3(0.085, 0.066, 0.105), vec3(0.050, 0.038, 0.066), fract(floor(spot.y * 0.7 + lumps(spot * 0.35) * 0.9) * 0.37));
		// Lumps and small stones, so a wall has something to it and you can see yourself move.
		rock *= 0.72 + 0.5 * lumps(spot * vec3(1.3, 2.6, 1.3)) + 0.22 * smoothstep(0.70, 0.74, lumps(spot * 5.0));
		vec3 color = mix(rock, grass, smoothstep(0.55, 0.8, abs(facet.y)) * smoothstep(-8.0, -6.0, spot.y) * smoothstep(-0.2, 0.5, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y));
		float ore = 0.0;
		for (int i = 0; i < pocket_count; i++) {
			ore = max(ore, 1.0 - smoothstep(0.85, 1.0, distance(spot, pockets[i].xyz) / pockets[i].w));
		}
		// Veins of it, with a few bright crystals.
		float grain = smoothstep(0.40, 0.46, lumps(spot * 2.4) * 0.65 + lumps(spot * 6.5) * 0.35);
		grain *= 0.55 + 0.45 * lumps(spot * 11.0) + 0.6 * step(0.93, speck(spot * 9.0));
		color = mix(color, vec3(1.0, 0.23, 0.02), ore * grain);
		ALBEDO = color;
		EMISSION = color * ore * grain * 0.3;
		NORMAL = normalize((VIEW_MATRIX * vec4(facet, 0.0)).xyz);
		if (dot(NORMAL, VIEW) < 0.0) {
			NORMAL = -NORMAL;
		}
	}
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
