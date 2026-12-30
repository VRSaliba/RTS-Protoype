shader_type spatial;
// A flower of soft light that blooms on the ground, with bright veins flowing through it.
// For a flat 2 x 2 m plane under a SkillVisual, which sets age, radius and variation.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.2;
// Radius of the skill area or of the unit, in meters.
instance uniform float radius = 1.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform vec3 glow_color : source_color = vec3(0.3, 1.0, 0.45);
uniform vec3 core_color : source_color = vec3(0.95, 1.0, 0.8);
// The color in the middle of the flower.
uniform vec3 heart_color : source_color = vec3(1.0, 0.8, 0.25);
// How far it reaches, compared to the radius.
uniform float reach = 1.0;
uniform float petals = 6.0;
// Seconds it takes to bloom, and until it has faded.
uniform float bloom_time = 0.4;
uniform float duration = 1.6;

// Room for the glow outside the area.
const float MARGIN = 1.2;

void vertex() {
	VERTEX.xz *= radius * reach * MARGIN;
}

// Distance to the border of a flower. Positive inside it.
float flower(vec2 p, float turned, float scale) {
	float a = atan(p.y, p.x) + turned;
	float petal = 0.72 + 0.28 * sqrt(abs(cos(a * petals * 0.5)));
	return petal * scale - length(p);
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * MARGIN;
	float r = length(p);
	float bloom = 1.0 - pow(1.0 - clamp(age / bloom_time, 0.0, 1.0), 3.0);
	float fade = 1.0 - smoothstep(duration * 0.5, duration, age);
	float turned = variation + (1.0 - bloom) * 1.4 + age * 0.12;

	float big = flower(p, turned, bloom * 0.98);
	float small = flower(p, turned + PI / petals, bloom * 0.6);
	float inside = smoothstep(0.0, 0.03, big);
	float outline = exp(-abs(big) * 42.0) + exp(-abs(small) * 55.0) * 0.55;
	float sheen = inside * (0.16 + 0.3 * exp(-abs(big) * 7.0)) + smoothstep(0.0, 0.03, small) * 0.14;

	// Veins of light that flow from the middle to the tips.
	vec2 meters = p * radius * reach;
	vec2 bent = meters * 1.2 + (vec2(layered_noise(meters + variation), layered_noise(meters + 31.0 + variation)) - 0.5) * 1.3;
	bent -= p / max(r, 0.05) * age * 0.9;
	float vein = pow(1.0 - abs(noise(bent * 1.7) * 2.0 - 1.0), 9.0) * inside * smoothstep(0.02, 0.3, r);
	float pulse = exp(-abs(r - fract(age * 1.1) * 1.1) * 9.0) * inside;
	float heart = exp(-r * r * 16.0) * bloom;

	vec3 light = glow_color * (outline * 0.8 + sheen + vein * 0.55 + pulse * 0.22);
	light += core_color * (outline * outline * 0.45 + vein * pulse * 0.9) + heart_color * heart * 0.8;
	float edge = smoothstep(MARGIN, 1.0, r);
	ALBEDO = light * fade * edge;
	ALPHA = clamp((inside * 0.26 + outline * 0.4 + vein * 0.2 + heart * 0.4) * fade * edge, 0.0, 0.85);
}
