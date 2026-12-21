shader_type spatial;
// Colored light on the edges of a model, drawn over its own materials (see BuffGlow).
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

// The alpha is how strong the glow is right now.
uniform vec4 glow_color : source_color = vec4(1.0);
// Higher = only the very edges glow.
uniform float edge_sharpness : hint_range(0.5, 8.0) = 3.0;
// How much the parts that face the camera glow too.
uniform float middle_glow : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), edge_sharpness);
	ALBEDO = glow_color.rgb;
	ALPHA = glow_color.a * mix(middle_glow, 1.0, edge);
}
