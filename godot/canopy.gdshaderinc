// Forests too far for their trees to be drawn, as a texture on the ground
// (biome.gdshader): treetops with gaps between them, thicker and thinner
// patches, and sides lit and in shade. Nothing is stored: each pixel works out
// its own, so it keeps up with any speed. Layers too fine for a pixel are left
// out, down to the trees' mean colour. Include after biome.gdshaderinc.

// Where trees are drawn instead (far_trees.gd), in the planet's own
// coordinates (m): up to canopy_from.x m from the ship, none past y, and only
// within as much of the point those shown were found from.
uniform vec3 canopy_ship = vec3(0.0);
uniform vec2 canopy_from = vec2(1.0, 2.0);
uniform vec3 canopy_found_at = vec3(0.0);
uniform vec2 canopy_found = vec2(1.0, 2.0);
uniform float canopy_all = 1.0;  // 1: no trees are drawn anywhere
// Where the mesh's anchor is in the finest layers' pattern, which repeats every
// CANOPY_REPEAT metres: worked out in double precision (biome_look.gd).
uniform vec3 canopy_anchor = vec3(0.0);

const float CANOPY_REPEAT = 9216.0;  // as biome_look.gd's
const float CANOPY_TOP = 9.0;        // m: the treetops' layer, CANOPY_REPEAT / 1024
const float CANOPY_GROVE = 36.0;     // m: the groves', CANOPY_REPEAT / 256
const float CANOPY_PATCH = 700.0;    // m: thicker and thinner parts
// A tree's area seen from the side, times its area from above.
const float CANOPY_TALL = 0.6;
const float CANOPY_TOWARD = 0.9;     // how far the sides one sees of crowns turn to the eye
const float CANOPY_STEEP = 0.65;     // how steep the treetops are
const float CANOPY_SPREAD = 0.433;   // the standard deviation of the treetops' layer plus 0.4 of the groves'
const vec2 CANOPY_NEAR = vec2(150.0, 400.0);  // m from the ship: never right by it, trees or not

vec4 canopy_corner(uint h, vec3 f) {
	vec3 way = biome_slope_way(h);
	return vec4(way, dot(way, f));
}

// biome_gradient_slope(), but the same again every `mask` + 1 cells each way.
vec4 canopy_noise(vec3 p, int mask, uint salt) {
	vec3 cell = floor(p);
	vec3 f = p - cell;
	vec3 s = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec3 ds = 30.0 * f * f * (f - 1.0) * (f - 1.0);
	vec3 g = f - 1.0;
	ivec3 low = ivec3(cell) & ivec3(mask);
	ivec3 high = (low + ivec3(1)) & ivec3(mask);
	uint x0 = salt ^ uint(low.x) * PRIME_X;
	uint x1 = salt ^ uint(high.x) * PRIME_X;
	uint y0 = uint(low.y) * PRIME_Y;
	uint y1 = uint(high.y) * PRIME_Y;
	uint z0 = uint(low.z) * PRIME_Z;
	uint z1 = uint(high.z) * PRIME_Z;
	// Each corner's way up, and its value in w.
	vec4 w000 = canopy_corner(x0 ^ y0 ^ z0, f);
	vec4 w100 = canopy_corner(x1 ^ y0 ^ z0, vec3(g.x, f.y, f.z));
	vec4 w010 = canopy_corner(x0 ^ y1 ^ z0, vec3(f.x, g.y, f.z));
	vec4 w110 = canopy_corner(x1 ^ y1 ^ z0, vec3(g.x, g.y, f.z));
	vec4 w001 = canopy_corner(x0 ^ y0 ^ z1, vec3(f.x, f.y, g.z));
	vec4 w101 = canopy_corner(x1 ^ y0 ^ z1, vec3(g.x, f.y, g.z));
	vec4 w011 = canopy_corner(x0 ^ y1 ^ z1, vec3(f.x, g.y, g.z));
	vec4 w111 = canopy_corner(x1 ^ y1 ^ z1, g);
	vec4 a = mix(w000, w100, s.x);
	vec4 b = mix(w010, w110, s.x);
	vec4 c = mix(w001, w101, s.x);
	vec4 d = mix(w011, w111, s.x);
	vec4 low_z = mix(a, b, s.y);
	vec4 high_z = mix(c, d, s.y);
	vec4 all = mix(low_z, high_z, s.z);
	// The blend's own change across the cell, besides the corners' slopes.
	vec3 by = vec3(mix(mix(w100.w - w000.w, w110.w - w010.w, s.y), mix(w101.w - w001.w, w111.w - w011.w, s.y), s.z),
			mix(b.w - a.w, d.w - c.w, s.z), high_z.w - low_z.w);
	return vec4(all.w, all.xyz + ds * by) * GRADIENT;
}

