shader_type spatial;
// A wide cut that sweeps over a cone, level with the ground, and burns out behind its tip.
// For a flat 2 x 2 m plane under a SkillVisual, which sets age, radius and variation. The cone starts
// in the middle and points to +Z.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.15;
// Length of the cone, in meters.
instance uniform float radius = 3.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform vec3 glow_color : source_color = vec3(1.0, 0.55, 0.15);
uniform vec3 core_color : source_color = vec3(1.0, 0.97, 0.85);
// The full opening angle of the cone, in degrees.
uniform float angle = 120.0;
// Width of the cut at its widest, as a share of the length.
uniform float width = 0.55;
// Seconds the tip takes to cross the cone, and until the cut is gone.
uniform float sweep_time = 0.14;
uniform float duration = 0.45;

void vertex() {
	VERTEX.xz *= radius;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// 0 on one side of the cone, 1 on the other.
	float along = 0.5 + atan(p.x, p.y + 0.0001) / radians(angle);
	float t = clamp(age / duration, 0.0, 1.0);
	float tip = clamp(age / sweep_time, 0.0, 1.0) * 1.05;

	float body = sin(clamp(along, 0.0, 1.0) * PI);
	float thick = width * pow(body, 0.6) * (1.0 - t * 0.5);
	// 0 on the sharp outer edge, 1 on the inner one.
	float across = (0.96 - r) / max(thick, 0.001);
	float inside = step(0.0, across) * (1.0 - smoothstep(0.1, 1.0, across));
	float outer = exp(-abs(r - 0.96) * 30.0) * pow(body, 0.5);
	float shown = step(0.0, along) * step(along, 1.0) * (1.0 - smoothstep(tip - 0.08, tip, along));
	// The part cut first goes out first.
	float left = 1.0 - smoothstep(0.0, 1.0, t * 1.8 - along * 0.8);

	float streaks = noise(vec2(r * 30.0, along * 3.0 + variation));
	float torn = smoothstep(t * 0.95 - 0.15, t * 0.95 + 0.15, streaks);
	float blade = inside * torn * (0.45 + 0.75 * streaks);
	float strength = shown * left * smoothstep(1.0, 0.98, r);
	vec3 light = glow_color * (blade * 1.3 + outer * 0.8) + core_color * (outer * outer * 1.5 + pow(inside, 3.0) * torn * 0.9);
	ALBEDO = light * strength;
	ALPHA = clamp((blade * 0.75 + outer * 0.7) * strength, 0.0, 0.92);
}
