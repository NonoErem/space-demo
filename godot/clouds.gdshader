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

const int STEPS = 72; // few lines of sight need so many: level ones, in the layer
const float FIRST_STEP = 90.0; // m, and longer farther off:
const float STEP_SHARE = 0.016;
const float LONGEST_SKIP = 5.0; // steps at once, well clear of any cloud
const float THICK = 0.016;     // of the light behind it a full cloud stops, each m
const vec3 LIT = vec3(1.0, 0.99, 0.96);
const vec3 SHADED = vec3(0.53, 0.60, 0.72);

uniform sampler2D depths : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler3D noise : filter_linear_mipmap, repeat_enable;

uniform vec3 up;            // from the planet's centre to the ship, in the scene
uniform float altitude;     // m, the ship's
uniform float radius;       // m, the planet's
uniform float base;         // m, the layer's lowest and highest
uniform float top;
uniform float cover;        // 0 to 1, how much of the sky
uniform float drawn = 1.0;  // the scale the planet is drawn at (view_math.gd)
uniform mat3 to_noise;      // from the scene to the noise's own directions
uniform vec3 at_weather;    // where the ship is in each size of noise (0 to 1)
uniform vec3 at_cloud;
uniform vec3 at_edge;
uniform vec3 sizes;         // m, of each: weather, clouds, their edges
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

// How cloudy that part of the sky is, about 0.
float weather_at(vec3 p, float pixel) {
	return (textureLod(noise, at_weather + to_noise * p / sizes.x, copy_for(pixel, sizes.x)).r - 0.5) * 0.7
			+ (cover - 0.5) * 0.7;
}

// How much cloud is at a point: above 0 inside one, up to 1; below 0, how far
// from any. Shapes finer than `blur` (m, the steps' length) are softened, and
// than `pixel` (m) left out; `ragged`: 0 leaves out the edges, and their cost.
float cloud(vec3 p, float height, float weather, float blur, float pixel, float ragged) {
	float h = (height - base) / (top - base);
	if (h <= 0.0 || h >= 1.0) {
		return -0.1;
	}
	vec3 way = to_noise * p;
	float copy = max(clamp(copy_for(blur, sizes.y) - 0.6, 0.0, 2.0), copy_for(pixel, sizes.y));
	float big = textureLod(noise, at_cloud + way / sizes.y, copy).r - 0.5;
	// Flat below, heaped above: less and less of a cloud reaches higher, and
	// none the top.
	float d = big + weather - 0.30 * (1.0 - smoothstep(0.0, 0.07, h)) - 0.10 * h - 0.55 * h * h * h;
	float fine = ragged * (1.0 - smoothstep(sizes.z * 0.05, sizes.z * 0.4, blur));
	if (d > -0.12 && fine > 0.0) {
		d -= (textureLod(noise, at_edge + way / sizes.z, copy_for(blur, sizes.z)).r - 0.5) * 0.28 * fine;
	}
	return min(d * 7.0, 1.0);
}

void fragment() {
	vec4 ahead = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 way = normalize((INV_VIEW_MATRIX * vec4(ahead.xyz / ahead.w, 0.0)).xyz);
	vec3 eye = CAMERA_POSITION_WORLD;
	float eye_height = height_of(eye);

	float depth = texture(depths, SCREEN_UV).r;
	// At most as far as the layer's top shows over the horizon.
	float high = max(eye_height, 0.0);
	float limit = sqrt(high * (2.0 * radius + high)) + sqrt(top * (2.0 * radius + top));
	if (depth > 0.0) {
		vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
		limit = min(limit, length(seen.xyz / seen.w) / drawn);
	}

	// The part of the line that is in the layer. From under it or in it, up to
	// where it leaves the top; seen from above it, down to its bottom.
	vec2 outer = crossings(eye, eye_height, way, top);
	vec2 inner = crossings(eye, eye_height, way, base);
	bool under = inner.x <= inner.y;
	float from = max(outer.x, 0.0);
	float to = outer.y;
	vec2 gap = vec2(-1.0, -2.0); // the part that is under it, on the way, or none
	if (under && inner.x > 0.0) {
		// Down through its bottom: to the ground, or over it, and up into the
		// layer again past the horizon.
		vec2 ground = crossings(eye, eye_height, way, 0.0);
		if (ground.x <= ground.y) {
			to = inner.x;
		} else {
			gap = inner;
		}
	} else if (under && inner.y > 0.0) {
		from = inner.y; // from below it
	}
	// From far above, the steps must still be short beside the layer.
	float longest = (to - from - max(gap.y - gap.x, 0.0)) / 12.0;
	to = min(to, limit);
	if (outer.x > outer.y || to <= from) {
		discard;
	}

	float wide = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); // m a pixel is, each m away
	float left = 1.0;
	vec3 light = vec3(0.0);
	vec3 color = vec3(0.0);
	float t = from;
	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float long_step = min(max(FIRST_STEP, t * STEP_SHARE), longest);
	// Clear at the layer's edges; but the eye may be in a cloud already.
	float before = -0.1;
	if (from == 0.0) {
		before = cloud(eye, eye_height, weather_at(eye, 0.0), long_step, 0.0, 1.0);
	}
	float step_taken = min(long_step * mix(0.1, 0.3, jitter), to - t);
	t += step_taken;
	for (int i = 0; i < STEPS; i++) {
		vec3 p = eye + way * t;
		float pixel = t * wide;
		float weather = weather_at(p, pixel);
		float blur = max(long_step, pixel);
		float d = cloud(p, height_of(p), weather, blur, pixel, 1.0);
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
				vec3 above = normalize(p + up * (altitude + radius));
				// As the sky darkens (main.gd), which is worked out in sRGB.
				float day = pow(clamp(dot(above, sun) * 4.0 + 0.5, night, 1.0), 2.2);
				// How much cloud is towards the sun: near, with its shape, then far.
				vec3 near = p + sun * 150.0;
				vec3 far = p + sun * 550.0;
				float shade = max(cloud(near, height_of(near), weather, blur, pixel, 1.0), 0.0)
						+ 1.6 * max(cloud(far, height_of(far), weather, max(blur, 250.0), pixel, 0.0), 0.0);
				color = mix(SHADED, LIT, exp(-shade * 0.8)) * day;
				color = mix(color, sky * day, air * (1.0 - exp(-t / 100000.0)));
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
		step_taken = min(long_step * clamp(-d * 3.0, 1.0, LONGEST_SKIP), longest);
		step_taken = min(step_taken, to - t); // the last, right up to what is seen
		if (t < gap.x) {
			step_taken = min(step_taken, gap.x - t + 1.0); // to its bottom, just past it
		}
		t += step_taken;
		if (t > gap.x + 1.5 && t < gap.y) {
			// On from where the line comes back into the layer.
			long_step = min(max(FIRST_STEP, gap.y * STEP_SHARE), longest);
			step_taken = min(long_step * mix(0.1, 0.3, jitter), max(to - gap.y, 0.0));
			t = min(gap.y + step_taken, to);
			before = -0.1;
		}
	}
	ALPHA = 1.0 - left;
	ALBEDO = light / max(ALPHA, 0.0001);
}