// How much of the forest at a point is left to this texture, 0 to 1: what the
// last of far_trees.gd's rings does not draw.
float canopy_share(vec3 at) {
	float away = length(at - canopy_ship);
	vec3 off = at - canopy_found_at;
	vec3 up = normalize(at);
	float drawn = (1.0 - smoothstep(canopy_from.x, canopy_from.y, away))
			* (1.0 - smoothstep(canopy_found.x, canopy_found.y, length(off - up * dot(off, up))));
	return max(canopy_all, (1.0 - drawn) * smoothstep(CANOPY_NEAR.x, CANOPY_NEAR.y, away));
}

// Lays the trees (their mean colour, and their crowns' area as a share of the
// ground) over the ground's colour and normal, `share` of them. `at` is the
// point in the planet's own coordinates and `fine_at` from the mesh's anchor;
// `pixel` how many metres a pixel covers; `to_view` turns own ways to the view's.
void canopy_over(vec4 trees, float share, vec3 at, vec3 fine_at, float pixel, vec3 view, mat3 to_view,
		inout vec3 color, inout vec3 normal) {
	vec3 p = (canopy_anchor + fine_at) / CANOPY_TOP;
	float seen_top = biome_share(2.0 * CANOPY_TOP, 2.0 * pixel);
	float seen_grove = biome_share(2.0 * CANOPY_GROVE, 2.0 * pixel);
	vec4 tops = seen_top > 0.0 ? canopy_noise(p, 1023, 0x51F0A3B7u) : vec4(0.0);
	vec4 groves = seen_grove > 0.0 ? seen_grove * canopy_noise(p * (CANOPY_TOP / CANOPY_GROVE), 255, 0x2C93D1E5u) : vec4(0.0);
	float patches = biome_share(2.0 * CANOPY_PATCH, 2.0 * pixel) * biome_gradient(at / CANOPY_PATCH, 0x7B1D44C9u);
	float thick = 0.5 * patches;
	float down = clamp(dot(normal, view), 0.02, 1.0);
	float aslant = sqrt(1.0 - down * down) / down;
	float cover = 1.0 - exp(-trees.a * (1.0 + thick) * (1.0 + CANOPY_TALL * aslant));
	// Trees where the layers are above a level chosen so that they hide `cover`
	// of the ground: scattered tops where it is small, scattered gaps where large.
	// Too far for treetops, only as dense as they would be.
	float hidden = clamp(cover + 2.8 * cover * (1.0 - cover) * groves.x, 0.0, 1.0);
	if (seen_top > 0.0) {
		float part = clamp(cover, 0.005, 0.995);
		float level = CANOPY_SPREAD / 1.7 * log((1.0 - part) / part);
		float edge = 0.03 + 0.25 * min(1.0, 4.0 * part);
		hidden = mix(hidden, smoothstep(level - edge, level + edge, tops.x + 0.4 * groves.x), seen_top);
		tops *= seen_top;
	}
	hidden *= share;
	vec3 slope = to_view * (tops.yzw + 0.4 * groves.yzw);
	vec3 crown = normalize(normal + CANOPY_TOWARD * view - CANOPY_STEEP * slope);
	color = mix(color, trees.rgb * (1.0 - 0.25 * thick + 0.4 * tops.x), hidden);
	normal = normalize(mix(normal, crown, hidden));
}
