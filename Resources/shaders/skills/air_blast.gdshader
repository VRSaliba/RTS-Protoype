shader_type spatial;
// A dome of pushed air that grows and bends what is seen through its edge.
// For a half sphere of 1 m radius under a SkillVisual, which sets age and radius.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear, repeat_disable;

// Seconds since the effect started.
instance uniform float age = 0.15;
// Radius of the skill's area, in meters.
instance uniform float radius = 3.0;

uniform vec3 rim_color : source_color = vec3(1.0, 0.95, 0.85);
// Seconds the dome takes to grow and fade.
uniform float duration = 0.38;
// Height of the dome compared to its radius.
uniform float flatness = 0.55;
// How strongly it bends what is behind it.
uniform float bending = 0.06;

void vertex() {
	float t = clamp(age / duration, 0.0, 1.0);
	VERTEX *= vec3(1.0, flatness, 1.0) * radius * (0.15 + 0.95 * (1.0 - pow(1.0 - t, 3.0)));
	NORMAL = normalize(NORMAL / vec3(1.0, flatness, 1.0));
}

void fragment() {
	float strength = 1.0 - clamp(age / duration, 0.0, 1.0);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 behind = textureLod(screen_texture, SCREEN_UV - NORMAL.xy * edge * bending * strength, 0.0).rgb;
	ALBEDO = behind + rim_color * edge * strength * 0.45;
	ALPHA = clamp(edge * 2.5, 0.0, 1.0) * smoothstep(0.0, 0.25, strength);
}
