shader_type spatial;
// Electricity crawling over the ground inside a circle with a crackling edge.
// For a flat 2 x 2 m plane under a SkillVisual, which sets age, radius and variation.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.3;
// Radius of the skill's area, in meters.
instance uniform float radius = 2.5;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform vec3 arc_color : source_color = vec3(0.2, 0.55, 1.0);
uniform vec3 core_color : source_color = vec3(0.85, 0.95, 1.0);
// Seconds before the electricity spreads, and how long it takes to reach the edge.
uniform float delay = 0.02;
uniform float spread_time = 0.22;
// Seconds until everything has faded.
uniform float duration = 1.25;
// How many times per second the arcs jump to another place.
uniform float jumps = 14.0;

// Room for the glow outside the area.
const float MARGIN = 1.3;

void vertex() {
	VERTEX.xz *= radius * MARGIN;
}

// A net of thin arcs. x is the bright core and y the glow around it.
vec2 arcs(vec2 p, float jump) {
	vec2 bent = p + (vec2(layered_noise(p * 1.6 + jump * 3.7), layered_noise(p * 1.6 + 40.0 - jump * 2.9)) - 0.5) * 1.5;
	float d = abs(noise(bent * 1.15 + jump * 11.3) - 0.5);
	return vec2(1.0 - smoothstep(0.004, 0.022, d), exp(-d * 24.0));
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * MARGIN;
	vec2 meters = p * radius + variation;
	float r = length(p);
	float time = age - delay;
	float spread = clamp(time / spread_time, 0.0, 1.0);
	float front = 1.0 - pow(1.0 - spread, 2.0);
	float fade = (1.0 - smoothstep(duration * 0.45, duration, age)) * step(0.0, time);
	float jump = floor(age * jumps);

	float inside = 1.0 - smoothstep(front * 0.93, front, r);
	vec2 net = arcs(meters, jump);
	// The arcs that just went out leave a weak afterglow.
	vec2 before = arcs(meters, jump - 1.0) * (1.0 - fract(age * jumps)) * 0.5;
	// Whole patches switch off as it dies out.
	float alive = smoothstep(0.0, 0.15, noise(meters * 0.9 + jump * 5.1) - (1.0 - fade) * 0.9 + 0.1);
	net = max(net, before) * inside * alive;

	float shake = (layered_noise(vec2(atan(p.y, p.x) * 5.0, jump * 3.0) + meters * 0.8) - 0.5) * 0.13;
	float edge = abs(r - front * 0.97 + shake);
	float edge_core = 1.0 - smoothstep(0.004, 0.018, edge);
	float edge_glow = exp(-edge * 17.0);

	float flash = exp(-time * 9.0) * exp(-r * r * 2.2) * smoothstep(MARGIN, 0.6, r) * step(0.0, time);
	vec3 light = arc_color * (net.y * 0.75 + edge_glow * 0.75 + inside * 0.14 + flash * 1.4);
	light += core_color * (net.x + edge_core + flash * 0.7);
	ALBEDO = light * fade;
	// Darkens the ground a little, so the light also shows on bright floors.
	ALPHA = clamp((inside * 0.42 + net.y * 0.2 + edge_glow * 0.25) * fade, 0.0, 0.8);
}
