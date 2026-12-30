shader_type spatial;
// The surface of a WaterArea. It is not see-through, so that the circles on the ground are painted on it.
render_mode cull_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"
#include "res://Resources/shaders/terrain/terrain_outline.gdshaderinc"

uniform vec4 deep_color : source_color = vec4(0.03, 0.2, 0.32, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.12, 0.45, 0.5, 1.0);
uniform vec4 foam_color : source_color = vec4(0.85, 0.95, 0.95, 1.0);
// Meters from the shore where the water is deep.
uniform float shallow_width = 2.0;
uniform float foam_width = 0.3;
uniform float wave_height : hint_range(0.0, 1.0) = 0.25;
// Seconds of battle time.
uniform float age = 0.0;

varying vec3 local;

float waves(vec2 p) {
	return layered_noise(p * 0.9 + vec2(age * 0.22, age * 0.1)) + layered_noise(p * 1.4 - vec2(age * 0.12, age * 0.25));
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec2 p = local.xz;
	float depth = outline_depth(p);
	float height = waves(p);
	vec2 slope = vec2(waves(p + vec2(0.08, 0.0)), waves(p + vec2(0.0, 0.08))) - height;
	vec3 normal = normalize(vec3(-slope.x, 0.08 / max(wave_height, 0.01), -slope.y));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normal, 0.0)).xyz);

	float shallow = 1.0 - smoothstep(0.0, shallow_width, depth + (height - 1.0) * 0.8);
	vec3 color = mix(deep_color.rgb, shallow_color.rgb, shallow);
	// Light lines where the ripples meet.
	color += shallow_color.rgb * smoothstep(0.94, 1.0, 1.0 - abs(height - 1.0)) * 0.25;
	// A line of foam at the shore, and a second one that rolls in.
	float ragged = depth + (noise(p * 3.0 + age * 0.3) - 0.5) * 0.25;
	float rolling = fract(age * 0.12);
	float foam = 1.0 - smoothstep(foam_width * 0.4, foam_width, ragged);
	foam = max(foam, (1.0 - smoothstep(0.0, 0.08, abs(ragged - (1.0 - rolling) * 1.2))) * rolling * 0.5);
	ALBEDO = mix(color, foam_color.rgb, foam);
	ROUGHNESS = mix(0.12, 0.8, foam);
	SPECULAR = 0.5;
}
