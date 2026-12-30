shader_type spatial;
// A spider web that shoots out over the ground, glistens, and tears apart at the end.
// For a flat 2 x 2 m plane under a SkillVisual, which sets age, radius and variation.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.2;
// Radius of the skill area or of the unit, in meters.
instance uniform float radius = 1.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform vec3 silk_color : source_color = vec3(0.93, 0.95, 1.0);
uniform vec3 glint_color : source_color = vec3(0.75, 0.88, 1.0);
uniform float strands = 17.0;
// Threads between two strands, from the middle to the edge.
uniform float threads = 11.0;
// Half the thickness of a thread, in meters.
uniform float thickness = 0.012;
// Seconds the web takes to open, and until it is gone.
uniform float open_time = 0.28;
uniform float duration = 4.0;

// Room for the loose ends outside the area.
const float MARGIN = 1.15;

void vertex() {
	VERTEX.xz *= radius * MARGIN;
}

// Where strand number i is, counted in strands around the circle.
float strand_place(float i) {
	return i + (hash(vec2(mod(i, strands), floor(variation))) - 0.5) * 0.55;
}

float thread(float d, float half_width) {
	float soft = fwidth(d) + 0.004;
	return 1.0 - smoothstep(half_width, half_width + soft, abs(d));
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * MARGIN;
	float r = length(p);
	vec2 meters = p * radius;
	float opened = 1.0 - pow(1.0 - clamp(age / open_time, 0.0, 1.0), 3.0);
	float place = (atan(p.y, p.x) / TAU + 0.5) * strands;
	place += (noise(meters * 2.2 + variation) - 0.5) * 0.12;

	// The two strands around this spot.
	float cell = floor(place);
	float before = strand_place(cell);
	float after = strand_place(cell + 1.0);
	if (place < before) {
		after = before;
		cell -= 1.0;
		before = strand_place(cell);
	} else if (place > after) {
		before = after;
		cell += 1.0;
		after = strand_place(cell + 1.0);
	}
	float share = clamp((place - before) / max(after - before, 0.01), 0.0, 1.0);
	float gap = min(place - before, after - place) / strands * TAU * r * radius;
	float reach = opened * (0.96 + 0.12 * hash(vec2(mod(cell + step(0.5, share), strands), variation)));
	float strand = thread(gap, thickness * mix(1.5, 0.8, r)) * step(r, reach);

	// The threads between them sag towards the middle.
	float sag = 1.0 - 0.15 * 4.0 * share * (1.0 - share);
	float lane = pow(r / sag, 0.8) * threads + (hash(vec2(mod(cell, strands), 7.0)) - 0.5) * 0.5;
	float lane_width = radius / threads;
	float cross_thread = thread((fract(lane) - 0.5) * lane_width, thickness * 0.75);
	cross_thread *= step(r, opened * 0.95 * sag) * step(0.1, hash(vec2(mod(cell, strands), floor(lane))));

	// It tears into pieces before it goes.
	float torn = smoothstep(duration * 0.72, duration, age);
	float left = smoothstep(torn * 1.15 - 0.15, torn * 1.15, layered_noise(meters * 1.4 + variation) + 0.08);
	float silk = max(strand, cross_thread * 0.85) * left;
	// Drops of dew that light up in turns.
	float dew = pow(noise(meters * 6.0 + vec2(age * 0.8, 0.0) + variation), 7.0) * silk;
	float film = (1.0 - smoothstep(opened * 0.75, opened, r)) * left * (0.1 + 0.14 * layered_noise(meters * 2.0 + variation));
	float hub = exp(-r * r * 70.0) * left * opened;
	float flash = exp(-abs(r - opened) * 14.0) * exp(-age * 7.0) * smoothstep(MARGIN, 1.0, r);

	float fade = 1.0 - smoothstep(duration * 0.92, duration, age);
	float cover = clamp(silk * 0.92 + film + hub * 0.7 + flash * 0.3, 0.0, 1.0);
	ALBEDO = (silk_color * cover + glint_color * (dew * 3.0 + flash * 0.7)) * fade;
	ALPHA = cover * fade;
}
