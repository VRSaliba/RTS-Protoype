shader_type spatial;
// Colored light on the edges of a model, drawn over its own materials (see BuffGlow). Bright
// wisps rise through it.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

// The alpha is how strong the glow is right now.
uniform vec4 glow_color : source_color = vec4(1.0);
// Higher = only the very edges glow.
uniform float edge_sharpness : hint_range(0.5, 8.0) = 3.0;
// How much the parts that face the camera glow too.
uniform float middle_glow : hint_range(0.0, 1.0) = 0.0;
// How strong the wisps are.
uniform float wisps : hint_range(0.0, 1.0) = 0.6;
// How far the wisps have risen, in meters.
uniform float rise = 0.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), edge_sharpness);
	float wisp = noise3(vec3(world.xz * 3.5, (world.y - rise) * 1.8).xzy);
	wisp = smoothstep(0.45, 0.8, wisp) * wisps;
	ALBEDO = mix(glow_color.rgb, vec3(1.0), wisp * edge * 0.35 * max(glow_color.r, max(glow_color.g, glow_color.b)));
	ALPHA = glow_color.a * clamp(mix(middle_glow, 1.0, edge) * (1.0 + wisp) + wisp * 0.22, 0.0, 1.0);
}
