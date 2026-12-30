shader_type spatial;
// The path of a blade: a curved, streaky cut that sweeps past and burns out behind its tip.
// It faces the camera. For a 2 x 2 m quad under a SkillVisual, which sets age, radius and variation.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.2;
// Radius of the skill area or of the unit, in meters.
instance uniform float radius = 1.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;
// Seconds before this cut starts.
instance uniform float delay = 0.0;
// Turns the cut, in degrees. 0 = from left to right, over the top.
instance uniform float turn = 0.0;
// 1, or -1 to cut the other way.
instance uniform float side = 1.0;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 glow_color : source_color = vec3(1.0, 0.55, 0.15);
uniform vec3 core_color : source_color = vec3(1.0, 0.97, 0.85);
// Size compared to the radius.
uniform float size = 2.3;
// How flat the arc looks. 1 = a round one.
uniform float flatness = 0.6;
// Width of the cut at its widest, as a share of its size.
uniform float width = 0.34;
// Seconds the tip takes to go around, and until the cut is gone.
uniform float sweep_time = 0.11;
uniform float duration = 0.34;
// Moved towards the camera by this share of the radius, so the body does not hide it.
uniform float push = 1.2;

void vertex() {
	float a = radians(turn);
	vec2 corner = VERTEX.xy * vec2(side, 1.0);
	corner = vec2(corner.x, corner.y * flatness);
	corner = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * corner;
	VERTEX = vec3(corner * radius * size, radius * push);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float time = age - delay;
	float r = length(p);
	// 0 where the cut starts, 1 where it ends.
	float along = 0.5 + atan(p.x, p.y + 0.0001) / 4.4;
	float tip = clamp(time / sweep_time, 0.0, 1.0) * 1.05;
	float t = clamp(time / duration, 0.0, 1.0);

	float body = sin(clamp(along, 0.0, 1.0) * PI);
	float thick = width * pow(body, 0.8) * (1.0 - t * 0.55);
	// 0 on the sharp outer edge, 1 on the inner one.
	float across = (0.93 - r) / max(thick, 0.001);
	float inside = step(0.0, across) * (1.0 - smoothstep(0.1, 1.0, across));
	float outer = exp(-abs(r - 0.93) * 34.0) * body;
	float shown = step(0.0, along) * step(along, 1.0) * (1.0 - smoothstep(tip - 0.06, tip, along)) * step(0.0, time);
	// The part cut first goes out first.
	float left = 1.0 - smoothstep(0.0, 1.0, t * 1.9 - along * 0.9);

	float streaks = noise(vec2(r * 34.0, along * 3.0 + variation));
	float torn = smoothstep(t * 0.95 - 0.15, t * 0.95 + 0.15, streaks);
	float blade = inside * torn * (0.45 + 0.75 * streaks);
	// Fades where it touches the ground, instead of being cut off.
	float raw_depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	float soft = clamp((VERTEX.z - behind.z / behind.w) / 0.25, 0.0, 1.0);
	float strength = shown * left * smoothstep(1.0, 0.96, r) * soft;
	vec3 light = glow_color * (blade * 1.3 + outer * 0.8) + core_color * (outer * outer * 1.5 + pow(inside, 3.0) * torn * 0.9);
	ALBEDO = light * strength;
	ALPHA = clamp((blade * 0.75 + outer * 0.7) * strength, 0.0, 0.92);
}
