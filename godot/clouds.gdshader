// Clouds with thickness round a planet (clouds.gd). No game rules here.
//
// Drawn over the whole screen: each pixel walks along its line of sight through
// the layer the clouds are in, adding up how much cloud it crosses ("ray
// marching"), and stops at whatever is drawn there already, or once it can see
// no farther. One way from every height, so nothing changes on the way up.
//
// Where there are clouds is in cloud_cover.gdshaderinc, for their shadows too.
// Lengths are in metres, from the ship.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

const int STEPS = 96; // few lines of sight need so many: level ones, in the layer
const float FIRST_STEP = 90.0; // m, and longer farther off:
const float STEP_SHARE = 0.016;
const float LONGEST_SKIP = 5.0; // steps at once, well clear of any cloud
const float THICK = 0.016;     // of the light behind it a full cloud stops, each m
// Seen from so far that a pixel is this wide (m), they are no longer walked
// through but drawn flat: from the first on, and wholly from the second.
const float FLAT_FROM = 700.0;
const float FLAT_FULL = 1800.0;
// Rain is drawn as curtains from the clouds' base to the ground.
const int RAIN_STEPS = 8;
const int RAIN_READS = 5; // of the rain's map, each step
const float RAIN_THICK = 0.0004; // of the light behind it the hardest stops, each m
const vec3 RAIN = vec3(0.105, 0.155, 0.205);
const vec3 SNOW = vec3(0.36, 0.41, 0.47);
const float RAIN_DARK = 0.72;   // of its light a rain cloud loses, low down
const vec3 LIT = vec3(1.0, 0.99, 0.96);
const vec3 SHADED = vec3(0.53, 0.60, 0.72);

#include "res://cloud_cover.gdshaderinc"

uniform sampler2D depths : hint_depth_texture, filter_nearest, repeat_disable;
uniform float highest;      // m, the land's broad height at most
uniform float steepest;     // m a metre, how fast that changes at most
uniform vec3 at_edge[2];
uniform vec3 rain_slant;      // how far its cloud has gone on, for each m it has fallen, near the ship
uniform int rain_wind;        // whose clouds there are more of there
uniform float rain_snow;       // 0 to 1, how much of it is snow, whiter
uniform vec3 sky : source_color;
uniform float air;          // 0 to 1, how much of it is between, for the haze
uniform float night;        // the light left at night

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

// How far outside the layer a height above the broad land is (m), less than 0 in it.
float outside(float height) {
	return max(cloud_base - height, height - cloud_top);
}

// How much cloud is at a point, `height` above the broad land: above 0 inside
// one, up to 1; below 0, how far from any. Shapes finer than `blur` (m, the
// steps' length) are softened, and than `pixel` (m) left out; `ragged`: 0 leaves
// out the edges, and their cost.
// `thick`: how thick the clouds are round there, whatever the height, for its rain.
float cloud(vec3 p, float height, vec3 weather, float blur, float pixel, float ragged, out float thick) {
	thick = -1.0;
	float h = (height - cloud_base) / (cloud_top - cloud_base);
	if (h <= 0.0 || h >= 1.0) {
		return -0.1;
	}
	float copy = max(clamp(cloud_copy_for(blur, cloud_sizes.y) - 0.6, 0.0, 2.0), cloud_copy_for(pixel, cloud_sizes.y));
	float d = weather.x;
	for (int i = 0; i < 2; i++) {
		if (weather[i + 1] > 0.0) {
			d += weather[i + 1] * (textureLod(cloud_noise, cloud_at_cloud[i] + cloud_to_noise[i] * p / cloud_sizes.y, copy).r - 0.5);
		}
	}
	thick = mix(weather.x, d, CLOUD_RAIN_SINGLE);
	// Flat below, heaped above: less and less of a cloud reaches higher, and
	// none the top.
	d -= 0.30 * (1.0 - smoothstep(0.0, 0.07, h)) + 0.10 * h + 0.55 * h * h * h;
	float fine = ragged * abs(weather.y - weather.z) * (1.0 - smoothstep(cloud_sizes.z * 0.05, cloud_sizes.z * 0.4, blur));
	if (d > -0.12 && fine > 0.0) {
		// The stronger wind's only, and none just where they meet, for no seam.
		int i = weather.y >= weather.z ? 0 : 1;
		d -= (textureLod(cloud_noise, at_edge[i] + cloud_to_noise[i] * p / cloud_sizes.z, cloud_copy_for(blur, cloud_sizes.z)).r - 0.5) * 0.28 * fine;
	}
	return min(d * 7.0, 1.0);
}

