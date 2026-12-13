// For tests/biome_shader_test.gd: a sphere placed as biome.gdshader places
// planets (biome_own, biome_detail), each pixel the number of the biome rule
// its point meets, times 16, in red. Unshaded, so only made sRGB on the way out.
shader_type spatial;
render_mode unshaded, cull_back;

#include "res://biome.gdshaderinc"

varying vec3 own;

void vertex() {
	own = biome_own(VERTEX);
}

void fragment() {
	int rule = biome_rule(biome_sample(own, biome_detail(own)));
	ALBEDO = vec3(float(rule) * 16.0 / 255.0, 0.0, 0.0);
}
