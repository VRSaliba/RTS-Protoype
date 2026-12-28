shader_type spatial;
// A bolt of lightning that strikes the ground and flickers out. It stands upright and turns
// to the camera. For a 1 x 1 m quad with its bottom edge on the ground, under a SkillVisual,
// which sets age, radius and variation.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.1;
// Radius of the skill's area, in meters.
instance uniform float radius = 2.5;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;
// Seconds before this bolt strikes.
instance uniform float delay = 0.0;
// Where it strikes, as a share of the radius from the middle.
instance uniform vec2 spot = vec2(0.0);
// Width and height of the quad, in meters.
instance uniform vec2 bolt_size = vec2(3.0, 7.0);

uniform vec3 glow_color : source_color = vec3(0.2, 0.5, 1.0);
uniform vec3 core_color : source_color = vec3(0.9, 0.97, 1.0);
// Seconds a bolt can be seen.
uniform float duration = 0.34;
// Half the thickness of the bright core, in meters.
uniform float thickness = 0.035;

void vertex() {
	vec3 ground = (MODEL_MATRIX * vec4(spot.x * radius, 0.0, spot.y * radius, 1.0)).xyz;
	vec3 side = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 world = ground + side * VERTEX.x * bolt_size.x + vec3(0.0, VERTEX.y * bolt_size.y, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

// How far to the side the bolt is at this height, in meters.
float path(float height, float seed) {
	float big = noise(vec2(height * 0.9, seed)) - 0.5;
	float middle = noise(vec2(height * 2.7, seed + 9.0)) - 0.5;
	float small = noise(vec2(height * 8.0, seed + 21.0)) - 0.5;
	return (big * 1.3 + middle * 0.6 + small * 0.2) * smoothstep(0.0, 1.2, height);
}

void fragment() {
	float time = age - delay;
	float height = (1.0 - UV.y) * bolt_size.y;
	float x = (UV.x - 0.5) * bolt_size.x;
	// It jumps to a new shape a few times while it lasts.
	float seed = variation + delay * 97.0 + spot.x * 13.0 + floor(time * 16.0) * 5.3;
	float main_x = path(height, seed);
	float d = abs(x - main_x);

	// Two branches leave the bolt and thin out on their way down.
	float branches = 0.0;
	for (int i = 0; i < 2; i++) {
		float start = bolt_size.y * (0.4 + 0.35 * hash(vec2(seed, float(i))));
		float down = start - height;
		float way = i == 0 ? 1.0 : -1.0;
		float branch_x = path(start, seed) + way * down * 0.45 + path(down * 1.4, seed + 50.0 + float(i) * 8.0) * 0.6;
		float reach = bolt_size.y * 0.32;
		float thin = step(0.0, down) * (1.0 - smoothstep(0.0, reach, down));
		float branch_d = abs(x - branch_x);
		branches += thin * ((1.0 - smoothstep(0.0, thickness * 0.7, branch_d)) + exp(-branch_d * 14.0) * 0.4);
	}

	float flicker = 0.65 + 0.35 * hash(vec2(floor(time * 40.0), variation));
	float shown = step(0.0, time) * (1.0 - smoothstep(duration * 0.3, duration, time)) * flicker;
	float sides = smoothstep(0.5, 0.35, abs(UV.x - 0.5));
	float top = smoothstep(0.0, 0.3, UV.y);
	shown *= sides * top;
	float core = 1.0 - smoothstep(thickness * 0.4, thickness, d);
	float glow = exp(-d * 9.0) + exp(-d * 2.6) * 0.28;
	ALBEDO = (core_color * (core + branches * 0.8) + glow_color * (glow + branches * 0.6)) * shown;
	ALPHA = clamp((core + glow * 0.45 + branches * 0.5) * shown, 0.0, 1.0);
}
