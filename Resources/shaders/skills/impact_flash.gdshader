shader_type spatial;
// The flash of a hit: a hot core, uneven rays and a thin ring that race outward. It faces the
// camera. For a 2 x 2 m quad under a SkillVisual, which sets age, radius and variation.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.2;
// Radius of the skill area or of the unit, in meters.
instance uniform float radius = 1.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 glow_color : source_color = vec3(1.0, 0.5, 0.15);
uniform vec3 core_color : source_color = vec3(1.0, 0.95, 0.8);
// How far the longest rays reach, compared to the radius.
uniform float size = 2.6;
// Seconds the flash can be seen.
uniform float duration = 0.28;
// Higher = more and thinner rays.
uniform float ray_count = 7.0;
// How bright the ring is. 0 = no ring.
uniform float ring : hint_range(0.0, 1.0) = 0.3;
// Moved towards the camera by this share of the radius, so the body does not hide it.
uniform float push = 1.1;

void vertex() {
	VERTEX = vec3(VERTEX.xy * radius * size, radius * push);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec2 way = p / max(r, 0.001);
	float t = clamp(age / duration, 0.0, 1.0);
	float open = 1.0 - pow(1.0 - t, 4.0);
	float fade = pow(1.0 - t, 1.4);

	float wild = noise(way * ray_count + variation);
	float fine = noise(way * ray_count * 3.1 + variation * 1.7);
	float reach = mix(0.12, 1.0, pow(wild, 2.2)) * mix(0.35, 1.0, open);
	float along = clamp(1.0 - r / reach, 0.0, 1.0);
	// The rays leave the middle as the flash ages, so it opens up instead of just fading.
	float hollow = smoothstep(open * 0.45 - 0.25, open * 0.45 + 0.05, r);
	float rays = pow(along, 1.6) * smoothstep(0.35, 0.8, wild * 0.7 + fine * 0.5) * hollow;
	float core = exp(-r * r * mix(26.0, 60.0, t)) * (1.0 - t);
	float halo = exp(-r * r * 7.0) * 0.45;
	float front = open * 0.78;
	float line = exp(-abs(r - front) * 60.0) * ring * (0.5 + 0.5 * fine);

	// Fades where it touches the ground, instead of being cut off.
	float raw_depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	float soft = clamp((VERTEX.z - behind.z / behind.w) / 0.25, 0.0, 1.0);
	float edge = smoothstep(1.0, 0.75, r) * soft;
	vec3 light = glow_color * (rays * 1.8 + halo + line) + core_color * (core * 1.5 + rays * rays * 1.6 + line * 0.5);
	ALBEDO = light * fade * edge;
	ALPHA = clamp((core + rays + halo * 0.5 + line * 0.5) * fade * edge, 0.0, 0.9);
}
