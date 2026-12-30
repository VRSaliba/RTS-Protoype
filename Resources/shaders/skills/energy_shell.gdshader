shader_type spatial;
// A shell of glowing plates, like the armor of a beetle, that closes around a body, takes a last
// sheen and breaks off plate by plate.
// For a sphere of 1 m radius under a SkillVisual, which sets age, radius and variation.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.2;
// Radius of the skill area or of the unit, in meters.
instance uniform float radius = 1.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform vec3 glow_color : source_color = vec3(0.2, 0.5, 1.0);
uniform vec3 core_color : source_color = vec3(0.85, 0.95, 1.0);
// Size compared to the radius, and height compared to its width.
uniform float size = 1.35;
uniform float tallness = 1.0;
// Higher = more and smaller plates.
uniform float plates = 2.6;
// Seconds it takes to close, and until it is gone.
uniform float close_time = 0.28;
uniform float duration = 1.1;

varying vec3 spot;

void vertex() {
	spot = VERTEX;
	VERTEX *= vec3(1.0, tallness, 1.0) * radius * size;
	NORMAL = normalize(NORMAL / vec3(1.0, tallness, 1.0));
}

vec3 random3(vec3 p) {
	return vec3(hash(p.xy + p.z * 17.3), hash(p.yz + p.x * 11.7 + 5.0), hash(p.zx + p.y * 23.1 + 9.0));
}

void fragment() {
	// The nearest two cells: their difference is the distance to the seam between two plates.
	vec3 q = spot * plates + variation;
	vec3 cell = floor(q);
	float first = 8.0;
	float second = 8.0;
	vec3 plate = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 other = cell + vec3(float(x), float(y), float(z));
				float d = distance(q, other + 0.15 + random3(other) * 0.7);
				if (d < first) {
					second = first;
					first = d;
					plate = other;
				} else {
					second = min(second, d);
				}
			}
		}
	}
	float seam = second - first;
	float own = hash(plate.xy + plate.z * 7.7);

	float closing = clamp(age / close_time, 0.0, 1.0) * 2.5 - 1.2;
	float there = 1.0 - smoothstep(closing - 0.1, closing, spot.y);
	float front = exp(-abs(spot.y - closing) * 7.0) * (1.0 - smoothstep(close_time, close_time * 1.6, age));
	float ending = clamp((age - duration * 0.5) / (duration * 0.5), 0.0, 1.0);
	float left = 1.0 - smoothstep(own * 0.75, own * 0.75 + 0.25, ending);

	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.2);
	float line = 1.0 - smoothstep(0.015, 0.05, seam);
	float line_glow = exp(-seam * 9.0);
	float sheen = exp(-abs(spot.y + spot.x * 0.6 + 1.6 - age / duration * 5.0) * 5.0);
	float body = 0.08 + own * 0.12 + edge * 0.65 + sheen * 0.35;
	float strength = there * left * (FRONT_FACING ? 1.0 : 0.3);
	vec3 light = glow_color * (body + line_glow * 0.55 + front * 0.9);
	light += core_color * (line * (0.35 + edge * 0.5 + sheen * 0.6) + front * line_glow * 0.8);
	ALBEDO = light * strength;
	ALPHA = clamp((body * 0.55 + line * 0.4 + front * 0.3) * strength, 0.0, 0.8);
}
