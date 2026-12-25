shader_type spatial;
// Painted metal for everything that is built. Panel lines come from the model's own position, so no unwrapping is needed.
// COLOR is the paint and COLOR.a the glow. UV.x marks a beveled edge, UV.y what the face is made of (see MeshKit).

uniform sampler2D panels : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D masks : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float panel_size = 2.0;
uniform float wear : hint_range(0.0, 1.0) = 0.45;
uniform float lit_rooms = 0.005;
uniform vec3 dust : source_color = vec3(0.36, 0.19, 0.13);

varying vec3 spot;
varying vec3 facing;

void vertex() {
	spot = VERTEX;
	facing = NORMAL;
}

void fragment() {
	vec3 a = abs(facing);
	vec3 along;
	vec3 up;
	vec2 at;
	if (a.y > a.x && a.y > a.z) {
		at = spot.xz;
		along = vec3(1, 0, 0);
		up = vec3(0, 0, -1);
	} else if (a.x > a.z) {
		at = vec2(spot.z, -spot.y);
		along = vec3(0, 0, 1);
		up = vec3(0, 1, 0);
	} else {
		at = vec2(spot.x, -spot.y);
		along = vec3(1, 0, 0);
		up = vec3(0, 1, 0);
	}
	at = at / panel_size;
	float edge = UV.x;
	int kind = int(UV.y + 0.5);
	vec3 mask = texture(masks, at).rgb;
	vec3 bump = texture(panels, at).rgb * 2.0 - 1.0;
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float glow = COLOR.a;
	float rough = mix(0.38, 0.62, mask.g);
	float metal = 0.25;
	if (kind == 1) {
		float stripe = step(0.5, fract((spot.x + spot.y + spot.z) * 2.2));
		paint = mix(vec3(0.02), vec3(0.75, 0.33, 0.03), stripe);
	}
	if (kind == 3) {
		bump.xy *= 1.4;
		rough += 0.15;
	}
	paint *= mix(0.80, 1.10, mask.b);
	paint *= mix(0.30, 1.0, mask.r);
	// Paint chips off the edges first and shows bare metal.
	float worn = smoothstep(0.93, 0.98, mask.g + edge * 0.36 + (wear - 0.45)) * step(glow, 0.05);
	paint = mix(paint, vec3(0.34, 0.34, 0.36), worn * 0.8);
	metal = mix(metal, 0.9, worn);
	rough = mix(rough, 0.36, worn);
	// Dust settles on faces that look up.
	float settled = smoothstep(0.5, 1.0, facing.y) * smoothstep(0.35, 0.8, mask.g) * 0.45;
	paint = mix(paint, dust * 0.6, settled);
	rough = mix(rough, 0.95, settled);
	if (kind == 2) {
		bump = vec3(0, 0, 1);
		// Dark glass, with a hint of the lit room behind it.
		paint = vec3(0.008, 0.022, 0.032);
		metal = 0.0;
		rough = 0.06;
	}
	if (glow > 0.05) {
		bump = vec3(0, 0, 1);
	}
	ALBEDO = paint;
	METALLIC = metal;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	AO = mix(0.5, 1.0, mask.r);
	EMISSION = pow(COLOR.rgb, vec3(2.2)) * glow * 4.0;
	if (kind == 2) {
		EMISSION = vec3(1.0, 0.62, 0.28) * lit_rooms;
	}
	vec3 turned = normalize(facing * max(bump.z, 0.2) + (along * bump.x + up * bump.y) * (1.0 - edge));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(turned, 0.0)).xyz);
}
