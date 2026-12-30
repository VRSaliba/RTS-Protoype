shader_type spatial;
// Gusts of wind that sweep over the ground in a cone, dragging dust along in long streaks.
// For a flat 2 x 2 m plane under a SkillVisual, which sets age, radius and variation. The cone starts
// in the middle and points to +Z.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.25;
// Length of the cone, in meters.
instance uniform float radius = 5.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform vec3 dust_color : source_color = vec3(0.72, 0.62, 0.48);
uniform vec3 crest_color : source_color = vec3(0.86, 0.96, 1.0);
// The full opening angle of the cone, in degrees. The same as in the skill.
uniform float angle = 80.0;
// Seconds the first gust takes to reach the end, and until everything is gone.
uniform float run_time = 0.4;
uniform float duration = 1.1;

// Room for the uneven edge outside the area.
const float MARGIN = 1.1;

void vertex() {
	VERTEX.xz *= radius * MARGIN;
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * MARGIN;
	float r = length(p);
	float side = atan(p.x, p.y) / radians(angle * 0.5);
	float meters = r * radius;
	float wobble = layered_noise(vec2(side * 3.0, meters * 0.7 - age * 5.0) + variation) - 0.5;
	float inside = 1.0 - smoothstep(0.82, 1.02, abs(side) + wobble * 0.3);
	inside *= smoothstep(0.04, 0.16, r);

	// Long thin streaks that race outward.
	float streaks = noise(vec2(side * 15.0 + wobble, meters * 0.8 - age * 13.0) + variation);
	streaks = smoothstep(0.5, 0.85, streaks);

	float light = 0.0;
	float dust = 0.0;
	// Three gusts, one after the other and each weaker.
	for (int i = 0; i < 3; i++) {
		float t = (age - float(i) * 0.13) / run_time;
		float front = 1.0 - pow(1.0 - clamp(t, 0.0, 1.0), 2.0);
		float behind = front - r - wobble * 0.12;
		float started = step(0.0, t) * (1.0 - float(i) * 0.25);
		float spent = 1.0 - smoothstep(0.6, 1.5, t);
		light += exp(-abs(behind) * 26.0) * started * spent;
		dust += smoothstep(0.0, 0.05, behind) * exp(-max(behind, 0.0) * 3.0) * started * spent;
	}
	float fade = inside * (1.0 - smoothstep(duration * 0.5, duration, age)) * (1.0 - smoothstep(0.97, MARGIN, r));
	float cover = clamp(dust * (0.12 + streaks * 0.55), 0.0, 0.75) * fade;
	float glow = clamp(light * (0.35 + streaks * 0.5), 0.0, 1.0) * fade;
	ALBEDO = dust_color * cover + crest_color * glow * 0.8;
	ALPHA = clamp(cover + glow * 0.4, 0.0, 1.0);
}
