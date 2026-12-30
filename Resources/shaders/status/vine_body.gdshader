shader_type spatial;
// Knotty bark for the vines and thorns of the root snare. It can braid a ring into a wavy vine and
// bend a thorn.
render_mode cull_back;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

uniform vec3 dark_color : source_color = vec3(0.12, 0.18, 0.06);
uniform vec3 bark_color : source_color = vec3(0.3, 0.42, 0.15);
uniform vec3 tip_color : source_color = vec3(0.85, 0.9, 0.55);
// How far a ring of 1 m radius waves up, down, in and out, in meters. 0 = not at all.
uniform float braid = 0.0;
uniform float waves = 7.0;
// Bends a thorn outward, in meters at its tip.
uniform float bend = 0.0;
// How strongly the tip of a thorn takes the tip color.
uniform float tip : hint_range(0.0, 1.0) = 0.0;
// Two vines with half a turn between them (0 and 3.14) make a braid.
instance uniform float phase = 0.0;

varying vec3 spot;

void vertex() {
	spot = VERTEX;
	float knots = noise3(VERTEX * 7.0 + phase) - 0.5;
	if (braid > 0.0) {
		float a = atan(VERTEX.x, VERTEX.z) * waves + phase;
		vec2 way = normalize(VERTEX.xz);
		VERTEX.xz += way * cos(a) * braid;
		VERTEX.y += sin(a) * braid;
		VERTEX += NORMAL * knots * 0.05;
	} else {
		float up = VERTEX.y + 0.5;
		VERTEX.z += up * up * bend;
		VERTEX.xz *= 1.0 + knots * 0.5;
	}
}

void fragment() {
	float grain = noise3(spot * vec3(26.0, 9.0, 26.0));
	float moss = noise3(spot * 5.0 + 3.0);
	vec3 color = mix(dark_color, bark_color, grain * 0.75 + moss * 0.4);
	color = mix(color, tip_color, tip * smoothstep(-0.1, 0.5, spot.y));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = color;
	ROUGHNESS = 0.6;
	EMISSION = bark_color * (0.12 + rim * 0.6);
}
