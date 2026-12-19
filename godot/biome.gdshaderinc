// The biome formula of core/biome_map.gd, for the graphics card: every pixel
// works out its own biome. It must stay the same as biome_map.gd, which is the
// truth for game rules; tests/biome_shader_test.gd compares them.
//
// The hash is the same, bit for bit: uint sums and products keep the low 32
// bits, as biome_map.gd's masks do. The rest is in single precision, where
// biome_map.gd uses doubles: a point exactly on the edge between two biomes may
// fall on the other side. Directions in single precision are exact to about a
// metre: the finest hills (a few metres) are only roughly the same, so near the
// ground, edges set by height may differ by a few metres.
//
// The values come from BiomeMap.shader_values() (set by biome_look.gd).

const int MAX_RULES = 24;
const int OCTAVES = 7;  // HEIGHT_OCTAVES
const int MOST_OCTAVES = 10;  // room for each field's salts
const int WEATHER_OCTAVES = 4;
const int COLD_OCTAVES = 3;
const int RANGE_OCTAVES = 3;
const int RIDGE_OCTAVES = 9;
const int HILL_OCTAVES = 10;
const float RIDGE_MEAN = 0.565;
const float RIDGE_ROUND = 0.08;  // as biome_map.gd
const float INLAND = 0.3;
const float RANGE_FROM = 0.2;
const float RANGE_FULL = 0.6;
const float COLD = 4.0;
const float SPREAD = 0.55;
const float DRY_FROM = 0.05;
const float DRY_FULL = 0.7;
const int SHADOW_OCTAVES = 3;
const float CONTRAST = 1.7;
const float GRADIENT = 1.49;
// The turn between octaves, as biome_map.gd's TURN (by rows; GLSL fills a mat3
// by columns, so this is its transpose, used as v * BIOME_TURN).
const mat3 BIOME_TURN = mat3(vec3(4.0, -20.0, 22.0) / 30.0, vec3(28.0, 10.0, 4.0) / 30.0,
		vec3(-10.0, 20.0, 20.0) / 30.0);
const uint PRIME_X = 73856093u;
const uint PRIME_Y = 19349663u;
const uint PRIME_Z = 83492791u;

// MOST_OCTAVES each: height, weather, cold, range, ridge, hill, crater, volcano,
// region, canyon, mesa
uniform int biome_salts[110];
// radius, land, weather, lowest, highest, sea, equator, poles, wet, belts,
// mountains' height, ranges, ridges, hills' height, size, lapse (degrees C
// colder a km up), then the craters' largest, smallest, share, wear and turn
// (m, where they turn flat-floored), then the badlands' regions, canyons'
// depth and width, mesas' height and spread, then the climate's noise, inland,
// shadow and reach (m): as BiomeMap.make() scaled them for the planet's gravity
uniform float biome_world[30];
uniform vec3 biome_axis = vec3(0.0, 1.0, 0.0);
// Volcanoes: unit direction and radius (m), then height (m) and the share of it
// that is a cliff (BiomeMap._volcanoes).
const int MAX_VOLCANOES = 8;  // BiomeRules.MOST_VOLCANOES
uniform int biome_volcano_count = 0;
uniform vec4 biome_volcano_at[MAX_VOLCANOES];
uniform vec2 biome_volcano_shape[MAX_VOLCANOES];
// Places' terraces (core/terraces.gd): unit direction and level (m), then the
// radius flat within and the one its own heights come back from (m).
const int MAX_TERRACES = 8;
uniform int biome_terrace_count = 0;
uniform vec4 biome_terrace_at[MAX_TERRACES];
uniform vec2 biome_terrace_reach[MAX_TERRACES];
uniform int biome_rule_count = 0;
uniform vec2 biome_rule_height[MAX_RULES];
uniform vec2 biome_rule_temperature[MAX_RULES];
uniform vec2 biome_rule_moisture[MAX_RULES];
uniform vec2 biome_rule_lava[MAX_RULES];
uniform vec2 biome_rule_strata[MAX_RULES];
uniform vec3 biome_rule_color[MAX_RULES];  // linear
uniform int biome_rule_water[MAX_RULES];  // 1: the sea
// Its trees seen from afar: their colour (linear), and how much of the ground
// their crowns cover, as a sum of areas, so more than 1 where they overlap.
uniform vec4 biome_rule_canopy[MAX_RULES];

// From the mesh's own coordinates to the planet's: own = turn x VERTEX + anchor,
// and the mesh's units in metres (the unit sphere's: the planet's radius).
uniform mat3 turn = mat3(1.0);
uniform vec3 anchor = vec3(0.0);
uniform float metres = 1.0;

vec3 biome_own(vec3 vertex) {
	return turn * vertex + anchor;
}

// Shapes finer than about two pixels would only flicker: faded out.
float biome_detail(vec3 own) {
	return 2.0 * length(fwidth(own)) * metres;
}

// lowbias32, as biome_map.gd's hash.
uint biome_mix(uint h) {
	h ^= h >> 16u;
	h *= 0x7FEB352Du;
	h ^= h >> 15u;
	h *= 0x846CA68Bu;
	h ^= h >> 16u;
	return h;
}

// A corner's slope at the offset f from it, as biome_map.gd's _slope().
float biome_slope(uint h, vec3 f) {
	uint g = biome_mix(h) & 15u;
	float u = g < 8u ? f.x : f.y;
	float v = g < 4u ? f.y : (g == 12u || g == 14u ? f.x : f.z);
	return ((g & 1u) != 0u ? -u : u) + ((g & 2u) != 0u ? -v : v);
}

float biome_corner(uint h) {
	return float(biome_mix(h)) / 2147483648.0 - 1.0;
}

