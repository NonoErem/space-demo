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

const int MAX_RULES = 16;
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
const float LAPSE = 6.5;
const float SPREAD = 0.55;
const float CONTRAST = 1.7;
const float GRADIENT = 1.49;
// The turn between octaves, as biome_map.gd's TURN (by rows; GLSL fills a mat3
// by columns, so this is its transpose, used as v * BIOME_TURN).
const mat3 BIOME_TURN = mat3(vec3(4.0, -20.0, 22.0) / 30.0, vec3(28.0, 10.0, 4.0) / 30.0,
		vec3(-10.0, 20.0, 20.0) / 30.0);
const uint PRIME_X = 73856093u;
const uint PRIME_Y = 19349663u;
const uint PRIME_Z = 83492791u;

uniform int biome_salts[60];  // MOST_OCTAVES each: height, weather, cold, range, ridge, hill
// radius, land, weather, lowest, highest, sea, equator, poles, wet, belts,
// mountains' height, ranges, ridges, hills' height, size
uniform float biome_world[15];
uniform vec3 biome_axis = vec3(0.0, 1.0, 0.0);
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
uniform vec3 biome_rule_color[MAX_RULES];  // linear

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

// field: 0 height, 1 weather, 2 cold, 3 range, 5 hill. The first layer is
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

// The height (m) at a unit direction, as biome_map.gd's _height().
float biome_unit_height(vec3 u, float detail) {
	float radius = biome_world[0];
	float raised = clamp(CONTRAST * biome_layers(u * (radius / biome_world[1]), OCTAVES, biome_world[1], detail, 0)
			+ biome_world[5], -1.0, 1.0);
	float height = raised * (raised >= 0.0 ? biome_world[4] : -biome_world[3]);
	float inland = smoothstep(0.0, INLAND, raised);
	if (inland > 0.0) {
		height += inland * (biome_mountains(u, detail) + biome_hills(u, detail));
	}
	return height;
}

// The ground's height (m) as drawn, the sea flat at 0 m, places on their
// terraces, in this direction (as Planet.own_ground_height()).
float biome_ground(vec3 direction, float detail) {
	vec3 u = normalize(direction);
	float h = max(biome_unit_height(u, detail), 0.0);
	for (int i = 0; i < biome_terrace_count; i++) {
		float away = length(u - biome_terrace_at[i].xyz) * biome_world[0];
		vec2 reach = biome_terrace_reach[i];
		if (away < reach.y) {
			h = mix(biome_terrace_at[i].w, h, smoothstep(reach.x, reach.y, away));
		}
	}
	return h;
}

// Height (m), temperature (degrees C) and moisture (0 to 1) in this direction,
// in the planet's own coordinates; layers finer than `detail` (m) faded out.
vec3 biome_sample(vec3 direction, float detail) {
	vec3 u = normalize(direction);
	float radius = biome_world[0];
	float height = biome_unit_height(u, detail);
	float across = dot(u, biome_axis);
	float c2 = max(1.0 - across * across, 0.0);
	float belt = biome_world[9] * (((32.0 * c2 - 48.0) * c2 + 18.0) * c2 - 1.0);
	vec3 w = u * (radius / biome_world[2]);
	float moisture = clamp(biome_world[8] + belt
			+ SPREAD * CONTRAST * biome_layers(w, WEATHER_OCTAVES, biome_world[2], detail, 1), 0.0, 1.0);
	float temperature = biome_world[7] + (biome_world[6] - biome_world[7]) * sqrt(c2)
			- LAPSE * max(height, 0.0) / 1000.0
			+ COLD * biome_layers(w, COLD_OCTAVES, biome_world[2], detail, 2);
	return vec3(height, temperature, moisture);
}

bool biome_in(vec2 limits, float value) {
	return value >= limits.x && value <= limits.y;
}

// The first rule the sample meets, as an index.
int biome_rule(vec3 s) {
	for (int i = 0; i < biome_rule_count; i++) {
		if (biome_in(biome_rule_height[i], s.x) && biome_in(biome_rule_temperature[i], s.y)
				&& biome_in(biome_rule_moisture[i], s.z)) {
			return i;
		}
	}
	return max(biome_rule_count - 1, 0);
}

vec3 biome_color(vec3 direction, float detail) {
	return biome_rule_color[biome_rule(biome_sample(direction, detail))];
}
