shader_type spatial;
// Waves of energy that run over the ground with a sharp, ragged crest and flames trailing it.
// For a flat 2 x 2 m plane under a SkillVisual, which sets age, radius and variation.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.2;
// Radius of the skill area or of the unit, in meters.
instance uniform float radius = 1.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform vec3 glow_color : source_color = vec3(1.0, 0.35, 0.08);
uniform vec3 core_color : source_color = vec3(1.0, 0.9, 0.65);
// How far the waves reach, compared to the radius.
uniform float reach = 1.0;
// How many waves, and the seconds between them.
uniform int waves : hint_range(1, 4) = 1;
uniform float wave_gap = 0.2;
// Seconds a wave takes to run its way.
uniform float run_time = 0.55;
// On: the waves close in on the middle instead of leaving it.
uniform bool inward = false;
// How uneven the crest is.
uniform float raggedness = 0.16;
// How long the flames behind the crest are, as a share of the way.
uniform float trail = 0.4;

// Room for the glow outside the area.
const float MARGIN = 1.25;

void vertex() {
	VERTEX.xz *= radius * reach * MARGIN;
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * MARGIN;
	float r = length(p);
	vec2 way = p / max(r, 0.001);
	float out_or_in = inward ? -1.0 : 1.0;
	vec3 light = vec3(0.0);
	float cover = 0.0;
	for (int i = 0; i < waves; i++) {
		float time = age - float(i) * wave_gap;
		float t = clamp(time / run_time, 0.0, 1.0);
		float eased = 1.0 - pow(1.0 - t, 2.2);
		float front = inward ? 1.0 - eased * 0.85 : eased;
		// Skips the costly noise where this wave cannot be seen.
		float distance_behind = (front - r) * out_or_in;
		if (time < 0.0 || t >= 1.0 || distance_behind < -0.45 - raggedness * 0.5
				|| distance_behind > max(trail * 1.8, 0.45) + raggedness * 0.5) {
			continue;
		}
		float seed = variation + float(i) * 13.7;
		float rough = layered_noise(way * 3.5 + p * 1.5 + seed) - 0.5;
		// How far behind the crest this spot is.
		float behind = distance_behind + rough * raggedness;
		float flames = layered_noise(way * 9.0 + vec2(r * 2.0 - age * 5.0 * out_or_in) + seed);
		float tail = step(0.0, behind) * exp(-behind / (trail * 0.33)) * smoothstep(0.25, 0.75, flames + exp(-behind * 14.0) * 0.6);
		float crest = exp(-abs(behind) * 60.0);
		float glow = exp(-abs(behind) * 13.0) * 0.4;
		float fade = step(0.0, time) * smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.55, 1.0, t)) * (i == 0 ? 1.0 : 0.75);
		light += (glow_color * (tail * 0.95 + glow + crest * 0.6) + core_color * (crest * 0.85 + tail * tail * 0.45)) * fade;
		cover = max(cover, clamp(tail * 0.6 + crest * 0.7 + glow * 0.4, 0.0, 0.85) * fade);
	}
	float edge = smoothstep(MARGIN, MARGIN - 0.15, r);
	ALBEDO = light * edge;
	ALPHA = cover * edge;
}
