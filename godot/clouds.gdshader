// Clouds with thickness round a planet (clouds.gd). No game rules here.
//
// Drawn over the whole screen: each pixel walks along its line of sight through
// the layer the clouds are in, adding up how much cloud it crosses ("ray
// marching"), and stops at whatever is drawn there already, or once it can see
// no farther. One way from every height, so nothing changes on the way up.
//
// Lengths are in metres, from the ship. A planet's radius is too long for
// single precision to keep small lengths beside it, so heights and distances
// are worked out from the ship's own height, never from the planet's centre.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

const int STEPS = 96; // few lines of sight need so many: level ones, in the layer
const float FIRST_STEP = 90.0; // m, and longer farther off:
const float STEP_SHARE = 0.016;
const float LONGEST_SKIP = 5.0; // steps at once, well clear of any cloud
const float THICK = 0.016;     // of the light behind it a full cloud stops, each m
const float SYSTEMS = 0.3;     // how much more or less cloudy the weather systems make it
// Seen from so far that a pixel is this wide (m), they are no longer walked
// through but drawn flat: from the first on, and wholly from the second.
const float FLAT_FROM = 700.0;
const float FLAT_FULL = 1800.0;
// The weather's noise fades out as a pixel gets this wide (m): it repeats, and
// from far away that shows as a weave.
const float WEAVE_FROM = 2000.0;
const float WEAVE_FULL = 7000.0;
// How much of the noise each smaller copy leaves out (standard deviation).
const float LEFT_OUT[7] = { 0.0, 0.023, 0.045, 0.075, 0.104, 0.119, 0.122 };
const vec3 LIT = vec3(1.0, 0.99, 0.96);
const vec3 SHADED = vec3(0.53, 0.60, 0.72);

uniform sampler2D depths : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler3D noise : filter_linear_mipmap, repeat_enable;

uniform vec3 up;            // from the planet's centre to the ship, in the scene
uniform float altitude;     // m, the ship's
uniform float radius;       // m, the planet's
uniform float base;         // m above the broad height of the land, the layer's lowest and highest
uniform float top;
uniform float highest;      // m, the land's broad height at most
uniform float steepest;     // m a metre, how fast that changes at most
uniform vec2 cover;         // 0 to 1, how much of the sky: over the driest land, the wettest
uniform float drawn = 1.0;  // the scale the planet is drawn at (view_math.gd)
// The clouds twice, each turning with its wind: from the east, from the west.
uniform mat3 to_noise[2];   // from the scene to the noise's own directions
uniform vec3 at_weather[2]; // where the ship is in each size of noise (0 to 1)
uniform vec3 at_cloud[2];
uniform vec3 at_edge[2];
uniform vec3 sizes;         // m, of each: weather, clouds, their edges
uniform mat3 to_own;        // from the scene to the planet's own turning directions
uniform vec3 axis;          // its spin axis, there
// By direction: the climate's moisture (0 to 1), the land's broad height (m).
uniform samplerCube land : filter_linear, repeat_disable;
uniform float known;        // 0 to 1, how much the moisture and the next count: they take a while to make
// By direction, turned back with each wind: how cloudy its weather systems make
// it (cloud_systems.gd), 0.5 for as usual: from the east in red, the west in green.
uniform samplerCube systems : filter_linear_mipmap, repeat_disable;
uniform mat3 to_start[2];   // from the planet's directions to where each wind's clouds started
uniform vec3 sun;           // towards it, in the scene
uniform vec3 sky : source_color;
uniform float air;          // 0 to 1, how much of it is between, for the haze
uniform float night;        // the light left at night

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

float height_of(vec3 p) {
	float centre = altitude + radius;
	return altitude + (2.0 * centre * dot(p, up) + dot(p, p)) / (centre + length(p + up * centre));
}

