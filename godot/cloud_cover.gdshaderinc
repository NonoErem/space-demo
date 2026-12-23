// Where a planet's clouds are, for what draws them (clouds.gdshader) and what is
// in their shadow (biome.gdshader, far_trees.gdshader, plant.gdshaderinc). No game
// rules here. clouds.gd sets it all.
//
// Lengths are in metres, from the ship, which is at the scene's origin. A
// planet's radius is too long for single precision to keep small lengths beside
// it, so heights and distances are worked out from the ship's own height, never
// from the planet's centre.

const float CLOUD_SYSTEMS = 0.3; // how much more or less cloudy the weather systems make it
// The weather's noise fades out as a pixel gets this wide (m): it repeats, and
// from far away that shows as a weave.
const float CLOUD_WEAVE_FROM = 2000.0;
const float CLOUD_WEAVE_FULL = 7000.0;
// How much of the noise each smaller copy leaves out (standard deviation).
const float CLOUD_LEFT_OUT[7] = { 0.0, 0.023, 0.045, 0.075, 0.104, 0.119, 0.122 };
const float CLOUD_DARK = 0.65;   // of the sun's light a cloud keeps from the ground, its own glow counted
const float CLOUD_DARK_RAIN = 0.78; // and one it rains from
const float CLOUD_RAINS_AT = 0.19; // how thick clouds are for it to rain half as hard as it can
const float CLOUD_RAIN_EDGE = 0.06; // and how much more or less for hardly any, or its hardest
// How much a single cloud counts for it, beside how cloudy it is all round: they
// pass in minutes, which would make rain start and stop all day.
const float CLOUD_RAIN_SINGLE = 0.35;
const float CLOUD_RAIN_COPY = 2.0; // of the noise: showers have no shapes under some 500 m, or they would flicker as they pass
const float CLOUD_RAIN_FROM = 0.15; // of the way up through the layer, where it falls from
const float CLOUD_RAIN_FAR = 70000.0; // m from the ship, no rain is drawn farther
const float CLOUD_WET_FAR = 140000.0; // m from the ship, how far it is known how wet the ground is
const float CLOUD_WET_LEAVES = 0.85; // of their colour, what wet plants and rocks keep
const float CLOUD_AMBIENT = 0.07; // the light there is without the sun, beside it (main.tscn)

uniform sampler3D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 cloud_up;            // from the planet's centre to the ship, in the scene
uniform float cloud_altitude;     // m, the ship's
uniform float cloud_radius;       // m, the planet's
uniform float cloud_base;         // m above the broad height of the land, the layer's lowest and highest
uniform float cloud_top;
uniform vec2 cloud_cover;         // 0 to 1, how much of the sky: over the driest land, the wettest
uniform float cloud_drawn = 1.0;  // the scale the planet is drawn at (view_math.gd)
// The clouds twice, each turning with its wind: from the east, from the west.
uniform mat3 cloud_to_noise[2];   // from the scene to the noise's own directions
uniform vec3 cloud_at_weather[2]; // where the ship is in each size of noise (0 to 1)
uniform vec3 cloud_at_cloud[2];
uniform vec3 cloud_sizes;         // m, of each: weather, clouds, their edges
uniform mat3 cloud_to_own;        // from the scene to the planet's own turning directions
uniform vec3 cloud_axis;          // its spin axis, there
// By direction: the climate's moisture (0 to 1), the land's broad height (m).
uniform samplerCube cloud_land : filter_linear, repeat_disable;
uniform float cloud_known;        // 0 to 1, how much the moisture and the next count: they take a while to make
// By direction, turned back with each wind: how cloudy its weather systems make
// it (cloud_systems.gd), 0.5 for as usual: from the east in red, the west in green;
// and at a later time, in blue and alpha.
uniform samplerCube cloud_systems : filter_linear_mipmap, repeat_disable;
uniform float cloud_between;      // 0 to 1, how far on it is from the one time to the other
uniform mat3 cloud_to_start[2];   // from the planet's directions to where each wind's clouds started
uniform vec3 cloud_sun;           // towards it, in the scene
uniform vec3 cloud_rain_right;    // the map of the rain's own directions (rain_map.gdshader), level
uniform vec3 cloud_rain_ahead;
uniform sampler2D cloud_rain_map : filter_linear, repeat_disable, hint_default_black; // itself: not for rain_map.gdshader
uniform float cloud_rain_shown;   // 0 to 1, how much the map counts: it is not made from space
uniform sampler2D cloud_wet_map : filter_linear, repeat_disable, hint_default_black; // how wet the ground is (wet_map.gdshader)
uniform vec3 cloud_wet_right;     // that map's own directions, in the planet's turning ones
uniform vec3 cloud_wet_ahead;
uniform float cloud_snowing;      // 0 to 1, how much of the rain at the ship is snow, which wets nothing
uniform float cloud_dimmed;       // 0 to 1, of the sun's light, how much is already taken from everything (main.gd)
uniform float cloud_sunlit = 1.0; // 0 to 1, how much of the sun's light gets there but for clouds: none at night (main.gd)
uniform float cloud_rains = 1.0;  // 0: no rain, only clouds
uniform float cloud_shadows = 0.0; // 1: what is drawn is in their shadow

