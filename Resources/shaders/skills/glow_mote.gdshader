shader_type spatial;
// A small light with a bright core and a soft halo, for the quads of a CPUParticles3D. It takes
// the color of the particle.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// What the core looks like.
uniform int shape : hint_enum("Dot", "Plus", "Star") = 0;
// How strongly it twinkles.
uniform float twinkle : hint_range(0.0, 1.0) = 0.4;
// How white the core is.
uniform float core_white : hint_range(0.0, 1.0) = 0.75;

varying flat float seed;
varying flat float life;

void vertex() {
	seed = float(INSTANCE_ID) * 3.91;
	life = INSTANCE_CUSTOM.y;
	// Stars tumble, the others stay upright.
	float angle = shape == 2 ? seed + life * 5.0 : 0.0;
	VERTEX.xy = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy;
	// Always faces the camera.
	mat4 facing = mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
			INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
			INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing;
}

// Distance to a star with five points.
float star(vec2 p) {
	float slice = TAU / 5.0;
	float a = mod(atan(p.x, p.y) + slice * 0.5, slice) - slice * 0.5;
	vec2 q = length(p) * vec2(cos(a), abs(sin(a)));
	vec2 tip = vec2(0.56, 0.0);
	vec2 inner = 0.25 * vec2(cos(slice * 0.5), sin(slice * 0.5));
	vec2 side = inner - tip;
	vec2 from_tip = q - tip;
	float d = length(from_tip - side * clamp(dot(from_tip, side) / dot(side, side), 0.0, 1.0));
	return d * sign(side.x * from_tip.y - side.y * from_tip.x) * -1.0;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float d = r - 0.17;
	if (shape == 1) {
		vec2 q = abs(p);
		q = q.y > q.x ? q.yx : q;
		vec2 off = q - vec2(0.46, 0.13);
		d = length(max(off, 0.0)) + min(max(off.x, off.y), 0.0) - 0.05;
	} else if (shape == 2) {
		d = star(p);
	}
	float core = 1.0 - smoothstep(-0.05, 0.05, d);
	float halo = exp(-max(d, 0.0) * 6.0) * 0.55;
	float shine = 1.0 - twinkle * noise(vec2(life * 13.0, seed));
	float edge = smoothstep(1.0, 0.6, r) * COLOR.a * shine;
	float middle = smoothstep(0.02, -0.14, d);
	ALBEDO = (COLOR.rgb * (halo + core * 0.7) + mix(COLOR.rgb, vec3(1.0), core_white) * middle * 0.75) * edge;
	ALPHA = clamp((core * 0.85 + halo * 0.35) * edge, 0.0, 1.0);
}
