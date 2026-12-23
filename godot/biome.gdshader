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
#include "res://water.gdshaderinc"
#include "res://canopy.gdshaderinc"
#include "res://cloud_cover.gdshaderinc"

uniform float raise = 0.0;     // 1: the points raised to their heights
uniform float spacing = 1.0;   // m between the mesh's points, for raising them
uniform float relief = 0.0;    // 1: each pixel lit by the slope under it
uniform float relief_from = 0.0;  // m between the mesh's points (UV.x): closer, its own slopes; 0: pixels' slopes everywhere
// The raised ground's lattice (raised_ground.gd): m between its finest points
// (0: not it), and cells from the ship where blending into the coarser level
// starts and ends; the ship's place on it, from where it was built (steps).
uniform vec3 lattice = vec3(0.0);
uniform vec2 ship_on_lattice = vec2(0.0);

const float WET_LAND = 0.62;  // of its colour, what wet ground keeps
const float WET_ROUGH = 0.6;
const float WET_SHINE = 0.12;  // of what still water would send back of the sky
const float ALL_SNOW = 0.0;    // degrees C, as in clouds.gd: no rain any colder
const float ALL_RAIN = 3.0;
const float WATER_FAR = 0.014;  // the waves' slopes' variance, where none are drawn
const float RELIEF_FULL = 4.0;  // times relief_from where the pixels' slopes take over wholly

varying vec3 own;
varying vec3 from_anchor;    // from the anchor, in the planet's own coordinates (m): finer than `own`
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
	from_anchor = turn * VERTEX * metres;
}

// A way in the planet's own coordinates, in the view's.
vec3 own_to_view(vec3 way, mat3 model, mat4 to_view) {
	return normalize((to_view * vec4(model * (transpose(turn) * way), 0.0)).xyz);
}

void fragment() {
	float detail = biome_detail(own);
	float share = 0.0;
	if (relief > 0.0) {
		share = relief_from > 0.0 ? smoothstep(relief_from, relief_from * RELIEF_FULL, apart) : 1.0;
	}
	vec3 u = normalize(own);
	vec3 cover;
	float height;
	int rule;
	vec3 climate;
	if (share > 0.0) {
		// The height and its slope in one pass, for the colour and the light:
		// layers finer than relief_from left out of both where the pixels'
		// slopes take over wholly, fewer where they start, so that the colour
		// does not change there (as it did, by metres, on edges set by height).
		float step = max(detail, relief_from * share);
		vec4 unit = biome_unit_height_slope(u, step, cover);
		height = unit.x;
		climate = biome_sample_at(u, height, cover.z, step);
		rule = biome_rule(climate, cover);
		ALBEDO = biome_rule_color[rule] * COLOR.rgb * 2.0;
		vec3 slope = biome_ground_normal(u, biome_ground_slope(u, unit));
		NORMAL = normalize(mix(NORMAL, own_to_view(slope, MODEL_NORMAL_MATRIX, VIEW_MATRIX), share));
	} else {
		height = biome_unit_height(u, detail, cover);
		climate = biome_sample_at(u, height, cover.z, detail);
		rule = biome_rule(climate, cover);
		ALBEDO = biome_rule_color[rule] * COLOR.rgb * 2.0;
	}
	ROUGHNESS = 1.0;
	vec3 scene = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz / cloud_drawn;
	float wet = biome_rule_water[rule] == 1 ? 0.0 : cloud_wet(scene) * smoothstep(ALL_SNOW, ALL_RAIN, climate.y);
	ALBEDO *= mix(1.0, WET_LAND, wet);
	float bare = 1.0;
	float across = fwidth(height);
	// As `detail`, but from the anchor: `own` has steps of half a metre on a
	// large planet, as wide as many pixels near the ship.
	float fine = 2.0 * length(fwidth(from_anchor));
	// A pixel is long on the ground at a slant: between its length and width.
	float pixel = sqrt(length(dFdx(from_anchor)) * length(dFdy(from_anchor)));
	if (biome_rule_canopy[rule].a > 0.0) {
		float trees = canopy_share(own);
		if (trees > 0.0) {
			// Without the mesh's scale, which a planet's sphere has.
			mat3 to_view = mat3(VIEW_MATRIX) * (MODEL_NORMAL_MATRIX / length(MODEL_NORMAL_MATRIX[0])) * transpose(turn);
			vec4 canopy = vec4(biome_rule_canopy[rule].rgb * COLOR.rgb * 2.0 * mix(1.0, CLOUD_WET_LEAVES, wet), biome_rule_canopy[rule].a);
			canopy_over(canopy, trees, own, from_anchor, pixel, VIEW, to_view, ALBEDO, NORMAL);
			bare = 1.0 - trees * min(canopy.a, 1.0);
		}
	}
	if (biome_rule_water[rule] == 1 && biome_terraced(u, 0.0) > 0.0) {
		ALBEDO = water_bed * COLOR.rgb * 2.0;  // a place's edge, built up out of the sea
	} else if (biome_rule_water[rule] == 1) {
		float depth = max(-height, 0.0);
		float rough = WATER_FAR;
		float foam = 0.0;
		vec3 up = u;
		if (water_waves > 0.0) {
			float swell;
			float chop;
			vec3 slope = water_slope(from_anchor, u, fine, rough, swell, chop);
			foam = water_foam(depth, swell, chop, across);
			up = normalize(u - slope);
		}
		NORMAL = own_to_view(up, MODEL_NORMAL_MATRIX, VIEW_MATRIX);
		// What the surface sends back of the sky, all of it at a slant; less on
		// a rough one, whose far waves face the eye.
		float glance = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float mirror = (0.02 + 0.98 * pow(glance, 5.0) / (1.0 + 12.0 * sqrt(rough))) * (1.0 - foam);
		ALBEDO = mix(water_body(depth, water_bed * COLOR.rgb * 2.0) * (1.0 - mirror), vec3(0.85), foam);
		EMISSION = water_sky * mirror;
		// The sun's glint, as wide as the waves too small to see are steep.
		SPECULAR = 0.25;  // half what real water sends back: the sun would burn out the picture
		ROUGHNESS = mix(clamp(sqrt(sqrt(2.0 * rough)), 0.12, 1.0), 1.0, foam);
	} else if (wet > 0.0) {
		float glance = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		EMISSION = cloud_grey(water_sky) * ((0.02 + 0.98 * pow(glance, 5.0)) * WET_SHINE * wet * bare);
		ROUGHNESS = mix(1.0, WET_ROUGH, wet * bare);
	}
	// In the clouds' shadow.
	float kept = cloud_kept(scene,
			length(VERTEX) / cloud_drawn * cloud_pixel(PROJECTION_MATRIX, VIEWPORT_SIZE),
			dot(NORMAL, mat3(VIEW_MATRIX) * cloud_sun));
	ALBEDO *= kept;
	// The glint far more, by its square: a cloud hides the sun's disc.
	SPECULAR *= kept * sqrt(1.0 - cloud_dimmed);
}
