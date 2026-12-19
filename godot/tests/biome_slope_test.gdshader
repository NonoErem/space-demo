// For tests/biome_shader_test.gd: the ground's slope by biome.gdshaderinc's
// one pass, at points of the ground, against the CPU's from heights a step
// apart. Pixel i (of a row) is point i: in red, the angle between the two
// normals (degrees / 10); in green, the CPU's normal's tilt (degrees / 90).
shader_type canvas_item;

#include "res://biome.gdshaderinc"

const int MOST_POINTS = 32;
uniform int count = 0;
uniform vec3 points[MOST_POINTS];    // unit directions
uniform vec3 expected[MOST_POINTS];  // the CPU's normals
uniform float detail = 0.0;

void fragment() {
	int i = min(int(UV.x * float(count)), count - 1);
	vec3 u = normalize(points[i]);
	vec2 cover;
	vec3 normal = biome_ground_normal(u, biome_ground_slope(u, biome_unit_height_slope(u, detail, cover)));
	float off = degrees(acos(clamp(dot(normal, expected[i]), -1.0, 1.0)));
	float tilt = degrees(acos(clamp(dot(expected[i], u), -1.0, 1.0)));
	COLOR = vec4(clamp(off / 10.0, 0.0, 1.0), clamp(tilt / 90.0, 0.0, 1.0), 0.0, 1.0);
}
