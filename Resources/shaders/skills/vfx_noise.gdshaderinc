// Random patterns shared by the skill visual shaders and the sky (day_sky.gdshader).

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec2 hash2(vec2 p) {
	return vec2(hash(p), hash(p + 57.3));
}

// Smooth noise from 0 to 1.
float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
			mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

// Noise with finer and finer detail on top, from 0 to 1.
float layered_noise(vec2 p) {
	float total = 0.0;
	float strength = 0.533;
	for (int i = 0; i < 4; i++) {
		total += noise(p) * strength;
		p = p * 2.03 + 17.1;
		strength *= 0.5;
	}
	return total;
}

// Distance to the nearest border between random cells, like cracks in dry ground.
float crack_distance(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 nearest_cell = vec2(0.0);
	vec2 nearest = vec2(0.0);
	float shortest = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 offset = vec2(float(x), float(y));
			vec2 to_point = offset + hash2(cell + offset) - f;
			float d = dot(to_point, to_point);
			if (d < shortest) {
				shortest = d;
				nearest = to_point;
				nearest_cell = offset;
			}
		}
	}
	float border = 8.0;
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			vec2 offset = nearest_cell + vec2(float(x), float(y));
			vec2 to_point = offset + hash2(cell + offset) - f;
			vec2 between = to_point - nearest;
			if (dot(between, between) > 0.0001) {
				border = min(border, dot(0.5 * (nearest + to_point), normalize(between)));
			}
		}
	}
	return border;
}

// Smooth noise in 3D from 0 to 1, for patterns that go around a body without a seam.
float noise3(vec3 p) {
	float level = floor(p.z);
	float f = fract(p.z);
	f = f * f * (3.0 - 2.0 * f);
	return mix(noise(p.xy + level * 37.7), noise(p.xy + (level + 1.0) * 37.7), f);
}