float biome_noise(vec3 p, uint salt) {
	vec3 cell = floor(p);
	vec3 f = p - cell;
	vec3 s = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	// The low 32 bits of the cell times the prime, also for negative cells.
	uint x0 = uint(int(cell.x)) * PRIME_X;
	uint y0 = uint(int(cell.y)) * PRIME_Y;
	uint z0 = uint(int(cell.z)) * PRIME_Z;
	uint x1 = x0 + PRIME_X;
	uint y1 = y0 + PRIME_Y;
	uint z1 = z0 + PRIME_Z;
	float a = mix(biome_corner(salt ^ x0 ^ y0 ^ z0), biome_corner(salt ^ x1 ^ y0 ^ z0), s.x);
	float b = mix(biome_corner(salt ^ x0 ^ y1 ^ z0), biome_corner(salt ^ x1 ^ y1 ^ z0), s.x);
	float c = mix(biome_corner(salt ^ x0 ^ y0 ^ z1), biome_corner(salt ^ x1 ^ y0 ^ z1), s.x);
	float d = mix(biome_corner(salt ^ x0 ^ y1 ^ z1), biome_corner(salt ^ x1 ^ y1 ^ z1), s.x);
	return mix(mix(a, b, s.y), mix(c, d, s.y), s.z);
}

// Gradient noise, as biome_map.gd's _gradient().
float biome_gradient(vec3 p, uint salt) {
	vec3 cell = floor(p);
	vec3 f = p - cell;
	vec3 s = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	uint x0 = uint(int(cell.x)) * PRIME_X;
	uint y0 = uint(int(cell.y)) * PRIME_Y;
	uint z0 = uint(int(cell.z)) * PRIME_Z;
	uint x1 = x0 + PRIME_X;
	uint y1 = y0 + PRIME_Y;
	uint z1 = z0 + PRIME_Z;
	vec3 g = f - 1.0;
	float a = mix(biome_slope(salt ^ x0 ^ y0 ^ z0, f), biome_slope(salt ^ x1 ^ y0 ^ z0, vec3(g.x, f.y, f.z)), s.x);
	float b = mix(biome_slope(salt ^ x0 ^ y1 ^ z0, vec3(f.x, g.y, f.z)), biome_slope(salt ^ x1 ^ y1 ^ z0, vec3(g.x, g.y, f.z)), s.x);
	float c = mix(biome_slope(salt ^ x0 ^ y0 ^ z1, vec3(f.x, f.y, g.z)), biome_slope(salt ^ x1 ^ y0 ^ z1, vec3(g.x, f.y, g.z)), s.x);
	float d = mix(biome_slope(salt ^ x0 ^ y1 ^ z1, vec3(f.x, g.y, g.z)), biome_slope(salt ^ x1 ^ y1 ^ z1, g), s.x);
	return mix(mix(a, b, s.y), mix(c, d, s.y), s.z) * GRADIENT;
}

// How much a layer `size` m across counts, as biome_map.gd's _share().
float biome_share(float size, float detail) {
	return detail <= 0.0 ? 1.0 : clamp(2.0 * size / detail - 1.0, 0.0, 1.0);
}

// field: 0 height, 1 weather, 2 cold, 3 range, 5 hill, 7 volcano, 8 region,
// 9 canyon, 10 mesa. The first layer is
// `size` m across. Gradient noise, turned, but for the weather and the cold,
// value noise.
float biome_layers(vec3 p, int octaves, float size, float detail, int field) {
	float all = 0.0;
	float strength = 1.0;
	for (int octave = 0; octave < octaves; octave++) {
		all += strength;
		strength *= 0.5;
	}
	float total = 0.0;
	strength = 1.0;
	bool climate = field == 1 || field == 2;
	for (int octave = 0; octave < octaves; octave++) {
		float share = octave == 0 ? 1.0 : biome_share(size, detail);
		if (share <= 0.0) {
			break;
		}
		float o = float(octave);
		uint salt = uint(biome_salts[field * MOST_OCTAVES + octave]);
		vec3 q = p + vec3(o * 31.7, -o * 17.3, o * 11.1);
		total += share * strength * (climate ? biome_noise(q, salt) : biome_gradient(q, salt));
		strength *= 0.5;
		size *= 0.5;
		p = climate ? p * 2.0 : (p * BIOME_TURN) * 2.0;
	}
	return total / all;
}

// Octaves of ridged noise, as biome_map.gd's _ridges(): from 0 to 1.
float biome_ridges(vec3 p, int octaves, float size, float detail) {
	float total = 0.0;
	float all = 0.0;
	float strength = 1.0;
	float weight = 1.0;
	float span = sqrt(1.0 + RIDGE_ROUND * RIDGE_ROUND) - RIDGE_ROUND;
	for (int octave = 0; octave < octaves; octave++) {
		float n = RIDGE_MEAN;
		float share = octave == 0 ? 1.0 : biome_share(size, detail);
		if (share > 0.0) {
			float o = float(octave);
			uint salt = uint(biome_salts[4 * MOST_OCTAVES + octave]);
			float v = biome_gradient(p + vec3(o * 31.7, -o * 17.3, o * 11.1), salt);
			float m = max(1.0 - (sqrt(v * v + RIDGE_ROUND * RIDGE_ROUND) - RIDGE_ROUND) / span, 0.0);
			n = RIDGE_MEAN + share * (m * m - RIDGE_MEAN);
			p = (p * BIOME_TURN) * 2.0;
		}
		size *= 0.5;
		total += strength * weight * n;
		all += strength;
		weight = n * (2.0 - n);
		strength *= 0.5;
	}
	return total / all;
}

// Craters, as biome_map.gd's (CRATER_...).
const float CRATER_SMALLEST = 0.125;
const float CRATER_LARGEST = 0.25;
const float CRATER_SHELL = 0.125;
const float CRATER_FADE = 0.25;
const float CRATER_REACH = 1.5;
const float CRATER_DEPTH = 0.2;
const float CRATER_RIM = 0.04;
const float CRATER_FLOOR = 0.6;
const float CRATER_PEAK = 0.5;
const uint CRATER_MIX = 0x68E31DA4u;

