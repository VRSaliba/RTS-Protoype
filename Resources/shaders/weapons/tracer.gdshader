shader_type spatial;
// A bullet in flight: a white-hot head and a tail of light, turned to the camera around its path.
// For a 1 x 1 m quad whose -Z points along the shot (see GunEffects).
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

instance uniform vec4 shot_color : source_color = vec4(1.0, 0.72, 0.2, 1.0);
// Length and width with the glow around it, in meters.
instance uniform vec2 bullet_size = vec2(0.5, 0.2);

void vertex() {
	vec3 along = -normalize(MODEL_MATRIX[2].xyz);
	vec3 side = normalize(cross(along, CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) + vec3(0.0001));
	vec3 world = MODEL_MATRIX[3].xyz + along * VERTEX.x * bullet_size.x + side * VERTEX.y * bullet_size.y;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	float y = abs(UV.y - 0.5) * 2.0;
	// Round at the head, thin and weak at the end of the tail.
	float body = pow(UV.x, 1.4) * smoothstep(1.0, 0.93, UV.x);
	float core = smoothstep(0.32 * UV.x, 0.1 * UV.x, y) * body;
	float glow = exp(-y * y * 9.0) * body * smoothstep(1.0, 0.6, y);
	float power = max(shot_color.r, max(shot_color.g, shot_color.b));
	ALBEDO = shot_color.rgb * (glow * 0.9 + core * 0.6) + vec3(power) * core * 0.75;
	ALPHA = clamp(core * 0.9 + glow * 0.4, 0.0, 1.0);
}
