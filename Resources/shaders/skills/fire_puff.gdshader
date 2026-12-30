shader_type spatial;
// A ball of fire for the quads of a CPUParticles3D. It burns from white to red and turns into dark
// smoke as it gets older. The particle color tints it.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 hot_color : source_color = vec3(1.0, 0.92, 0.6);
uniform vec3 fire_color : source_color = vec3(1.0, 0.4, 0.06);
uniform vec3 ember_color : source_color = vec3(0.6, 0.07, 0.02);
uniform vec3 smoke_color : source_color = vec3(0.2, 0.175, 0.16);
// How much smoke it leaves. 0 = only fire.
uniform float smoke : hint_range(0.0, 1.0) = 0.8;
// Meters over which it fades near other surfaces.
uniform float soft_distance = 0.3;

varying flat float puff_seed;
varying flat float life;

void vertex() {
	puff_seed = float(INSTANCE_ID) * 5.77;
	life = INSTANCE_CUSTOM.y;
	float angle = puff_seed + life * 0.9;
	VERTEX.xy = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy;
	// Always faces the camera.
	mat4 facing = mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
			INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
			INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float lumps = layered_noise(p * 1.7 + puff_seed + vec2(0.0, life * 1.2));
	float thick = 1.0 - r + (lumps - 0.5) * 1.3;
	float gone = mix(0.1, 0.8, life * life);
	float cloud = smoothstep(gone, gone + 0.3, thick) * (1.0 - smoothstep(0.8, 1.0, r));
	float heat = clamp(thick * 1.25 + 0.25 - life * 2.1, 0.0, 1.0);

	float raw_depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	float soft = clamp((VERTEX.z - behind.z / behind.w) / soft_distance, 0.0, 1.0);

	vec3 fire = mix(ember_color, fire_color, smoothstep(0.05, 0.4, heat));
	fire = mix(fire, hot_color, smoothstep(0.45, 0.95, heat));
	float burning = smoothstep(0.0, 0.2, heat);
	float cover = cloud * COLOR.a * soft * max(burning * 0.9, smoke);
	ALBEDO = (mix(smoke_color * (0.6 + lumps * 0.8), fire * 1.15, burning) * COLOR.rgb) * cover;
	ALPHA = cover;
}
