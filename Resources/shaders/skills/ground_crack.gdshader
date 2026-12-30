shader_type spatial;
// Ground that cracks open and glows as a blast runs over it, then cools down and fades.
// For a flat 2 x 2 m plane under a SkillVisual, which sets age, radius and variation.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.3;
// Radius of the skill's area, in meters.
instance uniform float radius = 3.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform vec3 hot_color : source_color = vec3(1.0, 0.42, 0.1);
uniform vec3 crest_color : source_color = vec3(1.0, 0.86, 0.62);
uniform vec3 burnt_color : source_color = vec3(0.07, 0.05, 0.04);
// How far the cracks reach, compared to the radius.
uniform float reach = 1.0;
// Higher = more and thinner cracks.
uniform float detail = 1.15;
// Seconds the blast takes to reach the edge of the area.
uniform float spread_time = 0.32;
// Seconds until the cracks stop glowing.
uniform float cooling_time = 0.9;
// Seconds until everything has faded.
uniform float duration = 1.9;

// Room for the uneven edge outside the area.
const float MARGIN = 1.25;

void vertex() {
	VERTEX.xz *= radius * reach * MARGIN;
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * MARGIN;
	vec2 meters = p * radius * reach + variation;
	float r = length(p);
	float spread = clamp(age / spread_time, 0.0, 1.0);
	float front = 1.0 - pow(1.0 - spread, 3.0);
	float rough = layered_noise(meters * 1.7) - 0.5;
	float reached = 1.0 - smoothstep(front - 0.04, front, r + rough * 0.12);
	float fade = 1.0 - smoothstep(duration * 0.55, duration, age);

	// Cracks: wide in the middle, hair-thin at the edge.
	float opening = mix(0.085, 0.0, smoothstep(0.1, 1.05, r + rough * 0.35));
	float d = crack_distance(meters * detail + rough * 0.7);
	float crack = (1.0 - smoothstep(opening * 0.5, opening + 0.012, d)) * step(0.002, opening) * reached;
	float heat = pow(1.0 - clamp(age / cooling_time, 0.0, 1.0), 1.5) * (1.0 - smoothstep(0.3, 1.05, r));
	float halo = exp(-d * 9.0) * reached * heat;

	// The bright crest running outward.
	float crest = smoothstep(front - 0.22, front, r + rough * 0.1) * reached * pow(1.0 - spread, 0.7);

	float burnt = (1.0 - smoothstep(0.2, 0.95, r + rough * 0.6)) * reached * 0.45;
	float cover = max(max(burnt, crack * 0.92), crest * 0.7) * fade;
	vec3 light = hot_color * (crack * heat * 2.2 + halo * 0.75);
	light += vec3(1.0, 0.9, 0.6) * crack * heat * heat * 1.2;
	light += crest_color * crest * 0.85;
	ALBEDO = burnt_color * cover * (1.0 - crest) + light * fade;
	ALPHA = clamp(cover, 0.0, 1.0);
}
