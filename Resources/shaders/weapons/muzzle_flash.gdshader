shader_type spatial;
// The flash of a gun: a jet of flame with side tongues, turned to the camera around the direction
// of the shot. For a 1 x 1 m quad at the muzzle whose -Z points along the shot (see GunEffects). A
// black color makes a puff of dark smoke.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// 0 when the shot leaves, 1 when the flash is over.
instance uniform float progress = 0.2;
// A random number, so no two shots look the same.
instance uniform float variation = 0.0;
instance uniform vec4 shot_color : source_color = vec4(1.0, 0.72, 0.2, 1.0);
// Length and width, in meters.
instance uniform vec2 flash_size = vec2(0.8, 0.5);

void vertex() {
	vec3 along = -normalize(MODEL_MATRIX[2].xyz);
	vec3 side = normalize(cross(along, CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) + vec3(0.0001));
	// Starts a little behind the tip, so the glow goes around it.
	float forward = (VERTEX.x + 0.5) * 1.2 - 0.2;
	vec3 world = MODEL_MATRIX[3].xyz + along * forward * flash_size.x + side * VERTEX.y * flash_size.y;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	float x = UV.x * 1.2 - 0.2;
	float y = (UV.y - 0.5) * 2.0;
	float grow = 1.0 - pow(1.0 - progress, 3.0);
	float lumps = noise(vec2(x * 5.0 - progress * 4.0, y * 3.0) + variation);
	// The jet: narrow at the muzzle, widest in the first half, pointed at the end.
	float reach = 0.55 + 0.45 * grow;
	float share = clamp(x / reach, 0.0, 1.0);
	float wide = 0.42 * pow(share, 0.45) * pow(1.0 - share, 0.8) * 1.6 * (0.6 + 0.8 * lumps);
	float jet = smoothstep(wide, wide * 0.3, abs(y)) * step(0.0, x) * step(0.001, wide);
	// Two short tongues to the sides.
	float tongue = exp(-abs(abs(y) - x * 1.9) * 16.0) * smoothstep(0.42, 0.05, x) * step(0.0, x);
	vec2 from_tip = vec2(x * (x < 0.0 ? 7.0 : 2.2), y * 1.2);
	float glow = exp(-dot(from_tip, from_tip) * 5.0);
	float fade = pow(1.0 - progress, 1.3) * smoothstep(1.0, 0.7, abs(y)) * smoothstep(-0.2, -0.1, x);
	// How much light the shot gives: none for a black one.
	float power = max(shot_color.r, max(shot_color.g, shot_color.b));
	float hot = pow(jet, 2.0) * (1.0 - share * 0.8);
	ALBEDO = (shot_color.rgb * (jet * 1.1 + tongue * 0.7 + glow * 0.7) + vec3(1.0, 0.97, 0.88) * power * (hot + glow * glow * 0.8)) * fade;
	ALPHA = clamp((jet * 0.75 + tongue * 0.4 + glow * 0.4) * fade, 0.0, 0.92);
}
