// The drops or flakes falling round the camera (rainfall.gd). No game rules here.
//
// They fill a box round it that repeats: one that leaves on a side comes back on
// the other. They stay where they are over the ground as the camera moves, and
// everything is worked out here, for each of them, from its four random numbers.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled, skip_vertex_transform;

const int ROOFS = 48;
const float RAIN_WIDE = 0.006;  // m, a drop's streak
const float SNOW_WIDE = 0.022;  // a flake, larger than most, to be seen
const float SWAY = 0.25;        // m, a flake's to and fro
const float NEAR = 0.4;         // m from the camera, none nearer

uniform vec3 at;        // where the camera is in the box, 0 to 1, in the planet's directions
uniform float across;   // m, the box
uniform mat3 to_scene;  // from the planet's directions
uniform vec3 rain_way;  // which way it falls, unit length, in the scene
uniform vec3 streak;    // how far a drop goes past the camera while seen in one place (m), in the scene
uniform float amount;   // 0 to 1, how many of them
uniform float snow;     // 0 to 1, how many are flakes
uniform vec3 light : source_color;
uniform mat4 to_ship;   // from the scene
uniform vec3 roof_low[ROOFS];  // boxes, in the ship's directions: nothing falls in them or under them
uniform vec3 roof_high[ROOFS];
uniform int roofs;
uniform float time;     // s, for flakes' swaying: stands still with the game

varying float seen;
varying float flake;

bool sheltered(vec3 p) {
	vec3 from = (to_ship * vec4(p, 1.0)).xyz;
	vec3 back = -(mat3(to_ship) * rain_way);
	back = mix(back, vec3(1e-5), lessThan(abs(back), vec3(1e-5)));
	for (int i = 0; i < roofs; i++) {
		vec3 a = (roof_low[i] - from) / back;
		vec3 b = (roof_high[i] - from) / back;
		vec3 first = min(a, b);
		vec3 last = max(a, b);
		float end = min(last.x, min(last.y, last.z));
		if (end > 0.0 && end >= max(first.x, max(first.y, first.z))) {
			return true;
		}
	}
	return false;
}

void vertex() {
	vec4 own = INSTANCE_CUSTOM;
	vec3 from = (fract(own.xyz - at) - 0.5) * across;
	flake = float(fract(own.w * 61.0) < snow);
	vec3 beside = to_scene * from;
	if (flake > 0.5) {
		beside += SWAY * vec3(sin(time * 1.3 + own.x * 40.0), sin(time * 0.9 + own.y * 40.0), sin(time * 1.1 + own.z * 40.0));
	}
	vec3 p = CAMERA_POSITION_WORLD + beside;
	float away = length(beside);
	// Fewer and fewer in lighter rain; softly in at the box's sides.
	seen = float(own.w < amount) * smoothstep(NEAR, 2.0 * NEAR, away) * (1.0 - smoothstep(0.35 * across, 0.5 * across, away));
	if (seen <= 0.0 || sheltered(p)) {
		seen = 0.0;
		VERTEX = vec3(0.0, 0.0, 1e6);  // behind the camera
	} else {
		float wide = mix(RAIN_WIDE, SNOW_WIDE, flake);
		// Never under a pixel wide, or they would flicker: fainter instead.
		float drawn = max(wide, 2.0 * away / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y));
		seen *= wide / drawn;
		vec3 view = normalize(beside);
		vec3 along = streak + rain_way * 1e-4;
		vec3 side = normalize(cross(along, view) + vec3(1e-6, 0.0, 0.0));
		// A drop is as long as it goes, a flake at least as long as it is wide.
		vec3 ahead = normalize(cross(view, side));
		if (dot(ahead, along) < 0.0) {
			ahead = -ahead;
		}
		p += side * VERTEX.x * drawn + (along + ahead * drawn) * VERTEX.y;
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	}
}

void fragment() {
	vec2 from = UV * 2.0 - 1.0;
	float edge = mix(1.0 - from.y * from.y, 1.0 - dot(from, from), flake);
	ALBEDO = light;
	ALPHA = seen * clamp(edge, 0.0, 1.0) * mix(0.5, 0.9, flake);
}
