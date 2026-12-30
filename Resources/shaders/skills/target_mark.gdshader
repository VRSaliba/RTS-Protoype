shader_type spatial;
// A target sight that closes in on a unit, locks on with a flash and fades.
// For a flat 2 x 2 m plane under a SkillVisual, which sets age, radius and variation.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.2;
// Radius of the skill area or of the unit, in meters.
instance uniform float radius = 1.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform vec3 glow_color : source_color = vec3(1.0, 0.08, 0.3);
uniform vec3 core_color : source_color = vec3(1.0, 0.85, 0.88);
// How big the sight is once it has locked on, compared to the radius.
uniform float size = 1.75;
// Seconds until it locks on, and until it has faded.
uniform float lock_time = 0.32;
uniform float duration = 1.4;

// Room for the sight while it closes in.
const float MARGIN = 2.0;

void vertex() {
	VERTEX.xz *= radius * size * MARGIN;
}

float line(float d, float half_width) {
	return (1.0 - smoothstep(half_width, half_width + 0.014, abs(d))) + exp(-abs(d) * 20.0) * 0.4;
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * MARGIN;
	float closing = pow(1.0 - clamp(age / lock_time, 0.0, 1.0), 3.0);
	float turned = closing * 2.6 + age * 0.25;
	p = mat2(vec2(cos(turned), sin(turned)), vec2(-sin(turned), cos(turned))) * p;
	p /= 1.0 + closing * 0.9;
	float r = length(p);
	float a = atan(p.y, p.x);

	// Four thick arcs with a notch pointing inward, and a thin dashed ring that turns the other way.
	float quarter = abs(fract(a / (TAU * 0.25)) - 0.5) * 2.0;
	float arcs = line(r - 0.95, 0.03) * smoothstep(0.78, 0.7, quarter);
	float ticks = line(abs(quarter) * r * 0.785, 0.016) * smoothstep(0.52, 0.58, r) * smoothstep(1.0, 0.9, r);
	float dash = step(0.45, fract((a - age * 1.6) / TAU * 28.0));
	float thin = line(r - 0.74, 0.006) * dash;
	float sweep = pow(fract((a + age * 5.0) / TAU), 5.0) * smoothstep(0.95, 0.9, r) * 0.4;

	float since = age - lock_time;
	float locked = step(0.0, since) * exp(-since * 7.0);
	float ping = step(0.0, since) * exp(-abs(r - 0.95 - since * 2.2) * 26.0) * exp(-since * 5.0);
	float fade = smoothstep(0.0, 0.1, age) * (1.0 - smoothstep(duration * 0.6, duration, age));
	float shape = arcs + ticks * 0.9 + thin * 0.7;
	vec3 light = glow_color * (shape + sweep + ping + locked * smoothstep(0.95, 0.4, r) * 0.6);
	light += core_color * (shape * shape * (0.3 + locked) + ping * 0.4);
	float edge = smoothstep(MARGIN, MARGIN - 0.3, r);
	ALBEDO = light * fade * edge;
	ALPHA = clamp((shape * 0.65 + sweep * 0.5 + smoothstep(1.0, 0.9, r) * 0.2) * fade * edge, 0.0, 0.88);
}
