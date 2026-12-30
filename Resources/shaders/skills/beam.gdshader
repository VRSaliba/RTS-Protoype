shader_type spatial;
// The path of a shot that goes through everything: a hot line that races forward, frays and burns
// out. It is turned to the camera around its path. For a 1 x 1 m quad under a SkillVisual, which sets
// age, radius (its length) and variation. It starts at the node and points to +Z.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// Seconds since the effect started.
instance uniform float age = 0.1;
// Length of the skill area, in meters.
instance uniform float radius = 5.0;
// A random number, so no two casts look the same.
instance uniform float variation = 0.0;

uniform vec3 glow_color : source_color = vec3(1.0, 0.5, 0.12);
uniform vec3 core_color : source_color = vec3(1.0, 0.95, 0.8);
// Width with the glow around it, in meters.
uniform float width = 1.2;
// Seconds the head takes to get to the end, and until the line is gone.
uniform float run_time = 0.08;
uniform float duration = 0.5;

void vertex() {
	vec3 along = normalize(MODEL_MATRIX[2].xyz);
	vec3 side = normalize(cross(along, CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) + vec3(0.0001));
	vec3 world = MODEL_MATRIX[3].xyz + along * (VERTEX.x + 0.5) * radius + side * VERTEX.y * width;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	float along = UV.x;
	float t = clamp(age / duration, 0.0, 1.0);
	float head = clamp(age / run_time, 0.0, 1.0) * 1.02;
	float shown = smoothstep(head, head - 0.03, along) * smoothstep(0.0, 0.03, along) * smoothstep(1.0, 0.94, along);
	// The part next to the gun goes out first.
	float left = 1.0 - smoothstep(0.0, 1.0, t * 1.7 - along * 0.7);

	// The line starts straight and frays while it burns out.
	float wave = noise(vec2(along * radius * 1.6 + variation, age * 5.0)) - 0.5;
	float y = abs((UV.y - 0.5) * 2.0 + wave * t * 0.7);
	float streaks = noise(vec2(along * radius * 2.5 - age * 30.0 + variation, y * 7.0));
	float core = smoothstep(0.16 * (1.0 - t), 0.02, y);
	float glow = exp(-y * y * mix(14.0, 7.0, t)) * smoothstep(1.0, 0.6, y) * (0.35 + 0.85 * streaks);
	float strength = shown * left;
	ALBEDO = (glow_color * glow * 1.1 + core_color * core * 1.3) * strength;
	ALPHA = clamp((core * 0.8 + glow * 0.4) * strength, 0.0, 0.95);
}
