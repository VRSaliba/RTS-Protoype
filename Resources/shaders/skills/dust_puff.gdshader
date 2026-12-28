shader_type spatial;
// A lumpy cloud of dust for the quads of a CPUParticles3D. It is lit from above, breaks up
// into wisps as it gets older, and fades softly where it touches the ground.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 shadow_tint : source_color = vec3(0.62, 0.55, 0.52);
// Meters over which it fades near other surfaces.
uniform float soft_distance = 0.35;

varying flat float puff_seed;
varying flat float life;

void vertex() {
	puff_seed = float(INSTANCE_ID) * 7.31;
	life = INSTANCE_CUSTOM.y;
	// Always faces the camera, each puff turned its own way.
	float angle = puff_seed + life * 0.8;
	mat2 turn = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	VERTEX.xy = turn * VERTEX.xy;
	mat4 facing = mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
			INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
			INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing;
}

float thickness(vec2 p, vec2 pattern) {
	float ball = 1.0 - length(p);
	return ball + (layered_noise(pattern * 1.6 + puff_seed) - 0.5) * 1.1;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// The direction on the quad that points up on the screen.
	vec2 up = -normalize(vec2(dFdy(p.x), dFdy(p.y)));
	vec2 pattern = p + vec2(0.0, life * 0.35);
	float here = thickness(p, pattern);
	float above = thickness(p + up * 0.22, pattern + up * 0.22);
	float lit = clamp(0.55 + (here - above) * 1.5, 0.0, 1.0);
	// Older puffs keep only their thickest parts.
	float gone = mix(0.12, 0.75, life * life);
	float cloud = smoothstep(gone, gone + 0.4, here) * (1.0 - smoothstep(0.8, 1.0, length(p)));

	float raw_depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;
	ALBEDO = COLOR.rgb * mix(shadow_tint, vec3(1.12), lit);
	ALPHA = COLOR.a * cloud * clamp(gap / soft_distance, 0.0, 1.0);
}
