shader_type spatial;
// Interference on the ground: broken rings and blocks of static that jump around and drop out.
// For a flat 2 x 2 m plane under a SkillVisual, which sets age, radius and variation.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.2;
// Radius of the skill area or of the unit, in meters.
instance uniform float radius = 1.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform vec3 glow_color : source_color = vec3(0.6, 0.25, 1.0);
uniform vec3 core_color : source_color = vec3(0.95, 0.85, 1.0);
uniform float spread_time = 0.2;
// Seconds until everything has faded.
uniform float duration = 1.4;
// How many times per second the static changes.
uniform float jumps = 18.0;

// Room for the glow outside the area.
const float MARGIN = 1.2;

void vertex() {
	VERTEX.xz *= radius * MARGIN;
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * MARGIN;
	float jump = floor(age * jumps) + floor(variation * 10.0);
	// Whole strips slip to the side now and then.
	float strip = floor(p.y * 11.0);
	float slip = step(0.8, hash(vec2(strip, jump)));
	p.x += slip * (hash(vec2(jump, strip)) - 0.5) * 0.22;
	float r = length(p);
	float a = atan(p.y, p.x) / TAU + 0.5;
	float front = 1.0 - pow(1.0 - clamp(age / spread_time, 0.0, 1.0), 2.0);
	float fade = 1.0 - smoothstep(duration * 0.5, duration, age);
	float inside = 1.0 - smoothstep(front * 0.96, front * 0.98, r);

	// Rings that run outward, cut into pieces.
	float lane = r * 6.0 - age * 3.2;
	float ring_number = floor(lane);
	float pieces = 26.0;
	float piece = floor(a * pieces);
	float on = step(0.42, hash(vec2(piece, ring_number * 3.0 + floor(age * 5.0))));
	float line = exp(-abs(fract(lane) - 0.5) * 16.0) * on;

	// Blocks of static.
	float ring_cell = floor(r * 13.0);
	float cells = floor(6.0 + ring_cell * 5.0);
	float block = hash(vec2(floor(a * cells) + ring_cell * 17.0, jump));
	float bright = step(0.9, block);
	float dim = step(0.7, block) * 0.25;
	float scan = 0.7 + 0.3 * sin(p.y * radius * 70.0);

	float edge = abs(r - front * 0.98);
	float gap = step(0.12, hash(vec2(floor(a * 60.0), jump)));
	float edge_core = (1.0 - smoothstep(0.006, 0.016, edge)) * gap;
	float edge_glow = exp(-edge * 18.0);
	// The power fails for a moment while it dies out.
	float power = mix(step(0.45, hash(vec2(jump, 4.0))), 1.0, smoothstep(0.1, 0.7, fade)) * fade;

	float filled = (line * 0.8 + bright * 0.6 + dim) * inside * scan;
	vec3 light = glow_color * (filled * 1.1 + edge_glow * 0.75 + inside * 0.12);
	light += core_color * (edge_core + line * line * inside * 0.45 + bright * inside * 0.35);
	ALBEDO = light * power;
	ALPHA = clamp((inside * 0.4 + filled * 0.3 + edge_glow * 0.3 + edge_core * 0.4) * power, 0.0, 0.85) * smoothstep(MARGIN, 1.08, r);
}
