shader_type spatial;
// Thorny vines that shoot over the ground, tangle inside a circle and wither away.
// For a flat 2 x 2 m plane under a SkillVisual, which sets age, radius and variation.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.2;
// Radius of the skill area or of the unit, in meters.
instance uniform float radius = 1.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform vec3 vine_color : source_color = vec3(0.27, 0.4, 0.15);
uniform vec3 light_color : source_color = vec3(0.72, 0.88, 0.4);
uniform vec3 withered_color : source_color = vec3(0.32, 0.25, 0.13);
uniform vec3 glow_color : source_color = vec3(0.45, 1.0, 0.3);
// Seconds the vines take to reach the edge.
uniform float grow_time = 0.4;
// Seconds until they are gone.
uniform float duration = 2.2;

// Room for the edge outside the area.
const float MARGIN = 1.2;

void vertex() {
	VERTEX.xz *= radius * MARGIN;
}

// One layer of vines. x is how high the vine is here (0 = no vine), y its lit side from 0 to 1.
vec2 vines(vec2 p, float thick) {
	vec2 bent = p + (vec2(noise(p * 1.3), noise(p * 1.3 + 23.0)) - 0.5) * 1.1;
	float here = noise(bent) - 0.5;
	vec2 slope = vec2(noise(bent + vec2(0.05, 0.0)) - 0.5 - here, noise(bent + vec2(0.0, 0.05)) - 0.5 - here) / 0.05;
	float steep = max(length(slope), 0.25);
	// Distance to the middle of the vine, with thorns on both sides.
	float d = here / steep;
	float thorn = pow(noise(p * 7.0), 5.0) * 1.6;
	float side = d / max(thick * (1.0 + thorn), 0.001);
	float height = sqrt(max(1.0 - side * side, 0.0));
	float lit = 0.5 + 0.5 * side * sign(slope.y + slope.x * 0.6 + 0.001);
	return vec2(height, lit);
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * MARGIN;
	float r = length(p);
	vec2 meters = p * radius + variation;
	float grown = 1.0 - pow(1.0 - clamp(age / grow_time, 0.0, 1.0), 2.0);
	float wither = smoothstep(duration * 0.6, duration, age);
	float rough = noise(meters * 1.6) - 0.5;
	float tip = grown * 1.12 - r + rough * 0.25;
	// Thin at the growing tips and while they wither.
	float thick = clamp(tip * 4.0, 0.0, 1.0) * (1.0 - wither) * smoothstep(1.06, 0.92, r + rough * 0.1);

	vec2 low = vines(meters * 1.15, 0.075 * thick);
	vec2 high = vines(meters * 0.8 + 47.0, 0.075 * thick);
	// Two vines braided around the edge.
	float a = atan(p.y, p.x);
	float wave = sin(a * 16.0 + variation) * 0.028;
	float ring_thick = 0.026 * clamp(tip * 4.0 + 0.4, 0.0, 1.0) * (1.0 - wither) * grown;
	float ring_a = (r - 0.97 - wave) / max(ring_thick, 0.0001);
	float ring_b = (r - 0.97 + wave) / max(ring_thick, 0.0001);
	vec2 braid_a = vec2(sqrt(max(1.0 - ring_a * ring_a, 0.0)), 0.5 - 0.5 * ring_a * sign(p.y));
	vec2 braid_b = vec2(sqrt(max(1.0 - ring_b * ring_b, 0.0)), 0.5 - 0.5 * ring_b * sign(p.y));

	vec2 top = low;
	top = high.x > 0.0 ? high : top;
	top = braid_a.x > 0.0 ? braid_a : top;
	top = braid_b.x > 0.0 && (braid_a.x <= 0.0 || cos(a * 16.0 + variation) > 0.0) ? braid_b : top;
	// Without this, vines with no thickness would still leave hairlines.
	float there = max(step(0.02, thick), step(abs(r - 0.97), 0.08));
	float solid = smoothstep(0.0, 0.35, top.x) * there;

	float bark = noise(meters * 14.0);
	vec3 plant = mix(vine_color, withered_color, clamp(wither * 1.6, 0.0, 1.0)) * (0.55 + 0.45 * bark);
	plant = plant * (0.35 + 0.85 * top.y) + light_color * pow(top.y * top.x, 5.0) * 0.35 * (1.0 - wither);
	// Green light runs ahead with the tips.
	float sap = exp(-abs(tip) * 11.0) * (1.0 - grown * 0.9) * smoothstep(MARGIN, 1.0, r);
	float glow = sap + exp(-abs(r - 0.97) * 16.0) * exp(-age * 2.2) * 0.6 * grown;
	// The ground under the tangle is darker.
	float inside = (1.0 - smoothstep(0.9, 1.05, r)) * clamp(tip * 3.0, 0.0, 1.0) * (1.0 - wither) * 0.42;
	ALBEDO = plant * solid + glow_color * glow * 0.8;
	ALPHA = clamp(max(solid, inside) + glow * 0.2, 0.0, 1.0);
}