// As the sky darkens (main.gd), which is worked out in sRGB.
float daylight(vec3 above) {
	return pow(clamp(dot(above, cloud_sun) * 4.0 + 0.5, night, 1.0), 2.2);
}

// A cloud's colour through the air before it: `t` m of it from inside, and from
// space more towards the planet's edge. `rise`: how steeply the line goes there.
vec3 through_air(vec3 color, float day, float t, float rise) {
	float haze = mix(1.0 - exp(-0.05 / max(abs(rise), 0.02)), 1.0 - exp(-t / 100000.0), air);
	return mix(color, sky * day, haze);
}

// The rain under the clouds along a line of sight, from `from` to `to` m: its
// colour, and how much it hides of what is behind it. Steps get longer farther
// off.
vec4 rain(vec3 eye, vec3 way, float from, float to, float wide) {
	vec4 sum = vec4(0.0);
	float left = 1.0;
	float before = from;
	// Not a whole number, or where it changes would show as a line on the ground.
	float steps = clamp((to - from) / 1500.0 + 1.0, 2.0, float(RAIN_STEPS));
	vec2 on_map = vec2(dot(way, cloud_rain_right), dot(way, cloud_rain_ahead)) / CLOUD_RAIN_FAR * 0.5;
	for (int i = 0; steps > float(i); i++) {
		float share = min(float(i + 1) / steps, 1.0);
		float next = mix(from, to, share * sqrt(share));
		float t = 0.5 * (before + next);
		vec3 p = eye + way * t;
		vec3 above = normalize(p + cloud_up * (cloud_altitude + cloud_radius));
		float height = cloud_height_of(p) - textureLod(cloud_land, cloud_to_own * above, 0.0).g;
		// Up to where it falls from.
		float fell = cloud_base + CLOUD_RAIN_FROM * (cloud_top - cloud_base) - height;
		vec3 source = p + (above + rain_slant) * fell;
		vec2 at = vec2(dot(source, cloud_rain_right), dot(source, cloud_rain_ahead)) / CLOUD_RAIN_FAR * 0.5 + 0.5;
		// All along the step, not just at its middle: showers are shorter than the
		// long ones, and would come and go as the ship moves.
		float hard = 0.0;
		for (int k = 0; k < RAIN_READS; k++) {
			hard += texture(cloud_rain_map, at + on_map * ((float(k) + 0.5) / float(RAIN_READS) - 0.5) * (next - before)).r;
		}
		hard *= 1.0 / float(RAIN_READS) * (1.0 - smoothstep(cloud_base, cloud_base + 200.0, height))
				* (1.0 - smoothstep(0.75, 1.0, t / CLOUD_RAIN_FAR));
		if (hard > 0.01) {
			// In streaks, all the way down.
			float pixel = max(t * wide, 0.25 * (next - before));
			float streak = textureLod(cloud_noise, at_edge[rain_wind] + cloud_to_noise[rain_wind] * source / cloud_sizes.z, cloud_copy_for(pixel, cloud_sizes.z)).r;
			hard *= clamp(1.0 + (streak - 0.5) * 5.0, 0.1, 2.5);
			float kept = exp(-hard * (next - before) * RAIN_THICK);
			float day = daylight(above);
			sum.rgb += through_air(mix(RAIN, SNOW, rain_snow) * day, day, t, dot(way, above)) * left * (1.0 - kept);
			left *= kept;
		}
		before = next;
	}
	sum.a = 1.0 - left;
	return sum;
}

