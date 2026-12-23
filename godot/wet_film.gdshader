// The sky in the water on a town's wet streets, roofs and pad, drawn over their
// own materials (village_view.gd), and more of it in puddles. The scene has no
// sky to reflect, only its colour. No game rules here.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform float wet = 0.0;  // 0 to 1
uniform vec3 sky = vec3(0.0);  // its colour, linear
uniform mat4 to_place = mat4(1.0);  // from the scene to the place, for puddles to stay where they are

const float FILM = 0.35;    // how much of what still water would send back, off the puddles
const float PUDDLE = 5.0;   // m, about, from one to the next

float corner(vec2 p) {
	uvec2 n = uvec2(ivec2(p)) * uvec2(1597334677u, 3812015801u);
	return float((n.x ^ n.y) * 1597334677u) / 4294967295.0;
}

float hollows(vec2 p) {
	vec2 cell = floor(p);
	vec2 part = smoothstep(0.0, 1.0, p - cell);
	return mix(mix(corner(cell), corner(cell + vec2(1.0, 0.0)), part.x),
			mix(corner(cell + vec2(0.0, 1.0)), corner(cell + 1.0), part.x), part.y);
}

void fragment() {
	vec3 scene = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 at = (to_place * vec4(scene, 1.0)).xz / PUDDLE;
	float up = dot(mat3(to_place) * (mat3(INV_VIEW_MATRIX) * NORMAL), vec3(0.0, 1.0, 0.0));
	// Too far to see each, only as many as there are.
	float seen = 1.0 - smoothstep(0.15, 0.5, length(fwidth(at)));
	float deep = 0.65 * hollows(at) + 0.35 * hollows(at * 2.7 + 11.0);
	float puddle = mix(0.3, smoothstep(0.6, 0.66, deep), seen) * smoothstep(0.98, 1.0, up) * smoothstep(0.3, 0.9, wet);
	float glance = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float mirror = 0.02 + 0.98 * pow(glance, 5.0);
	ALBEDO = sky * mirror * wet * smoothstep(0.3, 0.9, up) * mix(FILM, 1.0, puddle);
}
