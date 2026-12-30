// The outline of a TerrainArea, seen from its node (x and z).
uniform vec2 corners[64];
uniform int corner_count = 0;

// How far `p` is from the outline in meters. Positive inside.
float outline_depth(vec2 p) {
	float nearest = 1e9;
	bool inside = false;
	for (int i = 0; i < corner_count; i++) {
		vec2 a = corners[i];
		vec2 b = corners[(i + 1) % corner_count];
		vec2 edge = b - a;
		vec2 offset = p - a;
		vec2 to_edge = offset - edge * clamp(dot(offset, edge) / dot(edge, edge), 0.0, 1.0);
		nearest = min(nearest, dot(to_edge, to_edge));
		if ((a.y > p.y) != (b.y > p.y) && p.x < edge.x * (p.y - a.y) / edge.y + a.x) {
			inside = !inside;
		}
	}
	return inside ? sqrt(nearest) : -sqrt(nearest);
}