void fragment() {
	vec4 ahead = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 way = normalize((INV_VIEW_MATRIX * vec4(ahead.xyz / ahead.w, 0.0)).xyz);
	vec3 eye = CAMERA_POSITION_WORLD;
	float eye_height = cloud_height_of(eye);

	float depth = texture(depths, SCREEN_UV).r;
	// At most as far as the layer's top shows over the horizon.
	float high = max(eye_height, 0.0);
	float ceiling = cloud_top + highest;
	float limit = sqrt(high * (2.0 * cloud_radius + high)) + sqrt(ceiling * (2.0 * cloud_radius + ceiling));
	if (depth > 0.0) {
		vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
		limit = min(limit, length(seen.xyz / seen.w) / cloud_drawn);
	}

	// The part of the line that can be in the layer, which rises and falls with
	// the land, from `base` over the sea to `top` over the highest. From under it
	// or in it, up to where it leaves the top; seen from above it, down to its
	// bottom.
	vec2 outer = cloud_crossings(eye, eye_height, way, ceiling);
	vec2 inner = cloud_crossings(eye, eye_height, way, cloud_base);
	bool under = inner.x <= inner.y;
	float from = max(outer.x, 0.0);
	float to = outer.y;
	vec2 gap = vec2(-1.0, -2.0); // the part that is under it, on the way, or none
	bool lands = false; // it ends on the ground
	if (under && inner.x > 0.0) {
		// Down through its bottom: to the ground, or over it, and up into the
		// layer again past the horizon.
		vec2 ground = cloud_crossings(eye, eye_height, way, 0.0);
		if (ground.x <= ground.y) {
			to = inner.x;
			lands = true;
		} else {
			gap = inner;
		}
	} else if (under && inner.y > 0.0) {
		from = inner.y; // from below it
	}
	float wide = cloud_pixel(PROJECTION_MATRIX, VIEWPORT_SIZE);

	// What of it is under the clouds' base, over the land's broad height: before
	// them if the eye is there too, else behind.
	vec2 raining = vec2(0.0); // from and to, m: none if the same
	bool rain_first = false;
	{
		vec3 own = cloud_to_own * normalize(eye + cloud_up * (cloud_altitude + cloud_radius));
		float land = textureLod(cloud_land, own, 0.0).g;
		vec2 at = cloud_crossings(eye, eye_height, way, cloud_base + 200.0 + land);
		rain_first = eye_height < cloud_base + land; // higher, the eye may be in a cloud
		float start = max(at.x, 0.0);
		if (at.x <= at.y && at.y > 0.0 && start < CLOUD_RAIN_FAR) {
			float end = min(min(at.y, limit), CLOUD_RAIN_FAR);
			vec2 ground = cloud_crossings(eye, eye_height, way, 0.0);
			if (ground.x <= ground.y && ground.x > 0.0) {
				end = min(end, ground.x);
			}
			raining = vec2(start, max(start, end));
		}
	}

	// From far above, the steps must still be short beside the layer.
	float longest = (to - from - max(gap.y - gap.x, 0.0)) / 12.0 * (cloud_top - cloud_base) / (ceiling - cloud_base);
	to = min(to, limit);
	bool any = outer.x <= outer.y && to > from; // clouds, on the way
	if (!any && raining.x == raining.y) {
		discard;
	}
	int steps = any ? STEPS : 0;
	float left = 1.0;
	vec3 light = vec3(0.0);
	vec3 color = vec3(0.0);
	float t = from;

	// From far away, flat: where the line comes down into the thick of them.
	// Not from under or in the layer, however few the pixels.
	float flat_share = outer.x > 0.0 ? smoothstep(FLAT_FROM, FLAT_FULL, from * wide) : 0.0;
	vec4 far_off = vec4(0.0);
	if (any && flat_share > 0.0) {
		float middle = cloud_base + 0.25 * (cloud_top - cloud_base);
		vec2 at = cloud_crossings(eye, eye_height, way, middle);
		// Over highlands at the planet's edge the line can miss it over the sea:
		// the land is then the one it passes nearest.
		float near_land = at.x <= at.y ? at.x : max(-(dot(eye, way) + dot(cloud_up, way) * (cloud_altitude + cloud_radius)), 0.0);
		vec3 own = cloud_to_own * normalize(eye + way * near_land + cloud_up * (cloud_altitude + cloud_radius));
		at = cloud_crossings(eye, eye_height, way, middle + textureLod(cloud_land, own, 0.0).g);
		if (at.x <= at.y && at.x < limit) {
			vec3 p = eye + way * at.x;
			vec3 above = normalize(p + cloud_up * (cloud_altitude + cloud_radius));
			float rise = dot(way, above);
			own = cloud_to_own * above;
			float pixel = at.x * wide;
			vec3 weather = cloud_weather_at(p, own, textureLod(cloud_land, own, 0.0).r, pixel);
			float share = cloud_hidden(p, weather, pixel);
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
	float thick = -1.0;
	float unused;
	float gone = 1.0; // m outside the layer, the last time it was; less than 0 since
	for (int i = 0; i < steps && flat_share < 1.0; i++) {
		vec3 p = eye + way * t;
		vec3 above = normalize(p + cloud_up * (cloud_altitude + cloud_radius));
		vec3 own = cloud_to_own * above;
		vec2 here = textureLod(cloud_land, own, 0.0).rg;
		float height = cloud_height_of(p) - here.y;
		float out_by = outside(height);
		float pixel = t * wide;
		float blur = max(long_step, pixel);
		vec3 weather = vec3(0.0);
		float d = -0.1;
		if (out_by <= 0.0) {
			if (gone <= 0.0 || i == 0) {
				weather = cloud_weather_at(p, own, here.x, pixel);
				d = cloud(p, height, weather, blur, pixel, 1.0, thick);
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
			weather = cloud_weather_at(p, own, here.x, pixel); // to light the last of a cloud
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
				vec3 near = p + cloud_sun * 150.0;
				vec3 far = p + cloud_sun * 550.0;
				float shade = max(cloud(near, cloud_height_of(near) - here.y, weather, blur, pixel, 1.0, unused), 0.0)
						+ 1.6 * max(cloud(far, cloud_height_of(far) - here.y, weather, max(blur, 250.0), pixel, 0.0, unused), 0.0);
				color = mix(SHADED, LIT, exp(-shade * 0.8)) * day;
				// Rain clouds are dark, but for their tops.
				float low = 1.0 - smoothstep(0.25, 0.8, (height - cloud_base) / (cloud_top - cloud_base));
				if (low > 0.0 && thick > CLOUD_RAINS_AT - 0.12) {
					color *= 1.0 - RAIN_DARK * low * cloud_rain_of(thick);
				}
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
			if (height > cloud_top ? rise > steepest : rise < -steepest && lands) {
				break; // above it, or under it, for good
			}
			gone = out_by;
			float slope = abs(rise) + steepest;
			step_taken = 2.0 * out_by / (slope + sqrt(slope * slope + 2.0 * out_by / cloud_radius)) + min(20.0 + t * 0.002, longest);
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
	vec4 clouds = vec4(mix(near_by.rgb * near_by.a, far_off.rgb * far_off.a, flat_share), mix(near_by.a, far_off.a, flat_share));
	// Not what they hide.
	vec4 falling = raining.x < raining.y && (rain_first || clouds.a < 0.97) ? rain(eye, way, raining.x, raining.y, wide) : vec4(0.0);
	vec4 all = rain_first ? falling + clouds * (1.0 - falling.a) : clouds + falling * (1.0 - clouds.a);
	ALPHA = all.a;
	ALBEDO = all.rgb / max(all.a, 0.0001);
}
