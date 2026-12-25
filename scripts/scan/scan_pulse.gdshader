shader_type spatial;
// Covers the whole screen and lights up whatever the scan is passing over.
render_mode unshaded, fog_disabled, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 start;
uniform float radius = 0.0;
uniform float strength = 1.0;
uniform vec3 glow : source_color = vec3(1.0, 0.62, 0.22);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, texture(depth_texture, SCREEN_UV).x);
	vec4 world = INV_VIEW_MATRIX * INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float behind = radius - distance(world.xyz / world.w, start);
	float edge = smoothstep(-0.25, 0.0, behind) * (1.0 - smoothstep(0.0, 0.7, behind));
	float trail = step(0.0, behind) * (1.0 - smoothstep(0.0, 9.0, behind));
	ALBEDO = glow;
	ALPHA = clamp((edge * 0.8 + trail * trail * 0.22) * strength, 0.0, 1.0);
}