// A crater's height (m) at `s` of its radius from its centre, as biome_map.gd's
// _crater(), and its slope by s.
vec2 biome_crater(float s, float diameter, float kept) {
	float slumps = biome_world[20];  // the width past which it turns flat-floored
	float depth = CRATER_DEPTH * diameter;
	float rim = CRATER_RIM * diameter;
	float floor_share = 0.0;
	float peak = 0.0;
	if (diameter > slumps) {
		float x = diameter / slumps;
		depth = CRATER_DEPTH * slumps * sqrt(sqrt(sqrt(x)));
		rim = CRATER_RIM / CRATER_DEPTH * depth;
		floor_share = CRATER_FLOOR * (1.0 - 1.0 / x);
		peak = CRATER_PEAK * depth * (1.0 - 1.0 / x);
	}
	depth *= kept;
	rim *= kept;
	peak *= kept;
	if (s >= CRATER_REACH) {
		return vec2(0.0);
	}
	if (s >= 1.0) {
		float t = (s - 1.0) / (CRATER_REACH - 1.0);
		return vec2(rim * (1.0 - t * t * (3.0 - 2.0 * t)), -rim * 6.0 * t * (1.0 - t) / (CRATER_REACH - 1.0));
	}
	if (s > floor_share) {
		float t = (s - floor_share) / (1.0 - floor_share);
		return vec2(-depth + (depth + rim) * (t * t), (depth + rim) * 2.0 * t / (1.0 - floor_share));
	}
	vec2 h = vec2(-depth, 0.0);
	if (peak > 0.0) {
		float w = s / (0.5 * floor_share);
		float bump = 1.0 - w * w;
		if (bump > 0.0) {
			h += vec2(peak * (bump * bump), peak * 2.0 * bump * (-2.0 * w) / (0.5 * floor_share));
		}
	}
	return h;
}

// Craters' height (m) at a unit direction, as biome_map.gd's _craters(), and
// its slope by the direction.
vec4 biome_craters_slope(vec3 u, float detail) {
	if (biome_world[16] <= 0.0) {
		return vec4(0.0);
	}
	float cell = 2.0 * biome_world[16];
	float radius = biome_world[0];
	vec4 total = vec4(0.0);
	for (int layer = 0; layer < MOST_OCTAVES; layer++) {
		if (0.5 * cell < biome_world[17]) {
			break;
		}
		float share = biome_share(0.5 * cell, detail);
		if (share <= 0.0) {
			break;
		}
		float rho = radius / cell;
		vec3 p = u * rho;
		vec3 base = floor(p - 0.5);
		vec4 high = vec4(0.0);
		vec4 low = vec4(0.0);
		uint salt = uint(biome_salts[6 * MOST_OCTAVES + layer]);
		for (int k = 0; k < 8; k++) {
			vec3 i = base + vec3(float(k & 1), float((k >> 1) & 1), float((k >> 2) & 1));
			uint h = biome_mix(salt ^ (uint(int(i.x)) * PRIME_X) ^ (uint(int(i.y)) * PRIME_Y)
					^ (uint(int(i.z)) * PRIME_Z));
			if (float(h & 0xFFFFu) >= biome_world[18] * 65536.0) {
				continue;
			}
			uint hx = biome_mix(h ^ CRATER_MIX);
			uint hy = biome_mix(hx ^ CRATER_MIX);
			uint hz = biome_mix(hy ^ CRATER_MIX);
			vec3 c = i + vec3(float(hx), float(hy), float(hz)) / 4294967296.0;
			float centre = length(c);
			if (abs(centre - rho) > CRATER_SHELL) {
				continue;
			}
			vec3 off = p - c * (rho / centre);
			float size = CRATER_SMALLEST + (CRATER_LARGEST - CRATER_SMALLEST) * (float((h >> 16u) & 0xFFFFu) / 65536.0);
			float away = length(off);
			float s = away / size;
			if (s >= CRATER_REACH) {
				continue;
			}
			float kept = 1.0 - biome_world[19] * (float(biome_mix(hz ^ CRATER_MIX)) / 4294967296.0);
			kept *= min((CRATER_SHELL - abs(centre - rho)) / (CRATER_FADE * CRATER_SHELL), 1.0);
			vec2 here = biome_crater(s, 2.0 * size * cell, kept);
			// By the direction: s grows along off, rho / size per unit of it.
			vec3 d_s = away > 0.0 ? off * (rho / (away * size)) : vec3(0.0);
			vec4 crater = vec4(here.x, here.y * d_s);
			if (crater.x > high.x) {
				high = crater;
			}
			if (crater.x < low.x) {
				low = crater;
			}
		}
		total += share * (high + low);
		cell *= 0.5;
	}
	return total;
}

float biome_craters(vec3 u, float detail) {
	return biome_craters_slope(u, detail).x;
}

// Volcanoes, as biome_map.gd's (VOLCANO_...).
const float VOLCANO_FOOT = 0.15;
const float VOLCANO_TOP = 0.13;
const float VOLCANO_SUNK = 0.14;
const float VOLCANO_WALL = 0.25;
const float VOLCANO_CLIFF = 0.04;
const float VOLCANO_REACH = 1.3;
const float VOLCANO_HILLS = 0.8;
const float VOLCANO_ROUGH = 0.08;
const int VOLCANO_OCTAVES = 3;
const float VOLCANO_FAR = 1.75;

// A volcano's height at `s` of its radius, 1 at its rim, as biome_map.gd's
// _dome().
float biome_dome(float s, float cliff) {
	if (s >= 1.0) {
		return 0.0;
	}
	float t = min((1.0 - s) / (1.0 - VOLCANO_TOP), 1.0);
	float h = (1.0 - cliff) * (t * t * (1.0 + VOLCANO_FOOT) / (t + VOLCANO_FOOT))
			+ cliff * (1.0 - smoothstep(1.0 - VOLCANO_CLIFF, 1.0, s));
	if (s < VOLCANO_TOP) {
		float floor_to = VOLCANO_TOP * (1.0 - VOLCANO_WALL);
		float w = clamp((s - floor_to) / (VOLCANO_TOP - floor_to), 0.0, 1.0);
		h -= VOLCANO_SUNK * (1.0 - w * w);
	}
	return h;
}

