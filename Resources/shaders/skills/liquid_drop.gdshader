shader_type spatial;
// A wet, shiny drop for the quads of a CPUParticles3D. It takes the color of the particle.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

varying flat float seed;
varying flat float life;

void vertex() {
	seed = float(INSTANCE_ID) * 4.37;
	life = INSTANCE_CUSTOM.y;
	// Always faces the camera.
	mat4 facing = mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
			INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
			INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing;
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	// Wobbles, with a tail that points up while it falls.
	p.x += (noise(vec2(p.y * 1.5 + life * 6.0, seed)) - 0.5) * 0.3;
	p.y += 0.3;
	p.x /= 1.0 - clamp(p.y, 0.0, 1.2) * 0.65;
	p.y *= p.y > 0.0 ? 0.45 : 1.0;
	p /= 0.52;
	float r = length(p);
	float solid = 1.0 - smoothstep(0.88, 1.0, r);
	vec3 bump = vec3(p, sqrt(max(1.0 - r * r, 0.0)));
	float lit = clamp(dot(bump, normalize(vec3(-0.35, 0.8, 0.5))), 0.0, 1.0);
	float shine = pow(clamp(dot(bump, normalize(vec3(-0.35, 0.6, 0.75))), 0.0, 1.0), 36.0);
	// Light that comes through the far side.
	float through = pow(clamp(-bump.y * 0.6 + 0.4, 0.0, 1.0), 2.0);
	ALBEDO = COLOR.rgb * (0.3 + 0.65 * lit + through * 0.7) + vec3(shine * 0.9);
	ALPHA = solid * COLOR.a;
}
