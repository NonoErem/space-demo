// How hard it rains round the ship, seen from above, for clouds.gdshader to look
// up: working it out for every pixel of the screen, many times along its line of
// sight, cost ten times as much. No game rules here.
//
// In red how hard, 0 to 1.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

#include "res://cloud_cover.gdshaderinc"

void fragment() {
	vec2 way = (UV * 2.0 - 1.0) * CLOUD_RAIN_FAR;
	vec3 to_centre = cloud_up * (cloud_altitude + cloud_radius);
	vec3 above = normalize(cloud_rain_right * way.x + cloud_rain_ahead * way.y + cloud_up * cloud_radius);
	vec3 own = cloud_to_own * above;
	vec2 here = textureLod(cloud_land, own, 0.0).rg;
	vec3 p = above * (cloud_radius + here.y + cloud_base + CLOUD_RAIN_FROM * (cloud_top - cloud_base)) - to_centre;
	float point = 2.0 * CLOUD_RAIN_FAR * fwidth(UV.x);
	vec3 weather = cloud_weather_at(p, own, here.r, point);
	COLOR = vec4(cloud_rain(p, weather), 0.0, 0.0, 1.0);
}