// As biome_map.gd's _volcano(): the dome's height (m), how much its lava covers
// the rest, and how much of hills' height it wears.
vec3 biome_volcano(vec3 u, float detail) {
	for (int i = 0; i < biome_volcano_count; i++) {
		float reach = biome_volcano_at[i].w;
		float s = length(u - biome_volcano_at[i].xyz) * biome_world[0] / reach;
		if (s < VOLCANO_FAR) {
			float size = 0.5 * reach;
			s *= 1.0 + VOLCANO_ROUGH * biome_layers(u * (biome_world[0] / size), VOLCANO_OCTAVES, size, detail, 7);
			return vec3(biome_volcano_shape[i].x * biome_dome(s, biome_volcano_shape[i].y),
					1.0 - smoothstep(1.0, VOLCANO_REACH, s), 1.0 - smoothstep(VOLCANO_HILLS, 1.0, s));
		}
	}
	return vec3(0.0);
}

// Mountains and hills (m) at a unit direction, as biome_map.gd's.
float biome_mountains(vec3 u, float detail) {
	float radius = biome_world[0];
	if (biome_world[10] <= 0.0) {
		return 0.0;
	}
	float strength = smoothstep(RANGE_FROM, RANGE_FULL, CONTRAST * biome_layers(u * (radius / biome_world[11]),
			RANGE_OCTAVES, biome_world[11], detail, 3));
	if (strength <= 0.0) {
		return 0.0;
	}
	float ridge = biome_ridges(u * (radius / biome_world[12]), RIDGE_OCTAVES,
			biome_world[12], detail);
	return biome_world[10] * strength * (ridge * ridge);
}

float biome_hills(vec3 u, float detail) {
	if (biome_world[13] <= 0.0) {
		return 0.0;
	}
	return biome_world[13] * biome_layers(u * (biome_world[0] / biome_world[14]), HILL_OCTAVES,
			biome_world[14], detail, 5);
}

// Canyons and mesas, as biome_map.gd's (REGION_..., CANYON_..., MESA_...).
const float REGION_FROM = 0.25;
const float REGION_FULL = 0.55;
const float CANYON_SPAN = 8.0;
const float CANYON_HALF = 0.06;
const int CANYON_OCTAVES = 5;
const float CANYON_FLOOR = 0.35;
const float CANYON_EDGE = 1.3;
const float STRATA = 4.0;
const float STRATA_SLOPE = 0.5;
const float CANYON_STEP = 0.08;
const float CANYON_DEEPEST = 0.8;
const int MESA_OCTAVES = 4;
const float MESA_FROM = 0.4;
const float MESA_SIDE = 0.09;
const float MESA_SHARE = 0.25;

float biome_step_up(float t) {
	return STRATA_SLOPE * t + (1.0 - STRATA_SLOPE) * smoothstep(0.5, 1.0, t);
}

float biome_canyon(float q, float steps) {
	if (q >= 1.0) {
		return 0.0;
	}
	if (q <= CANYON_FLOOR) {
		return 1.0;
	}
	float t = (q - CANYON_FLOOR) / (1.0 - CANYON_FLOOR);
	float x = t * STRATA;
	float at = min(floor(x), STRATA - 1.0);
	float stepped = (at + biome_step_up(x - at)) / STRATA;
	return 1.0 - (t + steps * (stepped - t));
}

// As biome_map.gd's _badlands(): region, cut, mesa, strata.
vec4 biome_badlands(vec3 u, float inland, float detail) {
	float regions = biome_world[21];
	if (inland <= 0.0 || regions <= 0.0) {
		return vec4(0.0);
	}
	float region = inland * smoothstep(REGION_FROM, REGION_FULL, CONTRAST
			* biome_layers(u * (biome_world[0] / regions), RANGE_OCTAVES, regions, detail, 8));
	if (region <= 0.0) {
		return vec4(0.0);
	}
	float cut = 0.0;
	float mesa = 0.0;
	float strata = 0.0;
	float width = biome_world[23];
	float share = biome_share(width, detail);
	if (share > 0.0) {
		float span = CANYON_SPAN * width;
		float q = abs(biome_layers(u * (biome_world[0] / span), CANYON_OCTAVES, span, detail, 9)) / CANYON_HALF;
		cut = share * biome_canyon(q, biome_share(CANYON_STEP * width, detail));
		strata = share * (1.0 - smoothstep(1.0, CANYON_EDGE, q));
	}
	float spread = biome_world[25];
	share = biome_share(MESA_SHARE * spread, detail);
	if (share > 0.0 && biome_world[24] > 0.0) {
		float t = clamp((CONTRAST * biome_layers(u * (biome_world[0] / spread), MESA_OCTAVES, spread, detail, 10)
				- MESA_FROM) / MESA_SIDE, 0.0, 1.0);
		mesa = share * biome_step_up(t);
		strata = max(strata, share * t);
	}
	return vec4(region, cut, mesa * (1.0 - cut), region * strata);
}

// At a unit direction, as biome_map.gd's _ground(): the height (m), and in
// `cover`, how much lava covers it, how much layered rock shows, and the
// continents' height (-1 to 1).
float biome_unit_height(vec3 u, float detail, out vec3 cover) {
	float radius = biome_world[0];
	float raised = clamp(CONTRAST * biome_layers(u * (radius / biome_world[1]), OCTAVES, biome_world[1], detail, 0)
			+ biome_world[5], -1.0, 1.0);
	float height = raised * (raised >= 0.0 ? biome_world[4] : -biome_world[3]);
	float inland = smoothstep(0.0, INLAND, raised);
	vec3 volcano = biome_volcano(u, detail);
	float open = 1.0 - volcano.y;
	vec4 badlands = open > 0.0 ? biome_badlands(u, inland, detail) : vec4(0.0);
	float hilly = (inland + (1.0 - inland) * volcano.z) * (1.0 - CANYON_DEEPEST * open * badlands.x * badlands.y);
	if (hilly > 0.0) {
		height += hilly * biome_hills(u, detail);
	}
	if (open > 0.0) {
		float left = biome_craters(u, detail);
		if (inland > 0.0 && badlands.x < 1.0) {
			left += inland * (1.0 - badlands.x) * biome_mountains(u, detail);
		}
		if (badlands.x > 0.0) {
			float depth = biome_world[22];
			float most = CANYON_DEEPEST * raised * biome_world[4];
			left += badlands.x * (biome_world[24] * badlands.z
					- badlands.y * (depth * most / sqrt(depth * depth + most * most)));
		}
		height += open * left;
	}
	cover = vec3(volcano.y, open * badlands.w, raised);
	return height + volcano.x;
}

