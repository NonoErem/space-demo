// Trees seen from afar (far_trees.gd). Each copy drawn is a cell of the ground
// with many trees in it, all of the same mesh; what differs comes from the
// copy: where the cell's corners are, how full each is, and two numbers that
// move its trees about, so that no two cells look the same.
//
// The copy's transform is not one: its origin is the cell's first corner, its
// x and z the ways to the next ones, and its y what the fourth is off from a
// flat shape, so that (s, s * t, t) gives the ground at (s, t), and cells meet.
// The ship is at the world's origin.
shader_type spatial;
render_mode cull_back, skip_vertex_transform;

uniform mat3 upright = mat3(1.0);  // trees' axes in the world: y up
uniform vec4 band = vec4(0.0);     // m along the ground: grown from x to y, gone from z to w
uniform vec3 scale = vec3(1.0);    // times the trees' size
uniform float from_under = 0.0;    // 1: from right under the ship, no ring before this one
uniform float grown = 1.0;         // 0 to 1: gone as the ship climbs

varying vec3 tint;

void vertex() {
	vec2 at = fract(UV + COLOR.xy);
	vec4 full = INSTANCE_CUSTOM;
	float share = mix(mix(full.x, full.y, at.x), mix(full.z, full.w, at.x), at.y);
	vec3 foot = (MODEL_MATRIX * vec4(at.x, at.x * at.y, at.y, 1.0)).xyz;
	vec3 up = upright[1];
	float away = length(foot - up * dot(foot, up));
	// The cell's trees are numbered from 0 (UV2.x), and as many stand as it
	// should hold (UV2.y when full), each cell rounding up or down by chance.
	float pick = fract((COLOR.x + COLOR.y) * 57.0);
	bool stands = UV2.x + pick < share * UV2.y;
	// Where one ring shrinks, the next grows so that their areas add up to one.
	float before = (1.0 - from_under) * (1.0 - smoothstep(band.x, band.y, away));
	float size = sqrt(1.0 - before * before) * (1.0 - smoothstep(band.z, band.w, away));
	size = stands ? grown * size : 0.0;
	VERTEX = (VIEW_MATRIX * vec4(foot + upright * (VERTEX * scale) * size, 1.0)).xyz;
	tint = pow(CUSTOM0.rgb, vec3(2.2));
}

void fragment() {
	// Flat faces: from how the surface turns across the pixel, so that the
	// faces can share their corners, four times fewer of them.
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	ALBEDO = tint;
	ROUGHNESS = 1.0;
}
