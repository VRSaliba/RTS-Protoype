shader_type spatial;
// Tails of light behind the marks that circle a unit. It does not move by itself: it turns with
// the ControlVisual. For a flat plane of 2.6 x 2.6 m, with the marks 1 m from its middle.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 glow_color : source_color = vec3(1.0, 0.8, 0.2);
uniform vec3 core_color : source_color = vec3(1.0, 1.0, 0.85);
// How many marks there are.
uniform float marks = 3.0;
// On when the marks turn the other way (a negative Turn Speed).
uniform bool backwards = false;

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * 1.3;
	float r = length(p);
	// 0 right in front of a mark, 1 right behind it.
	float share = fract(atan(p.x, p.y) / TAU * marks);
	share = backwards ? 1.0 - share : share;
	float tail = pow(share, 2.2);
	float d = abs(r - 1.0);
	float core = (1.0 - smoothstep(0.012 * tail, 0.012 * tail + 0.015, d)) * tail;
	float glow = exp(-d * d * 260.0) * tail;
	ALBEDO = glow_color * glow * 0.75 + core_color * core * 0.7;
	ALPHA = clamp(glow * 0.3 + core * 0.5, 0.0, 0.8);
}