float cloud_height_of(vec3 p) {
	float centre = cloud_altitude + cloud_radius;
	return cloud_altitude + (2.0 * centre * dot(p, cloud_up) + dot(p, p)) / (centre + length(p + cloud_up * centre));
}

// How far along a line of sight a height is crossed: twice, or x > y for never.
vec2 cloud_crossings(vec3 from, float from_height, vec3 way, float height) {
	float along = dot(from, way) + dot(cloud_up, way) * (cloud_altitude + cloud_radius);
	float power = (from_height - height) * (2.0 * cloud_radius + from_height + height);
	float inside = along * along - power;
	if (inside < 0.0) {
		return vec2(1.0, -1.0);
	}
	// The longer root first: the other by division keeps its precision.
	float q = -(along + (along < 0.0 ? -1.0 : 1.0) * sqrt(inside));
	float other = q == 0.0 ? 0.0 : power / q;
	return vec2(min(q, other), max(q, other));
}

// Which copy of the noise leaves out shapes finer than `blur` (m).
float cloud_copy_for(float blur, float size) {
	const float CELLS = 96.0; // across the noise
	return log2(max(blur * CELLS / size, 1.0));
}

// How cloudy that part of the sky is, about 0 (x), and how much of each wind's
// clouds are there (yz). The winds are the climate's (core/biome_map.gd,
// _dryness()), from the east up to 30 degrees from the equator, from the west to
// 60, and from the east again. Where they meet both count, each by the square
// root of its share: the sum of two noises then varies as much as one. `own`:
// the point's direction from the planet's centre, in its own turning directions.
vec3 cloud_weather_at(vec3 p, vec3 own, float wetness, float pixel) {
	float across = dot(own, cloud_axis);
	float c2 = 1.0 - across * across;
	float east = smoothstep(-0.25, 0.25, (4.0 * c2 - 3.0) * (4.0 * c2 - 1.0));
	vec2 winds = sqrt(vec2(east, 1.0 - east));
	float wet = mix(0.5, wetness, cloud_known);
	float share = mix(cloud_cover.x, cloud_cover.y, wet);
	float sum = (share - 0.5) * 0.7;
	// Less where there are always or never clouds.
	float systems_here = cloud_known * CLOUD_SYSTEMS * 4.0 * share * (1.0 - share);
	float copy = cloud_copy_for(pixel, cloud_sizes.x);
	float even = smoothstep(CLOUD_WEAVE_FROM, CLOUD_WEAVE_FULL, pixel);
	float map_copy = log2(max(pixel * float(textureSize(cloud_systems, 0).x) / (1.57 * cloud_radius), 1.0));
	for (int i = 0; i < 2; i++) {
		if (winds[i] > 0.0) {
			sum += winds[i] * (1.0 - even) * (textureLod(cloud_noise, cloud_at_weather[i] + cloud_to_noise[i] * p / cloud_sizes.x, copy).r - 0.5) * 0.7;
			vec4 then = textureLod(cloud_systems, cloud_to_start[i] * own, map_copy);
			vec2 both = mix(then.rg, then.ba, cloud_between);
			sum += winds[i] * ((i == 0 ? both.x : both.y) * 2.0 - 1.0) * systems_here;
		}
	}
	return vec3(sum, winds);
}

float cloud_left_out(float copy) {
	int i = int(min(copy, 5.0));
	return mix(CLOUD_LEFT_OUT[i], CLOUD_LEFT_OUT[i + 1], min(copy - float(i), 1.0));
}

// How much of a wide pixel clouds hide, 0 to 1. The noise too fine for it is
// left out of the sum, so this is how likely that noise is to make a cloud
// there: a grey veil over many small ones, not all or nothing.
float cloud_hidden(vec3 p, vec3 weather, float pixel) {
	float copy = cloud_copy_for(pixel, cloud_sizes.y);
	float even = smoothstep(CLOUD_WEAVE_FROM, CLOUD_WEAVE_FULL, pixel);
	float spread = length(vec2(cloud_left_out(copy), 0.7 * mix(cloud_left_out(cloud_copy_for(pixel, cloud_sizes.x)), CLOUD_LEFT_OUT[6], even)));
	// As many as when walked through (measured): right to their thin sides where
	// a pixel shows their shape, for their shadows; less of a wide one.
	float d = weather.x - mix(0.01, 0.08, min(spread / 0.06, 1.0));
	for (int i = 0; i < 2; i++) {
		if (weather[i + 1] > 0.0) {
			d += weather[i + 1] * (textureLod(cloud_noise, cloud_at_cloud[i] + cloud_to_noise[i] * p / cloud_sizes.y, copy).r - 0.5);
		}
	}
	return 1.0 / (1.0 + exp(-1.7 * d / max(spread, 0.01)));
}

