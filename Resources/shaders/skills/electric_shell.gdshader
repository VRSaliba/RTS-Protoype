shader_type spatial;
// Arcs of electricity that jump around a body.
// For a sphere of 1 m radius under a SkillVisual, which sets age, radius and variation.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.2;
// Radius of the skill area or of the unit, in meters.
instance uniform float radius = 1.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform vec3 arc_color : source_color = vec3(0.6, 0.25, 1.0);
uniform vec3 core_color : source_color = vec3(0.97, 0.9, 1.0);
// Size compared to the radius when it starts and when it ends, and height compared to its width.
uniform float start_size = 1.1;
uniform float end_size = 1.5;
uniform float tallness = 1.0;
// Seconds until everything has faded.
uniform float duration = 0.6;
// How many times per second the arcs jump to another place.
uniform float jumps = 16.0;

varying vec3 spot;

void vertex() {
	spot = VERTEX;
	float t = clamp(age / duration, 0.0, 1.0);
	VERTEX *= vec3(1.0, tallness, 1.0) * radius * mix(start_size, end_size, 1.0 - pow(1.0 - t, 2.0));
	NORMAL = normalize(NORMAL / vec3(1.0, tallness, 1.0));
}

// x is the bright core and y the glow around it.
vec2 arcs(float jump) {
	vec3 q = spot * 1.5 + jump * vec3(3.1, 5.7, 2.3) + variation;
	q += (vec3(noise3(q * 2.7), noise3(q * 2.7 + 13.0), noise3(q * 2.7 + 29.0)) - 0.5) * 1.1;
	float d = abs(noise3(q) - 0.5);
	return vec2(1.0 - smoothstep(0.006, 0.026, d), exp(-d * 24.0));
}

void fragment() {
	float t = clamp(age / duration, 0.0, 1.0);
	float jump = floor(age * jumps);
	vec2 net = max(arcs(jump), arcs(jump - 1.0) * (1.0 - fract(age * jumps)) * 0.5);
	// Whole patches switch off as it dies out.
	float alive = smoothstep(0.0, 0.2, noise3(spot * 1.8 + jump * 4.1) - t * 0.75 + 0.05);
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	float fade = (1.0 - smoothstep(0.5, 1.0, t)) * (FRONT_FACING ? 1.0 : 0.45);
	float flash = exp(-age * 16.0);
	vec3 light = arc_color * (net.y * 0.8 * alive + edge * 0.5 + flash * 0.4) + core_color * (net.x * alive + flash * edge * 0.6);
	ALBEDO = light * fade;
	ALPHA = clamp(((net.x * 0.7 + net.y * 0.25) * alive + edge * 0.2 + flash * 0.15) * fade, 0.0, 0.85);
}
