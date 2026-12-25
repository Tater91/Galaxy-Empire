shader_type spatial;
render_mode cull_disabled;

#include "ground_look.gdshaderinc"

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
