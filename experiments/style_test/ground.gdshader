shader_type spatial;
// Three photographed grounds mixed together. COLOR.r is how grassy, and steep ground turns to rock.

uniform sampler2D soil_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D blotches : filter_linear_mipmap, repeat_enable;

varying vec3 spot;
varying vec3 facing;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = NORMAL;
}

// The same picture at two sizes, swapped in patches, so the repeat doesn't show.
vec4 patchy(sampler2D picture, vec2 at, float swap) {
	return mix(texture(picture, at), texture(picture, at.yx * 0.37 + 0.31), swap);
}

void fragment() {
	vec2 at = spot.xz / 4.0;
	float slow = texture(blotches, spot.xz / 70.0).r;
	float quick = texture(blotches, spot.xz / 9.0).r;
	float swap = smoothstep(0.42, 0.58, slow * 0.6 + quick * 0.4);
	vec4 soil = patchy(soil_color, at, swap);
	vec4 grass = patchy(grass_color, at, swap);
	vec4 soil_bits = patchy(soil_arm, at, swap);
	vec4 grass_bits = patchy(grass_arm, at, swap);
	vec2 side = abs(facing.x) > abs(facing.z) ? spot.zy : spot.xy;
	vec4 rock = texture(rock_color, side / 6.0);
	vec4 rock_bits = texture(rock_arm, side / 6.0);
	float grassy = smoothstep(0.38, 0.62, COLOR.r + (quick - 0.5) * 0.7 + (dot(soil.rgb, vec3(0.33)) - 0.15) * -0.8);
	float steep = smoothstep(0.90, 0.80, facing.y + (quick - 0.5) * 0.10);
	vec3 color = mix(soil.rgb * vec3(1.05, 0.88, 0.90), grass.rgb * mix(vec3(0.75, 1.05, 0.9), vec3(1.15, 0.75, 1.25), smoothstep(0.55, 0.75, slow)), grassy);
	color = mix(color, rock.rgb * vec3(0.72, 0.62, 0.70), steep);
	color *= mix(0.78, 1.12, slow);
	vec3 bits = mix(mix(soil_bits.rgb, grass_bits.rgb, grassy), rock_bits.rgb, steep);
	vec3 bump = mix(mix(patchy(soil_normal, at, swap).rgb, patchy(grass_normal, at, swap).rgb, grassy), texture(rock_normal, side / 6.0).rgb, steep) * 2.0 - 1.0;
	ALBEDO = color;
	AO = bits.r;
	ROUGHNESS = clamp(bits.g, 0.55, 1.0);
	SPECULAR = 0.3;
	vec3 turned = normalize(facing + vec3(bump.x, 0.0, -bump.y) * 0.9);
	NORMAL = normalize((VIEW_MATRIX * vec4(turned, 0.0)).xyz);
}
