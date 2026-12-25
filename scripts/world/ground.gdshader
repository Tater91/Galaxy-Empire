shader_type spatial;
#include "res://scripts/world/horizon.gdshaderinc"

void vertex() {
	VERTEX.y -= sink(MODEL_MATRIX, VERTEX, CAMERA_POSITION_WORLD);
}

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.95;
	FOG = haze(VERTEX, CAMERA_POSITION_WORLD, INV_VIEW_MATRIX);
}
