shader_type spatial;
render_mode cull_disabled;

// Set by the voxel add-on: which neighbors are drawn with less detail.
uniform int u_transition_mask;

#include "ground_look.gdshaderinc"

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
