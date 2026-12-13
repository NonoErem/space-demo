// For tests/biome_shader_test.gd: a whole-planet map, each pixel the number of
// the biome rule its point meets, in red (number / 255).
shader_type canvas_item;

#include "res://biome.gdshaderinc"

uniform float detail = 0.0;

void fragment() {
	float latitude = PI * (0.5 - UV.y);
	float longitude = TAU * UV.x - PI;
	vec3 direction = vec3(cos(latitude) * cos(longitude), cos(latitude) * sin(longitude), sin(latitude));
	int rule = biome_rule(biome_sample(direction, detail));
	COLOR = vec4(float(rule) / 255.0, 0.0, 0.0, 1.0);
}
