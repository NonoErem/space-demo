// Trees seen from afar (far_trees.gd). Each copy drawn is a cell of the ground
// with many trees in it, all of the same mesh; what differs comes from the
// copy: where the cell's corners are, how full each is, and four numbers of its
// own (COLOR) that move, mirror, turn and resize its trees, so that no two cells
// look the same. All worked out as BiomeScatter's _fill_trees() does: near the
// ship, its plants are the same trees in the same places.
//
// The copy's transform is not one: its origin is the cell's first corner, its
// x and z the ways to the next ones, and its y what the fourth is off from a
// flat shape, so that (s, s * t, t) gives the ground at (s, t), and cells meet.
// The ship is at the world's origin.
shader_type spatial;
render_mode cull_back, skip_vertex_transform;

uniform mat3 upright = mat3(1.0);  // trees' axes in the world: y up
uniform vec4 band = vec4(0.0);     // m along the ground: grown from x to y, gone from z to w
uniform vec3 near_at = vec3(0.0);  // where x and y are measured from, in the world: where the plants end
uniform vec3 scale = vec3(1.0);    // times the trees' size
uniform float from_under = 0.0;    // 1: from right under the ship, no ring before this one
uniform float grown = 1.0;         // 0 to 1: gone as the ship climbs

const float SHADE = 0.15;  // BiomeScatter's

varying vec3 tint;

// From sRGB, as colours are stored, to linear, as light is worked out.
vec3 linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	// CUSTOM1: how big the tree is from its kind's smallest (y) to largest (z),
	// and how light (w), 0 to 1.
	vec2 at = fract(UV + COLOR.xy);
	int mirror = int(COLOR.a * 256.0 + 0.5);
	at.x = (mirror & 1) != 0 ? 1.0 - at.x : at.x;
	at.y = (mirror & 2) != 0 ? 1.0 - at.y : at.y;
	at = (mirror & 4) != 0 ? at.yx : at;
	vec4 full = INSTANCE_CUSTOM;
	float share = mix(mix(full.x, full.y, at.x), mix(full.z, full.w, at.x), at.y);
	vec3 foot = (MODEL_MATRIX * vec4(at.x, at.x * at.y, at.y, 1.0)).xyz;
	vec3 up = upright[1];
	float away = length(foot - up * dot(foot, up));
	// The cell's trees are numbered from 0 (UV2.x), and as many stand as it
	// should hold (UV2.y when full), each cell rounding up or down by chance.
	bool stands = UV2.x + COLOR.b < share * UV2.y;
	vec3 off = foot - near_at;
	// Where one ring shrinks, the next grows so that their areas add up to one.
	float before = (1.0 - from_under) * (1.0 - smoothstep(band.x, band.y, length(off - up * dot(off, up))));
	float size = sqrt(1.0 - before * before) * (1.0 - smoothstep(band.z, band.w, away));
	size = stands ? grown * size : 0.0;
	size *= mix(CUSTOM1.y, CUSTOM1.z, fract(CUSTOM1.x + COLOR.a));
	float turn = COLOR.a * TAU;
	vec3 point = vec3(VERTEX.x * cos(turn) + VERTEX.z * sin(turn), VERTEX.y, VERTEX.z * cos(turn) - VERTEX.x * sin(turn));
	VERTEX = (VIEW_MATRIX * vec4(foot + upright * (point * scale) * size, 1.0)).xyz;
	// Both made linear, then multiplied, as the plants' materials do.
	float shade = 1.0 + (fract(CUSTOM1.w + COLOR.a) * 2.0 - 1.0) * SHADE;
	tint = linear(CUSTOM0.rgb) * linear(vec3(shade));
}

void fragment() {
	// Flat faces: from how the surface turns across the pixel, so that the
	// faces can share their corners, four times fewer of them.
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	ALBEDO = tint;
	ROUGHNESS = 0.8;  // as the kit's leaves, or they would be a stronger green
}
