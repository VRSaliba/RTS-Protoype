shader_type spatial;
// Mud painted on whatever ground is inside the outline of a MudArea. Like ground_shape.gdshader, it finds
// the ground in the depth buffer, so it follows any terrain, but it is lit like the ground.
render_mode cull_front, depth_test_disabled, depth_draw_never, shadows_disabled;
// Not on units (see UnitModel).
stencil_mode read, compare_not_equal, 1;

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"
#include "res://Resources/shaders/terrain/terrain_outline.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

uniform vec4 mud_color : source_color = vec4(0.27, 0.165, 0.09, 1.0);
// The middle of the box this is drawn with, seen from the MudArea.
uniform vec2 box_center = vec2(0.0);
// Meters it takes to fade into the ground at its edge.
uniform float edge_width = 0.7;
uniform float bump_height : hint_range(0.0, 0.5) = 0.12;

float bumps(vec2 p) {
	return layered_noise(p * 1.6);
}

void fragment() {
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec3 local = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	vec2 p = local.xz + box_center;
	float inside = outline_depth(p);
	float height = bumps(p);
	float cover = smoothstep(0.0, edge_width, inside + (height - 0.5) * edge_width);
	if (depth <= 0.0 || abs(local.y) > 3.0 || inside <= 0.0 || cover <= 0.0) {
		discard;
	}
	// The slope of the ground, and the bumps of the mud on it.
	vec3 ground = normalize(cross(dFdy(view.xyz), dFdx(view.xyz)));
	ground *= sign(dot(ground, -view.xyz));
	vec2 slope = vec2(bumps(p + vec2(0.05, 0.0)), bumps(p + vec2(0.0, 0.05))) - height;
	vec3 bump = (VIEW_MATRIX * MODEL_MATRIX * vec4(-slope.x, 0.0, -slope.y, 0.0)).xyz * bump_height / 0.05;
	// Puddles in the lowest parts are flat and shiny.
	float puddle = 1.0 - smoothstep(0.36, 0.42, height);
	NORMAL = normalize(ground + bump * (1.0 - puddle));
	LIGHT_VERTEX = view.xyz;
	ALBEDO = mud_color.rgb * mix(0.65 + height * 0.7, 0.45, puddle);
	ROUGHNESS = mix(0.75, 0.08, puddle);
	SPECULAR = 0.5;
	ALPHA = cover;
}
