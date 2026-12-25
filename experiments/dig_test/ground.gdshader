shader_type spatial;
render_mode cull_disabled;

// Set by the voxel add-on: which neighbors are drawn with less detail.
uniform int u_transition_mask;
// Everything above this height is hidden, so you can look down into a mine.
// Shared by every piece of ground: the add-on gives each piece its own copy of this material.
global uniform float slice_height;
// Ore pockets: x, y, z and radius.
uniform vec4 pockets[64];
uniform int pocket_count = 0;

varying vec3 spot;

float secondary_factor(int data) {
	int mask = u_transition_mask & 0xff;
	int cell = data & 63;
	int vertex_side = (data >> 8) & 63;
	return float((mask & cell) != 0) * float((vertex_side & ~mask) == 0);
}

void vertex() {
	// Joins pieces of different detail without cracks. From the add-on's smooth terrain guide (MIT).
	int data = floatBitsToInt(CUSTOM0.a);
	int transition = (data >> 16) & 0xff;
	VERTEX = mix(VERTEX, CUSTOM0.xyz, secondary_factor(data));
	VERTEX *= float(transition == 0 || (transition & u_transition_mask) != 0);
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float patches(vec2 at) {
	return 0.5 + 0.25 * sin(at.x * 0.13 + 1.7 * sin(at.y * 0.07)) + 0.25 * sin(at.y * 0.11 + 1.3 * sin(at.x * 0.09));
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
		vec3 rock = mix(vec3(0.085, 0.066, 0.105), vec3(0.050, 0.038, 0.066), fract(floor(spot.y * 0.7) * 0.37));
		vec3 color = mix(rock, grass, smoothstep(0.55, 0.8, abs(facet.y)) * smoothstep(-8.0, -6.0, spot.y) * smoothstep(-0.2, 0.5, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y));
		float ore = 0.0;
		for (int i = 0; i < pocket_count; i++) {
			ore = max(ore, 1.0 - smoothstep(0.85, 1.0, distance(spot, pockets[i].xyz) / pockets[i].w));
		}
		float grain = step(0.45, fract(sin(dot(floor(spot * 2.5), vec3(12.99, 78.23, 37.72))) * 43758.5));
		color = mix(color, vec3(1.0, 0.23, 0.02), ore * grain);
		ALBEDO = color;
		EMISSION = color * ore * grain * 0.5;
		NORMAL = normalize((VIEW_MATRIX * vec4(facet, 0.0)).xyz);
		if (dot(NORMAL, VIEW) < 0.0) {
			NORMAL = -NORMAL;
		}
	}
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
