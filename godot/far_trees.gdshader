// Trees seen from afar (far_trees.gd). Each copy drawn is a cell of the ground
// with many trees in it, all of the same mesh; what differs comes from the
// copy: where the cell's corners are, how full each is, and four numbers of its
// own (COLOR) that move, mirror, turn and resize its trees, so that no two cells
// look the same. All worked out as BiomeScatter's _fill_trees() does: near the
// ship, its plants are the same trees in the same places.
//
// The copy's transform is not one: its origin is the cell's first corner, its
// x and z the ways to the next ones, and its y what the fourth is off from a
// flat shape, so that (s, s * t, t) gives the ground at (s, t), and cells meet:
// at 0 m, then raised to the ground as drawn (ground_at()).
// The ship is at the world's origin.
shader_type spatial;
render_mode cull_back, skip_vertex_transform;

#include "res://cloud_cover.gdshaderinc"

uniform mat3 upright = mat3(1.0);  // trees' axes in the world: y up
// Each ring is drawn up to some way from the ship (whole to x m, gone at y),
// and from the point its cells were found from (the same, along the ground);
// and only where neither the finer ring before it is, nor the plants, within
// `plants` m along the ground of near_at.
uniform vec2 reach = vec2(0.0);
uniform vec2 found = vec2(0.0);
uniform vec2 finer_reach = vec2(0.0);  // 0: no finer ring
uniform vec2 finer_found = vec2(0.0);
uniform vec3 found_at = vec3(0.0);  // in the world
uniform vec2 plants = vec2(1.0, 2.0);
uniform vec3 near_at = vec3(0.0);
uniform vec3 scale = vec3(1.0);    // times the trees' size
uniform float from_under = 0.0;    // 1: no plants are drawn

// The raised ground (raised_ground.gd), finest level first: each point's own
// height and the coarser level's ground there, a layer for each level.
const int MOST_LEVELS = 12;
const float CELLS = 64.0;
const vec2 MORPH = vec2(20.0, 28.0);
uniform highp sampler2DArray heights : filter_nearest, repeat_disable;
uniform int levels = 0;  // 0: at 0 m
uniform vec3 places[MOST_LEVELS];  // the ship in the level's cells, and its step
uniform mat3 to_face = mat3(1.0);  // from the world to the lattice's face: its middle, a, b
uniform vec3 ship_on_face = vec3(1.0, 0.0, 0.0);  // from the planet's centre (m)
uniform vec3 world = vec3(1.0, 0.0, 1.0);  // the planet's radius, the ship above 0 m, the lattice's finest step (m)

const float SHADE = 0.15;  // BiomeScatter's

varying vec3 tint;
varying vec3 shape;  // the tree's own, not widened by `scale`: for its faces' light

// From sRGB, as colours are stored, to linear, as light is worked out.
vec3 linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

// How much of a ring is drawn, 0 to 1, `away` m from the ship and `off` m from
// where its cells were found from.
float drawn(vec2 to, vec2 within, float away, float off) {
	return to.y <= 0.0 ? 0.0 : (1.0 - smoothstep(to.x, to.y, away)) * (1.0 - smoothstep(within.x, within.y, off));
}

float along(vec3 off, vec3 up) {
	return length(off - up * dot(off, up));
}

// A point of a level's height as drawn: blended into the coarser level by how
// far it is from the ship, as raised_ground.gd's blend().
float height_of(ivec2 point, int level) {
	vec2 both = texelFetch(heights, ivec3(point, level), 0).rg;
	vec2 away = abs(vec2(point) - places[level].xy);
	float w = clamp((max(away.x, away.y) - MORPH.x) / (MORPH.y - MORPH.x), 0.0, 1.0);
	if (level > 0) {
		// On the finer square's edge, the finer level's, wholly blended: its own.
		vec2 finer = places[level - 1].xy + (vec2(point) - places[level].xy) * 2.0;
		w = min(finer.x, finer.y) > -0.5 && max(finer.x, finer.y) < CELLS + 0.5 ? 0.0 : w;
	}
	bool edge = point.x == 0 || point.y == 0 || point.x == int(CELLS) || point.y == int(CELLS);
	return mix(both.x, both.y, edge ? 1.0 : w);
}

