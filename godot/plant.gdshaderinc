// Plants and rocks near the ship (plant_looks.gd), as a StandardMaterial3D
// draws them (its light is diffuse_burley, not shaders' usual one), but in the
// clouds' shadow. A copy's colour multiplies the model's.
#include "res://cloud_cover.gdshaderinc"

uniform vec3 color : source_color = vec3(1.0);
uniform float roughness = 1.0;

void vertex() {
	// From sRGB, as copies' colours are stored, to linear, as light is worked out.
	COLOR.rgb = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
}

void fragment() {
	vec3 scene = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wet = cloud_wet(scene) * (1.0 - cloud_snowing);
	float kept = cloud_kept(scene,
			length(VERTEX) * cloud_pixel(PROJECTION_MATRIX, VIEWPORT_SIZE), dot(NORMAL, mat3(VIEW_MATRIX) * cloud_sun));
	ALBEDO = color * COLOR.rgb * kept * mix(1.0, CLOUD_WET_LEAVES, wet);
	ROUGHNESS = roughness * mix(1.0, 0.7, wet);
	SPECULAR = 0.5 * kept * sqrt(1.0 - cloud_dimmed);
}
