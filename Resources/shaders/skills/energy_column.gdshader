shader_type spatial;
// Streaks of light that rush up around a body.
// For a cylinder without caps, 1 m radius and 1 m high, centered on its middle, under a
// SkillVisual, which sets age, radius and variation.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.2;
// Radius of the skill area or of the unit, in meters.
instance uniform float radius = 1.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform vec3 glow_color : source_color = vec3(0.3, 1.0, 0.45);
uniform vec3 core_color : source_color = vec3(0.92, 1.0, 0.85);
// Width compared to the radius, and height in meters.
uniform float width = 1.25;
uniform float height = 2.4;
// How much wider it is at the top.
uniform float spread = 0.15;
// How fast the streaks rise, and how many there are.
uniform float speed = 3.5;
uniform float streaks = 5.0;
// Higher = wild flames instead of straight streaks.
uniform float wildness : hint_range(0.0, 1.0) = 0.0;
// Seconds until everything has faded.
uniform float duration = 1.0;

varying vec3 spot;

void vertex() {
	spot = vec3(normalize(VERTEX.xz), VERTEX.y + 0.5);
	float wide = radius * width * (1.0 + spread * spot.z);
	VERTEX = vec3(spot.x * wide, spot.z * height, spot.y * wide);
}

void fragment() {
	float up = spot.z;
	vec2 way = normalize(spot.xy);
	float t = clamp(age / duration, 0.0, 1.0);
	float risen = 1.0 - pow(1.0 - clamp(age / (duration * 0.45), 0.0, 1.0), 2.0);
	vec2 bent = way * streaks;
	bent += (vec2(noise3(vec3(way * 3.0, up * 3.0 - age * speed)), noise3(vec3(way * 3.0 + 9.0, up * 3.0 - age * speed))) - 0.5) * wildness * 3.5;
	float slow = noise3(vec3(bent + variation, up * mix(0.9, 2.6, wildness) - age * speed));
	float fast = noise3(vec3(bent * 2.6 + variation, up * mix(1.4, 4.0, wildness) - age * speed * 1.7));
	float pattern = slow * 0.65 + fast * 0.35;
	// Harder to pass the higher it gets, so the streaks end in points.
	float need = 0.42 + up * 0.32 + t * t * 0.3;
	float streak = smoothstep(need, need + 0.16, pattern);
	float hot = smoothstep(need + 0.12, need + 0.3, pattern);
	float foot = exp(-up * 7.0) * 0.3;
	float fade = smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.45, 1.0, t));
	fade *= (1.0 - smoothstep(risen * 0.85, risen + 0.02, up)) * smoothstep(0.0, 0.14, up) * smoothstep(1.0, 0.8, up);
	fade *= FRONT_FACING ? 1.0 : 0.6;
	ALBEDO = (glow_color * (streak * 0.85 + foot) + core_color * hot * 0.8) * fade;
	ALPHA = clamp((streak * 0.42 + hot * 0.3 + foot * 0.3) * fade, 0.0, 0.8);
}