// How far along a line of sight a height is crossed: twice, or x > y for never.
vec2 crossings(vec3 from, float from_height, vec3 way, float height) {
	float along = dot(from, way) + dot(up, way) * (altitude + radius);
	float power = (from_height - height) * (2.0 * radius + from_height + height);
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
float copy_for(float blur, float size) {
	const float CELLS = 96.0; // across the noise
	return log2(max(blur * CELLS / size, 1.0));
}

// How cloudy that part of the sky is, about 0 (x), and how much of each wind's
// clouds are there (yz). The winds are the climate's (core/biome_map.gd,
// _dryness()), from the east up to 30 degrees from the equator, from the west to
// 60, and from the east again. Where they meet both count, each by the square
// root of its share: the sum of two noises then varies as much as one. `own`:
// the point's direction from the planet's centre, in its own turning directions.
vec3 weather_at(vec3 p, vec3 own, float wetness, float pixel) {
	float across = dot(own, axis);
	float c2 = 1.0 - across * across;
	float east = smoothstep(-0.25, 0.25, (4.0 * c2 - 3.0) * (4.0 * c2 - 1.0));
	vec2 winds = sqrt(vec2(east, 1.0 - east));
	float wet = mix(0.5, wetness, known);
	float share = mix(cover.x, cover.y, wet);
	float sum = (share - 0.5) * 0.7;
	// Less where there are always or never clouds.
	float systems_here = known * SYSTEMS * 4.0 * share * (1.0 - share);
	float copy = copy_for(pixel, sizes.x);
	float even = smoothstep(WEAVE_FROM, WEAVE_FULL, pixel);
	float map_copy = log2(max(pixel * float(textureSize(systems, 0).x) / (1.57 * radius), 1.0));
	for (int i = 0; i < 2; i++) {
		if (winds[i] > 0.0) {
			sum += winds[i] * (1.0 - even) * (textureLod(noise, at_weather[i] + to_noise[i] * p / sizes.x, copy).r - 0.5) * 0.7;
			vec2 both = textureLod(systems, to_start[i] * own, map_copy).rg;
			sum += winds[i] * ((i == 0 ? both.x : both.y) * 2.0 - 1.0) * systems_here;
		}
	}
	return vec3(sum, winds);
}

// How far outside the layer a height above the broad land is (m), less than 0 in it.
float outside(float height) {
	return max(base - height, height - top);
}

// How much cloud is at a point, `height` above the broad land: above 0 inside
// one, up to 1; below 0, how far from any. Shapes finer than `blur` (m, the
// steps' length) are softened, and than `pixel` (m) left out; `ragged`: 0 leaves
// out the edges, and their cost.
float cloud(vec3 p, float height, vec3 weather, float blur, float pixel, float ragged) {
	float h = (height - base) / (top - base);
	if (h <= 0.0 || h >= 1.0) {
		return -0.1;
	}
	float copy = max(clamp(copy_for(blur, sizes.y) - 0.6, 0.0, 2.0), copy_for(pixel, sizes.y));
	float d = weather.x;
	for (int i = 0; i < 2; i++) {
		if (weather[i + 1] > 0.0) {
			d += weather[i + 1] * (textureLod(noise, at_cloud[i] + to_noise[i] * p / sizes.y, copy).r - 0.5);
		}
	}
	// Flat below, heaped above: less and less of a cloud reaches higher, and
	// none the top.
	d -= 0.30 * (1.0 - smoothstep(0.0, 0.07, h)) + 0.10 * h + 0.55 * h * h * h;
	float fine = ragged * abs(weather.y - weather.z) * (1.0 - smoothstep(sizes.z * 0.05, sizes.z * 0.4, blur));
	if (d > -0.12 && fine > 0.0) {
		// The stronger wind's only, and none just where they meet, for no seam.
		int i = weather.y >= weather.z ? 0 : 1;
		d -= (textureLod(noise, at_edge[i] + to_noise[i] * p / sizes.z, copy_for(blur, sizes.z)).r - 0.5) * 0.28 * fine;
	}
	return min(d * 7.0, 1.0);
}

float left_out(float copy) {
	int i = int(min(copy, 5.0));
	return mix(LEFT_OUT[i], LEFT_OUT[i + 1], min(copy - float(i), 1.0));
}

// How much of a wide pixel clouds hide, 0 to 1. The noise too fine for it is
// left out of the sum, so this is how likely that noise is to make a cloud
// there: a grey veil over many small ones, not all or nothing.
float hidden(vec3 p, vec3 weather, float pixel) {
	float copy = copy_for(pixel, sizes.y);
	float d = weather.x - 0.08; // as many as when walked through (measured)
	for (int i = 0; i < 2; i++) {
		if (weather[i + 1] > 0.0) {
			d += weather[i + 1] * (textureLod(noise, at_cloud[i] + to_noise[i] * p / sizes.y, copy).r - 0.5);
		}
	}
	float even = smoothstep(WEAVE_FROM, WEAVE_FULL, pixel);
	float spread = length(vec2(left_out(copy), 0.7 * mix(left_out(copy_for(pixel, sizes.x)), LEFT_OUT[6], even)));
	return 1.0 / (1.0 + exp(-1.7 * d / max(spread, 0.01)));
}

// As the sky darkens (main.gd), which is worked out in sRGB.
float daylight(vec3 above) {
	return pow(clamp(dot(above, sun) * 4.0 + 0.5, night, 1.0), 2.2);
}

// A cloud's colour through the air before it: `t` m of it from inside, and from
// space more towards the planet's edge. `rise`: how steeply the line goes there.
vec3 through_air(vec3 color, float day, float t, float rise) {
	float haze = mix(1.0 - exp(-0.05 / max(abs(rise), 0.02)), 1.0 - exp(-t / 100000.0), air);
	return mix(color, sky * day, haze);
}

void fragment() {
	vec4 ahead = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 way = normalize((INV_VIEW_MATRIX * vec4(ahead.xyz / ahead.w, 0.0)).xyz);
	vec3 eye = CAMERA_POSITION_WORLD;
	float eye_height = height_of(eye);

	float depth = texture(depths, SCREEN_UV).r;
	// At most as far as the layer's top shows over the horizon.
	float high = max(eye_height, 0.0);
	float ceiling = top + highest;
	float limit = sqrt(high * (2.0 * radius + high)) + sqrt(ceiling * (2.0 * radius + ceiling));
	if (depth > 0.0) {
		vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
		limit = min(limit, length(seen.xyz / seen.w) / drawn);
	}

	// The part of the line that can be in the layer, which rises and falls with
	// the land, from `base` over the sea to `top` over the highest. From under it
	// or in it, up to where it leaves the top; seen from above it, down to its
	// bottom.
	vec2 outer = crossings(eye, eye_height, way, ceiling);
	vec2 inner = crossings(eye, eye_height, way, base);
	bool under = inner.x <= inner.y;
	float from = max(outer.x, 0.0);
	float to = outer.y;
	vec2 gap = vec2(-1.0, -2.0); // the part that is under it, on the way, or none
	bool lands = false; // it ends on the ground
	if (under && inner.x > 0.0) {
		// Down through its bottom: to the ground, or over it, and up into the
		// layer again past the horizon.
		vec2 ground = crossings(eye, eye_height, way, 0.0);
		if (ground.x <= ground.y) {
			to = inner.x;
			lands = true;
		} else {
			gap = inner;
		}
	} else if (under && inner.y > 0.0) {
		from = inner.y; // from below it
	}
	// From far above, the steps must still be short beside the layer.
	float longest = (to - from - max(gap.y - gap.x, 0.0)) / 12.0 * (top - base) / (ceiling - base);
	to = min(to, limit);
	if (outer.x > outer.y || to <= from) {
		discard;
	}

	float wide = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); // m a pixel is, each m away
	float left = 1.0;
	vec3 light = vec3(0.0);
	vec3 color = vec3(0.0);
	float t = from;

	// From far away, flat: where the line comes down into the thick of them.
	// Not from under or in the layer, however few the pixels.
	float flat_share = outer.x > 0.0 ? smoothstep(FLAT_FROM, FLAT_FULL, from * wide) : 0.0;
	vec4 far_off = vec4(0.0);
	if (flat_share > 0.0) {
		float middle = base + 0.25 * (top - base);
		vec2 at = crossings(eye, eye_height, way, middle);
		// Over highlands at the planet's edge the line can miss it over the sea:
		// the land is then the one it passes nearest.
		float near_land = at.x <= at.y ? at.x : max(-(dot(eye, way) + dot(up, way) * (altitude + radius)), 0.0);
		vec3 own = to_own * normalize(eye + way * near_land + up * (altitude + radius));
		at = crossings(eye, eye_height, way, middle + textureLod(land, own, 0.0).g);
		if (at.x <= at.y && at.x < limit) {
			vec3 p = eye + way * at.x;
			vec3 above = normalize(p + up * (altitude + radius));
			float rise = dot(way, above);
			own = to_own * above;
			float pixel = at.x * wide;
			vec3 weather = weather_at(p, own, textureLod(land, own, 0.0).r, pixel);
			float share = hidden(p, weather, pixel);
			// Seen slantwise, clouds hide more of what is between them.
			far_off.a = 1.0 - pow(1.0 - share, min(0.7 + 0.3 / max(-rise, 0.05), 2.0));
			float day = daylight(above);
			far_off.rgb = through_air(mix(SHADED, LIT, 0.75 + 0.25 * share) * day, day, at.x, rise);
		}
	}

	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float long_step = min(max(FIRST_STEP, t * STEP_SHARE), longest);
	float before = -0.1;
	float step_taken = 0.0;
	float gone = 1.0; // m outside the layer, the last time it was; less than 0 since
	for (int i = 0; i < STEPS && flat_share < 1.0; i++) {
		vec3 p = eye + way * t;
		vec3 above = normalize(p + up * (altitude + radius));
		vec3 own = to_own * above;
		vec2 here = textureLod(land, own, 0.0).rg;
		float height = height_of(p) - here.y;
		float out_by = outside(height);
		float pixel = t * wide;
		float blur = max(long_step, pixel);
		vec3 weather = vec3(0.0);
		float d = -0.1;
		if (out_by <= 0.0) {
			if (gone <= 0.0 || i == 0) {
				weather = weather_at(p, own, here.x, pixel);
				d = cloud(p, height, weather, blur, pixel, 1.0);
			}
			if (gone > 0.0) {
				// Into the layer: back to its edge, clear of clouds, and a short
				// first step from there, not the same for every pixel. The eye may
				// be in a cloud already.
				before = d;
				t -= step_taken * out_by / (out_by - gone);
				gone = -1.0;
				long_step = min(max(FIRST_STEP, t * STEP_SHARE), longest);
				step_taken = min(long_step * mix(0.1, 0.3, jitter), to - t);
				t += step_taken;
				continue;
			}
		} else if (before > 0.0) {
			weather = weather_at(p, own, here.x, pixel); // to light the last of a cloud
		}
		if (d > 0.0 && before < 0.0) {
			// Into a cloud: back to its side, where the amount crosses 0, to
			// step on from there. From wherever the steps fell instead, they
			// would show as lines across it. A short step first, not to pass
			// through a thin one unseen.
			float back = step_taken * d / (d - before);
			t -= back;
			before = 0.0;
			step_taken = min(min(back, long_step) * 0.5, to - t);
			t += step_taken;
			continue;
		}
		if (d > 0.0 || before > 0.0) {
			// Out of it, only the part of the step that is still inside.
			float part = d >= 0.0 ? 1.0 : before / (before - d);
			float kept = exp(-(max(d, 0.0) + max(before, 0.0)) * 0.5 * part * step_taken * THICK);
			if (left > 0.35) { // deeper, hardly seen: as the last
				float day = daylight(above);
				// How much cloud is towards the sun: near, with its shape, then far.
				vec3 near = p + sun * 150.0;
				vec3 far = p + sun * 550.0;
				float shade = max(cloud(near, height_of(near) - here.y, weather, blur, pixel, 1.0), 0.0)
						+ 1.6 * max(cloud(far, height_of(far) - here.y, weather, max(blur, 250.0), pixel, 0.0), 0.0);
				color = mix(SHADED, LIT, exp(-shade * 0.8)) * day;
				color = through_air(color, day, t, dot(way, above));
			}
			light += color * (1.0 - kept) * left;
			left *= kept;
			if (left < 0.06) {
				light /= 1.0 - left;
				left = 0.0;
				break;
			}
		}
		if (t >= to) {
			break;
		}
		before = d;
		long_step = min(max(FIRST_STEP, t * STEP_SHARE), longest);
		if (out_by > 0.0) {
			// Outside it, as far as it cannot be reached yet, the planet's curve
			// included, and a little more.
			float rise = dot(way, above);
			if (height > top ? rise > steepest : rise < -steepest && lands) {
				break; // above it, or under it, for good
			}
			gone = out_by;
			float slope = abs(rise) + steepest;
			step_taken = 2.0 * out_by / (slope + sqrt(slope * slope + 2.0 * out_by / radius)) + min(20.0 + t * 0.002, longest);
			if (t > gap.x && t < gap.y) {
				step_taken = max(step_taken, gap.y - t);
			}
		} else {
			step_taken = min(long_step * clamp(-d * 3.0, 1.0, LONGEST_SKIP), longest);
		}
		step_taken = min(step_taken, to - t); // the last, right up to what is seen
		t += step_taken;
	}
	vec4 near_by = vec4(light / max(1.0 - left, 0.0001), 1.0 - left);
	ALPHA = mix(near_by.a, far_off.a, flat_share);
	ALBEDO = mix(near_by.rgb * near_by.a, far_off.rgb * far_off.a, flat_share) / max(ALPHA, 0.0001);
}