// A height (m) at the unit direction u with places' terraces laid on it.
float biome_terraced(vec3 u, float h) {
	for (int i = 0; i < biome_terrace_count; i++) {
		float away = length(u - biome_terrace_at[i].xyz) * biome_world[0];
		vec2 reach = biome_terrace_reach[i];
		if (away < reach.y) {
			h = mix(biome_terrace_at[i].w, h, smoothstep(reach.x, reach.y, away));
		}
	}
	return h;
}

// The ground's height (m) as drawn, the sea flat at 0 m, places on their
// terraces, in this direction (as Planet.own_ground_height()).
float biome_ground(vec3 direction, float detail) {
	vec3 u = normalize(direction);
	vec3 cover;
	return biome_terraced(u, max(biome_unit_height(u, detail, cover), 0.0));
}

// How much moisture the land lacks, far from the sea and downwind of mountains,
// as biome_map.gd's _dryness().
float biome_dryness(vec3 u, float c2, float raised, float detail) {
	if (raised <= 0.0) {
		return 0.0;
	}
	float dry = biome_world[27] * smoothstep(DRY_FROM, DRY_FULL, raised);
	if (biome_world[28] > 0.0 && biome_world[10] > 0.0) {
		float wind = clamp((4.0 * c2 - 3.0) * (4.0 * c2 - 1.0), -1.0, 1.0);
		vec3 upwind = u + cross(biome_axis, u) * (wind * biome_world[29] / biome_world[0]);
		float blocked = smoothstep(RANGE_FROM, RANGE_FULL, CONTRAST * biome_layers(
				upwind * (biome_world[0] / biome_world[11]), RANGE_OCTAVES, biome_world[11], detail, 3));
		if (blocked > 0.0) {
			blocked *= smoothstep(0.0, INLAND, CONTRAST * biome_layers(upwind * (biome_world[0] / biome_world[1]),
					SHADOW_OCTAVES, biome_world[1], detail, 0) + biome_world[5]) * smoothstep(0.0, DRY_FROM, raised);
			dry += biome_world[28] * sqrt(c2) * abs(wind) * blocked;
		}
	}
	return dry;
}

// Height (m), temperature (degrees C) and moisture (0 to 1) at a unit direction
// whose height and continents' height (`raised`) are known, as biome_map.gd's
// sample(); layers finer than `detail` (m) faded out.
vec3 biome_sample_at(vec3 u, float height, float raised, float detail) {
	float radius = biome_world[0];
	float across = dot(u, biome_axis);
	float c2 = max(1.0 - across * across, 0.0);
	float belt = biome_world[9] * (((32.0 * c2 - 48.0) * c2 + 18.0) * c2 - 1.0);
	vec3 w = u * (radius / biome_world[2]);
	float moisture = clamp(biome_world[8] + belt - biome_dryness(u, c2, raised, detail)
			+ biome_world[26] * SPREAD * CONTRAST * biome_layers(w, WEATHER_OCTAVES, biome_world[2], detail, 1), 0.0, 1.0);
	float temperature = biome_world[7] + (biome_world[6] - biome_world[7]) * sqrt(c2)
			- biome_world[15] * max(height, 0.0) / 1000.0
			+ COLD * biome_layers(w, COLD_OCTAVES, biome_world[2], detail, 2);
	return vec3(height, temperature, moisture);
}

bool biome_in(vec2 limits, float value) {
	return value >= limits.x && value <= limits.y;
}

// The first rule that the sample and its `cover` (lava, layered rock, ...) meet, as
// an index.
int biome_rule(vec3 s, vec3 cover) {
	for (int i = 0; i < biome_rule_count; i++) {
		if (biome_in(biome_rule_height[i], s.x) && biome_in(biome_rule_temperature[i], s.y)
				&& biome_in(biome_rule_moisture[i], s.z) && biome_in(biome_rule_lava[i], cover.x)
				&& biome_in(biome_rule_strata[i], cover.y)) {
			return i;
		}
	}
	return max(biome_rule_count - 1, 0);
}

// The rule met in this direction, in the planet's own coordinates.
int biome_rule_at(vec3 direction, float detail) {
	vec3 u = normalize(direction);
	vec3 cover;
	float height = biome_unit_height(u, detail, cover);
	return biome_rule(biome_sample_at(u, height, cover.z, detail), cover);
}

// Heights with their slopes, for lighting each pixel by the ground under it
// (biome.gdshader's relief): one pass gives the height and how fast it changes
// each way, where finding the slope from heights a step apart takes three.
// Each returns vec4(value, its gradient by the point it was given). The values
// are those of the functions above, worked out the same way.

// smoothstep()'s slope at x.
float biome_smoothstep_slope(float from, float to, float x) {
	float t = clamp((x - from) / (to - from), 0.0, 1.0);
	return 6.0 * t * (1.0 - t) / (to - from);
}

// A corner's way up, by the last 4 bits of its hash: biome_slope() is its dot
// product with the offset (each way has two parts of 1 or -1 and one of 0, so
// the sum is the same, exactly). A table, not biome_slope()'s choices: that
// takes a fifth to two fifths off the ground's time on the graphics card.
const vec3 BIOME_WAYS[16] = {
	vec3(1.0, 1.0, 0.0), vec3(-1.0, 1.0, 0.0), vec3(1.0, -1.0, 0.0), vec3(-1.0, -1.0, 0.0),
	vec3(1.0, 0.0, 1.0), vec3(-1.0, 0.0, 1.0), vec3(1.0, 0.0, -1.0), vec3(-1.0, 0.0, -1.0),
	vec3(0.0, 1.0, 1.0), vec3(0.0, -1.0, 1.0), vec3(0.0, 1.0, -1.0), vec3(0.0, -1.0, -1.0),
	vec3(1.0, 1.0, 0.0), vec3(0.0, -1.0, 1.0), vec3(-1.0, 1.0, 0.0), vec3(0.0, -1.0, -1.0)
};

