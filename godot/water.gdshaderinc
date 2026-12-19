// The sea, drawn by biome.gdshader where a biome is water: the ground there is
// flat at 0 m, and its look says the rest, from the seabed's true depth (m).

const int WATER_WAVES = 12;  // sea.gd's

// Each wave: its vector in the planet's own coordinates (radians a metre), and
// its steepest slope. water_phase is where each one is at the mesh's anchor,
// now: worked out in double precision (sea.gd), as it is far from the centre.
uniform vec4 water_wave[WATER_WAVES];
uniform float water_phase[WATER_WAVES];
uniform float water_waves = 0.0;     // 1: waves and foam, near the ship
uniform float water_run = 0.0;       // how far the surf's lines have run in, 0 to 1 and again
uniform vec3 water_deep = vec3(0.02, 0.08, 0.19);  // linear
uniform vec3 water_bed = vec3(0.56, 0.47, 0.27);   // the sand under it, linear
uniform vec3 water_sky = vec3(0.0);  // what it reflects, linear

// The light kept by a metre of water: red goes first, so shallows are turquoise.
const vec3 WATER_LOSS = vec3(0.40, 0.065, 0.055);
const float WATER_CALM = 0.02;       // slopes' variance finer than the waves drawn
const float WATER_LINES = 1.2;       // m deep where surf starts to show
const float WATER_LINE_APART = 0.35; // m of depth between two lines

// The colour of the water itself, lit: the bed through it, down and back up.
vec3 water_body(float depth, vec3 bed) {
	vec3 kept = exp(-2.0 * depth * WATER_LOSS);
	return mix(water_deep, bed, kept);
}

// The waves' slope at a point `at` m from the mesh's anchor (the planet's own
// coordinates); waves too short for a pixel are left out, and their share of
// the slopes' variance given in `rough`; `swell`, from -1 to 1, how high the
// long ones are, and `chop` the next ones.
vec3 water_slope(vec3 at, vec3 up, float detail, out float rough, out float swell,
		out float chop) {
	vec3 slope = vec3(0.0);
	rough = WATER_CALM * WATER_CALM;
	swell = 0.0;
	chop = 0.0;
	for (int i = 0; i < WATER_WAVES; i++) {
		vec3 k = water_wave[i].xyz;
		float many = length(k);
		vec3 along = (k - up * dot(k, up)) / many * water_wave[i].w;
		float length_of = 6.2831853 / many;
		float seen = 1.0 - smoothstep(0.15, 0.5, detail / length_of);
		float angle = dot(k, at) + water_phase[i];
		slope += along * (seen * cos(angle));
		rough += 0.5 * dot(along, along) * (1.0 - seen * seen);
		if (i < 3) {
			swell += seen * sin(angle) / 3.0;
		} else if (i < 8) {
			chop += seen * sin(angle) / 5.0;
		}
	}
	return slope;
}

// How much foam, 0 to 1, where the water is this deep: the edge washing in and
// out with the swell, and lines of surf running in. `across` is how much the
// depth changes over a pixel: lines finer than that are left out.
float water_foam(float depth, float swell, float chop, float across) {
	float edge = 0.06 + 0.03 * swell + 0.02 * chop;  // never below 1 cm
	float foam = 1.0 - smoothstep(edge * 0.5, edge + across, depth);
	foam *= edge / (edge + across);  // only its share of a pixel wider than it is
	float line = fract(depth / WATER_LINE_APART + water_run + 0.25 * swell);
	// Soft both ways: on a large planet the depth is only good to about half a
	// centimetre, which shows as grain on sharper edges.
	float surf = 0.7 * smoothstep(0.5, 0.85, line) * (1.0 - smoothstep(0.85, 1.0, line));
	surf *= (1.0 - smoothstep(0.0, WATER_LINES, depth)) * (1.0 - smoothstep(0.1, 0.4, across / WATER_LINE_APART));
	surf *= smoothstep(-0.3, 0.4, chop);
	return clamp(max(foam, surf), 0.0, 1.0);
}
