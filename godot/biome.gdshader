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
// where they hold all the shapes (pixels' slopes there, across a few metres,
// single precision would make noisy). By the mesh's spacing, not by how much
// a pixel covers: so its triangles do not show where its points are far apart
// but pixels small, seen from above, and no ring shows round the middle of the
// view where pixels grow past relief_from.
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

// The ground's slope under a pixel, across `step` metres, as a normal in the
// planet's own coordinates.
vec3 relief_normal(float step) {
	vec3 up = normalize(own);
	vec3 east = normalize(cross(abs(up.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), up));
	vec3 north = cross(up, east);
	float across = step / metres;  // in the mesh's own units
	float here = biome_ground(own, step);
	float e = biome_ground(own + east * across, step);
	float n = biome_ground(own + north * across, step);
	return normalize(up - east * ((e - here) / step) - north * ((n - here) / step));
}

void fragment() {
	float detail = biome_detail(own);
	ALBEDO = biome_color(own, detail) * COLOR.rgb * 2.0;
	ROUGHNESS = 1.0;
	if (relief > 0.0) {
		float share = relief_from > 0.0 ? smoothstep(relief_from, relief_from * RELIEF_FULL, apart) : 1.0;
		if (share > 0.0) {
			vec3 slope = relief_normal(max(detail, relief_from));
			// From the planet's coordinates to the mesh's, then to the view's.
			vec3 mesh_normal = transpose(turn) * slope;
			vec3 view = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * mesh_normal, 0.0)).xyz);
			NORMAL = normalize(mix(NORMAL, view, share));
		}
	}
}