// How hard it rains where clouds are that thick, 0 to 1. As rain_at() in clouds.gd,
// which must follow any change.
float cloud_rain_of(float thick) {
	return cloud_rains / (1.0 + exp(-1.7 * (thick - CLOUD_RAINS_AT) / CLOUD_RAIN_EDGE));
}

// How hard it rains from a point of the clouds.
float cloud_rain(vec3 p, vec3 weather) {
	float d = weather.x;
	if (d < CLOUD_RAINS_AT - 0.3) {
		return 0.0; // the clouds' noise never reaches it: saves reading it
	}
	for (int i = 0; i < 2; i++) {
		if (weather[i + 1] > 0.0) {
			d += CLOUD_RAIN_SINGLE * weather[i + 1] * (textureLod(cloud_noise, cloud_at_cloud[i] + cloud_to_noise[i] * p / cloud_sizes.y, CLOUD_RAIN_COPY).r - 0.5);
		}
	}
	return cloud_rain_of(d);
}

// How wide a pixel is (m), a metre away.
float cloud_pixel(mat4 projection, vec2 viewport) {
	return 2.0 / (abs(projection[1][1]) * viewport.y);
}

// How much of its light clouds keep from a point, 0 to 1: where the way to the
// sun crosses the thick of them, as they are drawn from far away, once. As
// shade_at() in clouds.gd, which must follow any change.
float cloud_shadow(vec3 p, float pixel) {
	vec3 to_centre = cloud_up * (cloud_altitude + cloud_radius);
	float middle = cloud_base + 0.25 * (cloud_top - cloud_base);
	float height = cloud_height_of(p);
	float land_here = textureLod(cloud_land, cloud_to_own * normalize(p + to_centre), 0.0).g;
	vec2 at = cloud_crossings(p, height, cloud_sun, middle + land_here);
	if (at.x > at.y || at.y <= 0.0) {
		return 0.0; // a mountain over them
	}
	// Again, with the land's height there.
	vec3 q = p + cloud_sun * at.y;
	at = cloud_crossings(p, height, cloud_sun, middle + textureLod(cloud_land, cloud_to_own * normalize(q + to_centre), 0.0).g);
	if (at.x > at.y || at.y <= 0.0) {
		return 0.0;
	}
	q = p + cloud_sun * at.y;
	vec3 above = normalize(q + to_centre);
	vec3 own = cloud_to_own * above;
	vec2 land = textureLod(cloud_land, own, 0.0).rg;
	float share = cloud_hidden(q, cloud_weather_at(q, own, land.r, pixel), pixel);
	// The lower the sun, the more of what is between them clouds hide too.
	share = 1.0 - pow(1.0 - share, min(0.7 + 0.3 / max(dot(above, cloud_sun), 0.05), 2.0));
	share *= 1.0 - smoothstep(cloud_base, middle, height - land.g); // less in them
	vec2 at_rain = vec2(dot(q, cloud_rain_right), dot(q, cloud_rain_ahead)) / CLOUD_RAIN_FAR;
	float near = cloud_rain_shown * (1.0 - smoothstep(0.75, 1.0, max(abs(at_rain.x), abs(at_rain.y))));
	return share * mix(CLOUD_DARK, CLOUD_DARK_RAIN, near * texture(cloud_rain_map, at_rain * 0.5 + 0.5).r);
}

// The sky's colour (linear) as wet things send it back: mostly clouds'.
vec3 cloud_grey(vec3 sky) {
	return mix(vec3(dot(sky, vec3(0.2126, 0.7152, 0.0722))), sky, 0.25);
}

// How wet the rain has left the ground or what stands on it, 0 to 1.
float cloud_wet(vec3 p) {
	if (cloud_shadows == 0.0 || cloud_rain_shown == 0.0) {
		return 0.0;
	}
	vec3 own = cloud_to_own * normalize(p + cloud_up * (cloud_altitude + cloud_radius));
	vec2 at = vec2(dot(own, cloud_wet_right), dot(own, cloud_wet_ahead)) * (cloud_radius / CLOUD_WET_FAR);
	float near = 1.0 - smoothstep(0.75, 1.0, max(abs(at.x), abs(at.y)));
	return near <= 0.0 ? 0.0 : cloud_rain_shown * near * textureLod(cloud_wet_map, at * 0.5 + 0.5, 0.0).r;
}

// How much of its light what is at a point keeps in their shadow; `facing`: how
// much its surface faces the sun, -1 to 1. What the sun does not reach has none.
// Above 1 where there is less cloud than over the ship, whose shade everything
// is in already.
float cloud_kept(vec3 p, float pixel, float facing) {
	facing *= cloud_sunlit;
	if (cloud_shadows == 0.0 || facing <= 0.0) {
		return 1.0;
	}
	float kept = 1.0 - cloud_shadows * cloud_shadow(p, pixel);
	return (facing * kept + CLOUD_AMBIENT) / (facing * (1.0 - cloud_dimmed) + CLOUD_AMBIENT);
}
