// A planet's ground coloured by biome, worked out for each pixel
// (biome.gdshaderinc). The vertex colours lighten or darken it in patches,
// stored at half their light (biome_look.gd), as a mesh keeps colours from 0
// to 1 only.
//
// With heights shown (ground.gd's `heights`), the sphere seen from afar has its
// points raised (`raise`), and each pixel is lit by the slope of the ground
// under it (`relief`), so that mountains show from afar. The ground near the
// ship is raised on the CPU; it takes the pixels' slopes only where its points
// are more than relief_from metres apart, as they are past a hundred metres or
// so from the ship (each point's spacing in UV.x); its mesh's own slopes nearer,
// where they hold all the shapes (pixels' slopes there, from layers a few
// metres across, single precision would make noisy). By the mesh's spacing,
// not by how much a pixel covers: so its triangles do not show where its
// points are far apart but pixels small, seen from above, and no ring shows
// round the middle of the view where pixels grow past relief_from. A pixel's
// slope comes with its height, in one pass (biome_unit_height_slope()), which
// gives its colour too: the formula three times over, for heights a step
// apart, cost four times as much, and most of the frame in the outside view.
shader_type spatial;
render_mode cull_back;

#include "res://biome.gdshaderinc"

uniform float raise = 0.0;     // 1: the points raised to their heights
uniform float spacing = 1.0;   // m between the mesh's points, for raising them
uniform float relief = 0.0;    // 1: each pixel lit by the slope under it
uniform float relief_from = 0.0;  // m between the mesh's points (UV.x): closer, its own slopes; 0: pixels' slopes everywhere
// The raised ground's lattice (raised_ground.gd): m between its finest points
// (0: not it), and cells from the ship where blending into the coarser level
// starts and ends; the ship's place on it, from where it was built (steps).
uniform vec3 lattice = vec3(0.0);
uniform vec2 ship_on_lattice = vec2(0.0);

// Ground too far for trees to be drawn (far_trees.gd) is coloured as they
// would look: from x to y metres along the ground from the point canopy_at (the planet's own
// coordinates), and everywhere by canopy_all, 0 to 1.
uniform vec3 canopy_at = vec3(0.0);
uniform vec2 canopy_from = vec2(1.0, 2.0);
uniform float canopy_all = 1.0;

// A tree's area seen from the side, times its area from above: about half the
// true one, as far_trees.gd's farthest trees, so that no edge shows past them.
const float CANOPY_TALL = 0.6;

const float RELIEF_FULL = 4.0;  // times relief_from where the pixels' slopes take over wholly

varying vec3 own;
varying float apart;  // m between the mesh's points here (raised_ground.gd)

void vertex() {
	own = biome_own(VERTEX);
	if (raise > 0.0) {
		VERTEX *= 1.0 + biome_ground(own, spacing) / biome_world[0];
		own = biome_own(VERTEX);
	}
	apart = UV.x;
	if (lattice.x > 0.0 && UV.x > 0.0) {
		// Blended into the coarser level's ground by the distance from the
		// ship, in the point's level's cells, wholly on its square's edge
		// (alpha 0), as raised_ground.gd's blend(): UV.y m up.
		vec2 away = abs(UV2 - ship_on_lattice) * (lattice.x / UV.x);
		float w = COLOR.a < 0.5 ? 1.0 : clamp((max(away.x, away.y) - lattice.y) / (lattice.z - lattice.y), 0.0, 1.0);
		VERTEX += transpose(turn) * normalize(own) * (UV.y * w / metres);
		own = biome_own(VERTEX);
		apart = UV.x * (1.0 + w);
	}
}

// The colour of a rule's ground at a point, looked at from the way `view`
// (both the normal and it in the view's space): all trees at a slant, more of
// the ground between them from above.
vec3 ground_color(int rule, vec3 at, vec3 normal, vec3 view) {
	vec3 color = biome_rule_color[rule];
	vec4 canopy = biome_rule_canopy[rule];
	if (canopy.a <= 0.0) {
		return color;
	}
	float far = canopy_all;
	if (far < 1.0) {
		vec3 up = normalize(canopy_at);
		vec3 off = at - canopy_at;
		far = max(far, smoothstep(canopy_from.x, canopy_from.y, length(off - up * dot(off, up))));
	}
	float down = clamp(dot(normal, view), 0.02, 1.0);
	float aslant = sqrt(1.0 - down * down) / down;
	return mix(color, canopy.rgb, far * (1.0 - exp(-canopy.a * (1.0 + CANOPY_TALL * aslant))));
}

void fragment() {
	float detail = biome_detail(own);
	float share = 0.0;
	if (relief > 0.0) {
		share = relief_from > 0.0 ? smoothstep(relief_from, relief_from * RELIEF_FULL, apart) : 1.0;
	}
	if (share > 0.0) {
		// The height and its slope in one pass, for the colour and the light:
		// layers finer than relief_from left out of both where the pixels'
		// slopes take over wholly, fewer where they start, so that the colour
		// does not change there (as it did, by metres, on edges set by height).
		vec3 u = normalize(own);
		float step = max(detail, relief_from * share);
		vec3 cover;
		vec4 unit = biome_unit_height_slope(u, step, cover);
		ALBEDO = ground_color(biome_rule(biome_sample_at(u, unit.x, cover.z, step), cover), own, NORMAL, VIEW) * COLOR.rgb * 2.0;
		vec3 slope = biome_ground_normal(u, biome_ground_slope(u, unit));
		// From the planet's coordinates to the mesh's, then to the view's.
		vec3 mesh_normal = transpose(turn) * slope;
		vec3 view = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * mesh_normal, 0.0)).xyz);
		NORMAL = normalize(mix(NORMAL, view, share));
	} else {
		ALBEDO = ground_color(biome_rule_at(own, detail), own, NORMAL, VIEW) * COLOR.rgb * 2.0;
	}
	ROUGHNESS = 1.0;
}
