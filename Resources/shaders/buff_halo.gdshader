shader_type spatial;
// Colored light around the outline of a model (see BuffGlow). It draws the inside of a slightly
// bigger copy of the mesh, placed behind the model, so only its border can be seen.
render_mode unshaded, blend_mix, cull_front, shadows_disabled, skip_vertex_transform;

// The alpha is how strong the glow is right now.
uniform vec4 glow_color : source_color = vec4(1.0);
// How far the halo reaches out of the model, in meters.
uniform float width : hint_range(0.0, 0.5) = 0.05;
// How far behind the model it is drawn, in meters. It hides the borders between its parts.
uniform float push_back : hint_range(0.0, 2.0) = 0.35;

void vertex() {
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz + NORMAL * width;
	// Straight away from the camera, so it stays at the same place on the screen.
	VERTEX *= 1.0 + push_back / length(VERTEX);
}

void fragment() {
	ALBEDO = glow_color.rgb;
	ALPHA = glow_color.a;
}
