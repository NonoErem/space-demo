// How wet the ground is round the ship, seen from above, for the ground's and
// plants' shaders to look up (cloud_wet() in cloud_cover.gdshaderinc). No game
// rules here.
//
// The rain of the last hours, a few minutes in each layer, the oldest first
// (clouds.gd): each lets what is under it dry for that long, then wets it where
// it rained. Its clouds are given as they were then, so nothing is remembered
// from one drawing to the next.
//
// In red how wet, 0 to 1.
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

#include "res://cloud_cover.gdshaderinc"

uniform float soaks; // how many times over the hardest rain soaks it in that long
uniform float dries; // how much of its wetness is left after it
uniform vec3 slant;  // m rain trails behind its cloud, each m it falls, in the scene

void fragment() {
	vec2 way = (UV * 2.0 - 1.0) * CLOUD_WET_FAR;
	vec3 to_centre = cloud_up * (cloud_altitude + cloud_radius);
	vec3 above = normalize(cloud_rain_right * way.x + cloud_rain_ahead * way.y + cloud_up * cloud_radius);
	vec3 own = cloud_to_own * above;
	vec2 here = textureLod(cloud_land, own, 0.0).rg;
	float fall = cloud_base + CLOUD_RAIN_FROM * (cloud_top - cloud_base);
	vec3 p = above * (cloud_radius + here.y + fall) + slant * fall - to_centre;
	float point = 2.0 * CLOUD_WET_FAR * fwidth(UV.x);
	float wets = 1.0 - exp(-soaks * cloud_rain(p, cloud_weather_at(p, own, here.r, point)));
	COLOR = vec4(wets, 0.0, 0.0, 1.0 - dries * (1.0 - wets));
}
