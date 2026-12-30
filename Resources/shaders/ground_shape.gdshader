shader_type spatial;
// A see-through circle, ring, arc or rectangle painted on whatever ground is inside its box (see
// GroundShape). It finds the ground in the depth buffer, so it follows hills, cliffs and obstacles.
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Units mark their pixels with a 1 (see UnitModel), so nothing is painted on them.
stencil_mode read, compare_not_equal, 1;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

uniform vec4 fill_color : source_color = vec4(1.0, 0.75, 0.2, 0.18);
uniform vec4 ring_color : source_color = vec4(1.0, 0.75, 0.2, 0.95);
uniform float ring_width = 0.15;

// All sizes are in meters. A rectangle starts at the node and goes on towards its -Z.
uniform bool is_rectangle = false;
uniform float rectangle_length = 5.0;
uniform float rectangle_width = 2.0;
// A circle. Its distances count from the edge of a body with this radius in the middle.
uniform float body_radius = 0.0;
uniform float inner_radius = 0.0;
uniform float outer_radius = 3.0;
// Only an arc of the circle: angles in radians from +Z, left is positive. PI or more = all of it.
uniform float middle_angle = 0.0;
uniform float half_angle = 4.0;
// Ground between these heights, compared to the node, is as far away as it looks from above. Higher
// and lower ground is further.
uniform float low = -1000.0;
uniform float high = 1000.0;

// Negative inside the shape, positive outside.
float shape_distance(vec3 p) {
	float height_gap = max(max(p.y - high, low - p.y), 0.0);
	if (is_rectangle) {
		float forward = length(vec2(max(-p.z, 0.0), height_gap));
		return max(max(forward - rectangle_length, p.z), abs(p.x) - rectangle_width * 0.5);
	}
	float r = length(p.xz);
	float reach = length(vec2(max(r - body_radius, 0.0), height_gap));
	float result = reach - outer_radius;
	if (inner_radius > 0.0) {
		result = max(result, inner_radius - reach);
	}
	if (half_angle < PI) {
		float angle = mod(atan(p.x, p.z) - middle_angle + PI, TAU) - PI;
		result = max(result, r * sin(clamp(abs(angle) - half_angle, -PI * 0.5, PI * 0.5)));
	}
	return result;
}

void fragment() {
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	float sd = shape_distance(transpose(mat3(MODEL_MATRIX)) * (world - NODE_POSITION_WORLD));
	// The size of a pixel there. The limit keeps edges sharp where the ground ends behind something.
	float pixel = -view.z * 2.0 / abs(PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float aa = clamp(fwidth(sd), pixel, pixel * 8.0) * 1.5;
	// A depth of 0 is the sky.
	if (depth <= 0.0 || sd > aa) {
		discard;
	}
	vec4 color = mix(fill_color, ring_color, smoothstep(-ring_width - aa, -ring_width, sd));
	ALBEDO = color.rgb;
	ALPHA = color.a * (1.0 - smoothstep(-aa, aa, sd));
}
