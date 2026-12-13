// A planet's ground coloured by biome, worked out for each pixel
// (biome.gdshaderinc). The vertex colours lighten or darken it in patches,
// stored at half their light (biome_look.gd), as a mesh keeps colours from 0
// to 1 only.
shader_type spatial;
render_mode cull_back;

#include "res://biome.gdshaderinc"

varying vec3 own;

void vertex() {
	own = biome_own(VERTEX);
}

void fragment() {
	ALBEDO = biome_color(own, biome_detail(own)) * COLOR.rgb * 2.0;
	ROUGHNESS = 1.0;
}