vec3 biome_slope_way(uint h) {
	return BIOME_WAYS[biome_mix(h) & 15u];
}

vec4 biome_gradient_slope(vec3 p, uint salt) {
	vec3 cell = floor(p);
	vec3 f = p - cell;
	vec3 s = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec3 ds = 30.0 * f * f * (f - 1.0) * (f - 1.0);
	uint x0 = uint(int(cell.x)) * PRIME_X;
	uint y0 = uint(int(cell.y)) * PRIME_Y;
	uint z0 = uint(int(cell.z)) * PRIME_Z;
	uint x1 = x0 + PRIME_X;
	uint y1 = y0 + PRIME_Y;
	uint z1 = z0 + PRIME_Z;
	vec3 g = f - 1.0;
	// Each corner's way up, and its value, as biome_gradient()'s.
	vec3 w000 = biome_slope_way(salt ^ x0 ^ y0 ^ z0);
	vec3 w100 = biome_slope_way(salt ^ x1 ^ y0 ^ z0);
	vec3 w010 = biome_slope_way(salt ^ x0 ^ y1 ^ z0);
	vec3 w110 = biome_slope_way(salt ^ x1 ^ y1 ^ z0);
	vec3 w001 = biome_slope_way(salt ^ x0 ^ y0 ^ z1);
	vec3 w101 = biome_slope_way(salt ^ x1 ^ y0 ^ z1);
	vec3 w011 = biome_slope_way(salt ^ x0 ^ y1 ^ z1);
	vec3 w111 = biome_slope_way(salt ^ x1 ^ y1 ^ z1);
	float v000 = dot(w000, f);
	float v100 = dot(w100, vec3(g.x, f.y, f.z));
	float v010 = dot(w010, vec3(f.x, g.y, f.z));
	float v110 = dot(w110, vec3(g.x, g.y, f.z));
	float v001 = dot(w001, vec3(f.x, f.y, g.z));
	float v101 = dot(w101, vec3(g.x, f.y, g.z));
	float v011 = dot(w011, vec3(f.x, g.y, g.z));
	float v111 = dot(w111, g);
	float a = mix(v000, v100, s.x);
	float b = mix(v010, v110, s.x);
	float c = mix(v001, v101, s.x);
	float d = mix(v011, v111, s.x);
	float value = mix(mix(a, b, s.y), mix(c, d, s.y), s.z);
	// The corners' ways up, blended as their values are...
	vec3 way = mix(mix(mix(w000, w100, s.x), mix(w010, w110, s.x), s.y),
			mix(mix(w001, w101, s.x), mix(w011, w111, s.x), s.y), s.z);
	// ...and the blend's own change across the cell.
	float by_x = mix(mix(v100 - v000, v110 - v010, s.y), mix(v101 - v001, v111 - v011, s.y), s.z);
	float by_y = mix(b - a, d - c, s.z);
	float by_z = mix(c, d, s.y) - mix(a, b, s.y);
	return vec4(value, way + ds * vec3(by_x, by_y, by_z)) * GRADIENT;
}

// As biome_layers(), for the gradient noise fields (0 height, 3 range, 5 hill,
// 7 volcano, 8 region, 9 canyon, 10 mesa).
vec4 biome_layers_slope(vec3 p, int octaves, float size, float detail, int field) {
	float all = 0.0;
	float strength = 1.0;
	for (int octave = 0; octave < octaves; octave++) {
		all += strength;
		strength *= 0.5;
	}
	vec4 total = vec4(0.0);
	strength = 1.0;
	// From a slope by this octave's point to one by the first's: the turns
	// and doublings so far, undone.
	mat3 back = mat3(1.0);
	for (int octave = 0; octave < octaves; octave++) {
		float share = octave == 0 ? 1.0 : biome_share(size, detail);
		if (share <= 0.0) {
			break;
		}
		float o = float(octave);
		uint salt = uint(biome_salts[field * MOST_OCTAVES + octave]);
		vec4 n = biome_gradient_slope(p + vec3(o * 31.7, -o * 17.3, o * 11.1), salt);
		total += share * strength * vec4(n.x, back * n.yzw);
		strength *= 0.5;
		size *= 0.5;
		p = (p * BIOME_TURN) * 2.0;
		back = back * BIOME_TURN * 2.0;
	}
	return total / all;
}

// As biome_ridges().
vec4 biome_ridges_slope(vec3 p, int octaves, float size, float detail) {
	vec4 total = vec4(0.0);
	float all = 0.0;
	float strength = 1.0;
	vec4 weight = vec4(1.0, 0.0, 0.0, 0.0);
	float span = sqrt(1.0 + RIDGE_ROUND * RIDGE_ROUND) - RIDGE_ROUND;
	mat3 back = mat3(1.0);
	for (int octave = 0; octave < octaves; octave++) {
		vec4 n = vec4(RIDGE_MEAN, 0.0, 0.0, 0.0);
		float share = octave == 0 ? 1.0 : biome_share(size, detail);
		if (share > 0.0) {
			float o = float(octave);
			uint salt = uint(biome_salts[4 * MOST_OCTAVES + octave]);
			vec4 v = biome_gradient_slope(p + vec3(o * 31.7, -o * 17.3, o * 11.1), salt);
			v.yzw = back * v.yzw;
			float round = sqrt(v.x * v.x + RIDGE_ROUND * RIDGE_ROUND);
			float m = 1.0 - (round - RIDGE_ROUND) / span;
			vec3 dm = m > 0.0 ? -(v.x / round) / span * v.yzw : vec3(0.0);
			m = max(m, 0.0);
			n = vec4(RIDGE_MEAN + share * (m * m - RIDGE_MEAN), share * 2.0 * m * dm);
			p = (p * BIOME_TURN) * 2.0;
			back = back * BIOME_TURN * 2.0;
		}
		size *= 0.5;
		total += strength * vec4(weight.x * n.x, weight.yzw * n.x + weight.x * n.yzw);
		all += strength;
		weight = vec4(n.x * (2.0 - n.x), (2.0 - 2.0 * n.x) * n.yzw);
		strength *= 0.5;
	}
	return total / all;
}