// The drawn ground's height (m) `off` from the ship (m, in the world), as
// raised_ground.gd's height_on().
float ground_at(vec3 off) {
	vec3 d = to_face * off;
	vec3 to = ship_on_face + d;
	// The angle between the two, from their difference: each alone is too
	// coarse in single precision.
	vec2 turned = (d.yz * ship_on_face.x - ship_on_face.yz * d.x) / (ship_on_face.x * to.x + ship_on_face.yz * to.yz);
	vec2 steps = atan(turned) * world.x / world.z;
	for (int level = 0; level < levels; level++) {
		vec2 at = places[level].xy + steps / places[level].z;
		if (level < levels - 1 && (min(at.x, at.y) < 0.0 || max(at.x, at.y) > CELLS)) {
			continue;
		}
		at = clamp(at, vec2(0.0), vec2(CELLS));
		ivec2 cell = min(ivec2(at), ivec2(int(CELLS) - 1));
		vec2 part = at - vec2(cell);
		// Cut along the diagonal from its first corner.
		float first = height_of(cell, level);
		float last = height_of(cell + 1, level);
		float side = height_of(cell + (part.x > part.y ? ivec2(1, 0) : ivec2(0, 1)), level);
		float most = max(part.x, part.y);
		float least = min(part.x, part.y);
		return first * (1.0 - most) + side * (most - least) + last * least;
	}
	return 0.0;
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
	// The cell's trees are numbered from 0 (UV2.x), and as many stand as it
	// should hold (UV2.y when full), each cell rounding up or down by chance.
	bool stands = UV2.x + COLOR.b < share * UV2.y;
	if (stands && levels > 0) {
		foot += normalize(up * (world.x + world.y) + foot) * ground_at(foot);
	}
	// Where one ring shrinks, the next grows so that their areas add up to one.
	float away = length(foot);
	float off = along(foot - found_at, up);
	float before = max(drawn(finer_reach, finer_found, away, off),
			(1.0 - from_under) * (1.0 - smoothstep(plants.x, plants.y, along(foot - near_at, up))));
	float size = stands ? sqrt(max(drawn(reach, found, away, off) - before, 0.0)) : 0.0;
	size *= mix(CUSTOM1.y, CUSTOM1.z, fract(CUSTOM1.x + COLOR.a));
	float turn = COLOR.a * TAU;
	vec3 point = vec3(VERTEX.x * cos(turn) + VERTEX.z * sin(turn), VERTEX.y, VERTEX.z * cos(turn) - VERTEX.x * sin(turn));
	VERTEX = (VIEW_MATRIX * vec4(foot + upright * (point * scale) * size, 1.0)).xyz;
	// Lit as unwidened trees: flattened ones would catch more light.
	shape = mat3(VIEW_MATRIX) * (upright * point);
	// Both made linear, then multiplied, as the plants' materials do.
	float shade = 1.0 + (fract(CUSTOM1.w + COLOR.a) * 2.0 - 1.0) * SHADE;
	tint = linear(CUSTOM0.rgb) * linear(vec3(shade));
}

void fragment() {
	// Flat faces: from how the surface turns across the pixel, so that the
	// faces can share their corners, four times fewer of them.
	NORMAL = normalize(cross(dFdy(shape), dFdx(shape)));
	// In the clouds' shadow.
	vec3 scene = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ALBEDO = tint * mix(1.0, CLOUD_WET_LEAVES, cloud_wet(scene) * (1.0 - cloud_snowing)) * cloud_kept(scene,
			length(VERTEX) * cloud_pixel(PROJECTION_MATRIX, VIEWPORT_SIZE), dot(NORMAL, mat3(VIEW_MATRIX) * cloud_sun));
	ROUGHNESS = 0.8;  // as the kit's leaves, or they would be a stronger green
}
