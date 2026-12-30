shader_type sky;
// A daytime sky: a gradient, the sun of the scene's DirectionalLight3D and soft clouds. The clouds
// stand still, so the sky costs almost nothing after its first frame. The ground color is only seen below the horizon.

#include "res://Resources/shaders/skills/vfx_noise.gdshaderinc"

uniform vec3 top_color : source_color = vec3(0.16, 0.36, 0.68);
uniform vec3 horizon_color : source_color = vec3(0.66, 0.79, 0.88);
uniform vec3 ground_color : source_color = vec3(0.36, 0.46, 0.28);
uniform vec3 cloud_color : source_color = vec3(1.0, 0.99, 0.97);
uniform vec3 cloud_shade_color : source_color = vec3(0.62, 0.69, 0.78);
/** How much of the sky the clouds cover. */
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.5;
uniform float cloud_scale : hint_range(0.1, 5.0) = 1.1;
/** Changes which clouds appear. */
uniform vec2 cloud_offset = vec2(0.0);

void sky() {
	vec3 color = mix(horizon_color, top_color, pow(clamp(EYEDIR.y, 0.0, 1.0), 0.5));
	if (LIGHT0_ENABLED) {
		float to_sun = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		color += LIGHT0_COLOR * (pow(to_sun, 12.0) * 0.12 + smoothstep(0.9993, 0.9997, to_sun) * 2.0);
	}
	if (EYEDIR.y > 0.0) {
		// Seen from below, as a flat layer. The extra height keeps them from stretching too much at the horizon.
		vec2 uv = EYEDIR.xz / (EYEDIR.y + 0.12) * cloud_scale + cloud_offset;
		float density = layered_noise(uv);
		float cover = smoothstep(1.0 - cloud_cover, 1.25 - cloud_cover, density);
		// Clouds are darker where they are thicker away from the sun.
		float shade = layered_noise(uv + LIGHT0_DIRECTION.xz * 0.25);
		vec3 cloud = mix(cloud_color, cloud_shade_color, smoothstep(0.35, 0.8, shade));
		color = mix(color, cloud, cover * smoothstep(0.0, 0.12, EYEDIR.y) * 0.9);
	}
	COLOR = mix(color, ground_color, smoothstep(0.0, -0.05, EYEDIR.y));
}