// As biome_mountains() and biome_hills(), by the unit direction.
vec4 biome_mountains_slope(vec3 u, float detail) {
	float radius = biome_world[0];
	if (biome_world[10] <= 0.0) {
		return vec4(0.0);
	}
	float k = radius / biome_world[11];
	vec4 range = biome_layers_slope(u * k, RANGE_OCTAVES, biome_world[11], detail, 3);
	float x = CONTRAST * range.x;
	float strength = smoothstep(RANGE_FROM, RANGE_FULL, x);
	if (strength <= 0.0) {
		return vec4(0.0);
	}
	vec3 d_strength = biome_smoothstep_slope(RANGE_FROM, RANGE_FULL, x) * CONTRAST * k * range.yzw;
	float r = radius / biome_world[12];
	vec4 ridge = biome_ridges_slope(u * r, RIDGE_OCTAVES, biome_world[12], detail);
	vec3 d_ridge = r * ridge.yzw;
	float tallest = biome_world[10];
	return tallest * vec4(strength * ridge.x * ridge.x,
			d_strength * ridge.x * ridge.x + strength * 2.0 * ridge.x * d_ridge);
}

vec4 biome_hills_slope(vec3 u, float detail) {
	if (biome_world[13] <= 0.0) {
		return vec4(0.0);
	}
	float k = biome_world[0] / biome_world[14];
	vec4 hills = biome_layers_slope(u * k, HILL_OCTAVES, biome_world[14], detail, 5);
	return biome_world[13] * vec4(hills.x, k * hills.yzw);
}

// biome_dome()'s slope by s.
float biome_dome_slope(float s, float cliff) {
	if (s >= 1.0) {
		return 0.0;
	}
	float slope = -cliff * biome_smoothstep_slope(1.0 - VOLCANO_CLIFF, 1.0, s);
	if (s >= VOLCANO_TOP) {
		float t = (1.0 - s) / (1.0 - VOLCANO_TOP);
		float foot = t + VOLCANO_FOOT;
		slope -= (1.0 - cliff) * (1.0 + VOLCANO_FOOT) * t * (t + 2.0 * VOLCANO_FOOT) / (foot * foot)
				/ (1.0 - VOLCANO_TOP);
	} else {
		float floor_to = VOLCANO_TOP * (1.0 - VOLCANO_WALL);
		float w = clamp((s - floor_to) / (VOLCANO_TOP - floor_to), 0.0, 1.0);
		slope += VOLCANO_SUNK * 2.0 * w / (VOLCANO_TOP - floor_to);
	}
	return slope;
}

// As biome_volcano(), each with its slope by the unit direction.
void biome_volcano_slope(vec3 u, float detail, out vec4 dome, out vec4 lava, out vec4 hills) {
	dome = vec4(0.0);
	lava = vec4(0.0);
	hills = vec4(0.0);
	for (int i = 0; i < biome_volcano_count; i++) {
		float reach = biome_volcano_at[i].w;
		float scale = biome_world[0] / reach;
		vec3 off = u - biome_volcano_at[i].xyz;
		float away = length(off);
		float s = away * scale;
		if (s < VOLCANO_FAR) {
			float size = 0.5 * reach;
			float k = biome_world[0] / size;
			vec4 rough = VOLCANO_ROUGH * biome_layers_slope(u * k, VOLCANO_OCTAVES, size, detail, 7);
			vec3 d_s = (away > 0.0 ? off * (scale / away) : vec3(0.0)) * (1.0 + rough.x) + s * k * rough.yzw;
			s *= 1.0 + rough.x;
			vec2 shape = biome_volcano_shape[i];
			dome = shape.x * vec4(biome_dome(s, shape.y), biome_dome_slope(s, shape.y) * d_s);
			lava = vec4(1.0 - smoothstep(1.0, VOLCANO_REACH, s), -biome_smoothstep_slope(1.0, VOLCANO_REACH, s) * d_s);
			hills = vec4(1.0 - smoothstep(VOLCANO_HILLS, 1.0, s), -biome_smoothstep_slope(VOLCANO_HILLS, 1.0, s) * d_s);
			return;
		}
	}
}

// biome_step_up()'s slope by t.
float biome_step_up_slope(float t) {
	return STRATA_SLOPE + (1.0 - STRATA_SLOPE) * biome_smoothstep_slope(0.5, 1.0, t);
}

// biome_canyon()'s slope by q.
float biome_canyon_slope(float q, float steps) {
	if (q >= 1.0 || q <= CANYON_FLOOR) {
		return 0.0;
	}
	float x = (q - CANYON_FLOOR) / (1.0 - CANYON_FLOOR) * STRATA;
	// By the wall's own t: STRATA times as fast, each step a STRATA-th as high.
	float stepped = biome_step_up_slope(x - min(floor(x), STRATA - 1.0));
	return -(1.0 + steps * (stepped - 1.0)) / (1.0 - CANYON_FLOOR);
}

// As biome_badlands(), from `inland` and its slope, each with its slope by the
// unit direction; `strata` has none, as only colours use it.
void biome_badlands_slope(vec3 u, vec4 inland, float detail, out vec4 region, out vec4 cut, out vec4 mesa,
		out float strata) {
	region = vec4(0.0);
	cut = vec4(0.0);
	mesa = vec4(0.0);
	strata = 0.0;
	float regions = biome_world[21];
	if (inland.x <= 0.0 || regions <= 0.0) {
		return;
	}
	float k = biome_world[0] / regions;
	vec4 noise = CONTRAST * biome_layers_slope(u * k, RANGE_OCTAVES, regions, detail, 8);
	float full = smoothstep(REGION_FROM, REGION_FULL, noise.x);
	if (full <= 0.0) {
		return;
	}
	region = vec4(inland.x * full, inland.yzw * full
			+ inland.x * biome_smoothstep_slope(REGION_FROM, REGION_FULL, noise.x) * k * noise.yzw);
	float width = biome_world[23];
	float share = biome_share(width, detail);
	if (share > 0.0) {
		float span = CANYON_SPAN * width;
		k = biome_world[0] / span;
		noise = biome_layers_slope(u * k, CANYON_OCTAVES, span, detail, 9) / CANYON_HALF;
		float q = abs(noise.x);
		vec3 d_q = (noise.x < 0.0 ? -k : k) * noise.yzw;
		float steps = biome_share(CANYON_STEP * width, detail);
		cut = share * vec4(biome_canyon(q, steps), biome_canyon_slope(q, steps) * d_q);
		strata = share * (1.0 - smoothstep(1.0, CANYON_EDGE, q));
	}
	float spread = biome_world[25];
	share = biome_share(MESA_SHARE * spread, detail);
	if (share > 0.0 && biome_world[24] > 0.0) {
		k = biome_world[0] / spread;
		noise = CONTRAST * biome_layers_slope(u * k, MESA_OCTAVES, spread, detail, 10);
		float t = clamp((noise.x - MESA_FROM) / MESA_SIDE, 0.0, 1.0);
		vec3 d_t = t > 0.0 && t < 1.0 ? k / MESA_SIDE * noise.yzw : vec3(0.0);
		mesa = share * vec4(biome_step_up(t), biome_step_up_slope(t) * d_t);
		strata = max(strata, share * t);
	}
	mesa = vec4(mesa.x * (1.0 - cut.x), mesa.yzw * (1.0 - cut.x) - mesa.x * cut.yzw);
	strata *= region.x;
}

// As biome_unit_height().
vec4 biome_unit_height_slope(vec3 u, float detail, out vec3 cover) {
	float radius = biome_world[0];
	float k = radius / biome_world[1];
	vec4 land = biome_layers_slope(u * k, OCTAVES, biome_world[1], detail, 0);
	float x = CONTRAST * land.x + biome_world[5];
	float raised = clamp(x, -1.0, 1.0);
	vec3 d_raised = abs(x) < 1.0 ? CONTRAST * k * land.yzw : vec3(0.0);
	float scale = raised >= 0.0 ? biome_world[4] : -biome_world[3];
	vec4 height = vec4(raised * scale, d_raised * scale);
	vec4 inland = vec4(smoothstep(0.0, INLAND, raised), biome_smoothstep_slope(0.0, INLAND, raised) * d_raised);
	vec4 dome;
	vec4 lava;
	vec4 worn;
	biome_volcano_slope(u, detail, dome, lava, worn);
	vec4 open = vec4(1.0 - lava.x, -lava.yzw);
	vec4 region = vec4(0.0);
	vec4 cut = vec4(0.0);
	vec4 mesa = vec4(0.0);
	float strata = 0.0;
	if (open.x > 0.0) {
		biome_badlands_slope(u, inland, detail, region, cut, mesa, strata);
	}
	float hilly = inland.x + (1.0 - inland.x) * worn.x;
	if (hilly > 0.0) {
		vec4 hills = biome_hills_slope(u, detail);
		vec3 d_hilly = (1.0 - worn.x) * inland.yzw + (1.0 - inland.x) * worn.yzw;
		float lower = 1.0 - CANYON_DEEPEST * open.x * region.x * cut.x;
		vec3 d_lower = -CANYON_DEEPEST * (open.yzw * region.x * cut.x + open.x * region.yzw * cut.x
				+ open.x * region.x * cut.yzw);
		d_hilly = d_hilly * lower + hilly * d_lower;
		hilly *= lower;
		height += vec4(hilly * hills.x, d_hilly * hills.x + hilly * hills.yzw);
	}
	if (open.x > 0.0) {
		vec4 left = biome_craters_slope(u, detail);
		if (inland.x > 0.0 && region.x < 1.0) {
			vec4 mountains = biome_mountains_slope(u, detail);
			float much = inland.x * (1.0 - region.x);
			vec3 d_much = inland.yzw * (1.0 - region.x) - inland.x * region.yzw;
			left += vec4(much * mountains.x, d_much * mountains.x + much * mountains.yzw);
		}
		if (region.x > 0.0) {
			float depth = biome_world[22];
			float most = CANYON_DEEPEST * raised * biome_world[4];
			float across = sqrt(depth * depth + most * most);
			float deep = depth * most / across;
			float share = depth / across;
			vec3 d_deep = share * share * share * CANYON_DEEPEST * biome_world[4] * d_raised;
			vec4 shape = vec4(biome_world[24] * mesa.x - cut.x * deep,
					biome_world[24] * mesa.yzw - cut.yzw * deep - cut.x * d_deep);
			left += vec4(region.x * shape.x, region.yzw * shape.x + region.x * shape.yzw);
		}
		height += vec4(open.x * left.x, open.x * left.yzw + left.x * open.yzw);
	}
	cover = vec3(lava.x, open.x * strata, raised);
	return height + dome;
}

// As biome_ground(), from the unit direction u and its height as
// biome_unit_height_slope() gives it.
vec4 biome_ground_slope(vec3 u, vec4 unit) {
	vec4 h = unit.x > 0.0 ? unit : vec4(0.0);
	for (int i = 0; i < biome_terrace_count; i++) {
		vec3 off = u - biome_terrace_at[i].xyz;
		float away = length(off) * biome_world[0];
		vec2 reach = biome_terrace_reach[i];
		if (away < reach.y) {
			float level = biome_terrace_at[i].w;
			float keep = smoothstep(reach.x, reach.y, away);
			vec3 d_keep = away > 0.0
					? biome_smoothstep_slope(reach.x, reach.y, away) * biome_world[0] * off / length(off) : vec3(0.0);
			h = vec4(mix(level, h.x, keep), keep * h.yzw + (h.x - level) * d_keep);
		}
	}
	return h;
}

// The ground's way up at the unit direction u, its height and slope by the
// direction as biome_ground_slope() gives them: tilted by the slope along it.
vec3 biome_ground_normal(vec3 u, vec4 ground) {
	vec3 along = (ground.yzw - u * dot(ground.yzw, u)) / biome_world[0];  // m a metre
	return normalize(u - along);
}
