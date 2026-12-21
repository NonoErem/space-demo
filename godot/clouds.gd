# The clouds of the planet the ship is near, drawn by clouds.gdshader over the
# whole screen. No game rules here.
#
# They are one repeating block of noise, read at three sizes: which parts of the
# sky are cloudier, the clouds, and their ragged edges. It is turned well off
# the planet's axes, so that the ground never cuts it along a side: it would
# show as the same clouds again and again.
extends MeshInstance3D

const Planet := preload("res://core/planet.gd")
const CloudShader := preload("res://clouds.gdshader")

const CELLS := 96  # across the noise, as in the shader
const SIZES := Vector3(97000.0, 11300.0, 2100.0)  # m: weather, clouds, their edges
const TURN := Vector3(0.61, 1.13, 0.37)  # rad
const EVERYWHERE := AABB(Vector3.ONE * -1e7, Vector3.ONE * 2e7)
const DRAWN_AFTER := -1  # the stars and the air's haze, before all else one sees through

var _look := ShaderMaterial.new()
var _to_noise := Basis.from_euler(TURN)

static var _noise: ImageTexture3D  # made once


func _init() -> void:
	var quad := QuadMesh.new()  # the shader spreads it over the screen
	mesh = quad
	custom_aabb = EVERYWHERE
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_look.shader = CloudShader
	_look.render_priority = DRAWN_AFTER
	_look.set_shader_parameter("noise", noise())
	_look.set_shader_parameter("sizes", SIZES)
	material_override = _look
	visible = false


# Call every frame with the planet nearest the ship (or null) and its clouds
# ("clouds" of its world in data/biomes.json, or empty), the ship's position, the
# scale the planet is drawn at, how the world is turned in the scene, the sun's
# way in the scene, and the sky's colour by day and what is left of it at night.
func update(planet: Planet, clouds: Dictionary, x: float, y: float, z: float, drawn: float,
		world: Basis, sun: Vector3, sky: Color, night: float) -> void:
	visible = planet != null and not clouds.is_empty() and planet.atmosphere_height > 0.0
	if not visible:
		return
	var altitude := planet.altitude(x, y, z)
	var up := Vector3(x - planet.x, y - planet.y, z - planet.z).normalized()
	var own := planet.turned(x - planet.x, y - planet.y, z - planet.z, -planet.spin_angle)
	var spin := Basis(Vector3(planet.axis_x, planet.axis_y, planet.axis_z).normalized(), planet.spin_angle) \
			if planet.spin_rate != 0.0 else Basis.IDENTITY
	_look.set_shader_parameter("up", world * up)
	_look.set_shader_parameter("altitude", altitude)
	_look.set_shader_parameter("radius", planet.radius)
	_look.set_shader_parameter("base", clouds["base"])
	_look.set_shader_parameter("top", clouds["top"])
	_look.set_shader_parameter("cover", clouds["cover"])
	_look.set_shader_parameter("drawn", drawn)
	_look.set_shader_parameter("to_noise", _to_noise * (world * spin).inverse())
	for i in 3:
		var at := _place(own, SIZES[i])
		_look.set_shader_parameter(["at_weather", "at_cloud", "at_edge"][i], Vector3(at[0], at[1], at[2]))
	_look.set_shader_parameter("sun", sun)
	_look.set_shader_parameter("sky", sky)
	_look.set_shader_parameter("night", night)
	_look.set_shader_parameter("air", 1.0 - clampf(altitude / planet.atmosphere_height, 0.0, 1.0))


# Where a point of the planet is in the noise, 0 to 1 each way: in double
# precision, or the clouds would jump by half a metre as the ship moves.
func _place(own: PackedFloat64Array, size: float) -> PackedFloat64Array:
	var at := PackedFloat64Array()
	for i in 3:
		at.append(fposmod((_to_noise.x[i] * own[0] + _to_noise.y[i] * own[1] + _to_noise.z[i] * own[2]) / size, 1.0))
	return at


# A block of noise that repeats with no seam, 0 to 1 and 0.5 on average.
static func noise() -> ImageTexture3D:
	if _noise == null:
		var slices := slices_of_noise()
		# Smaller and smaller copies, for what is far away.
		var all: Array[Image] = slices.duplicate()
		while slices.size() > 1:
			slices = _halved(slices)
			all.append_array(slices)
		_noise = ImageTexture3D.new()
		_noise.create(Image.FORMAT_L8, CELLS, CELLS, CELLS, true, all)
	return _noise


static func slices_of_noise() -> Array[Image]:
	var source := FastNoiseLite.new()
	source.noise_type = FastNoiseLite.TYPE_PERLIN
	source.frequency = 0.05
	source.fractal_octaves = 4
	var slices := source.get_seamless_image_3d(CELLS, CELLS, CELLS)
	for slice in slices:
		slice.convert(Image.FORMAT_L8)
	return slices


# A block half as wide each way, each point the average of eight.
static func _halved(slices: Array[Image]) -> Array[Image]:
	var out: Array[Image] = []
	var wide := maxi(slices[0].get_width() / 2, 1)
	for k in slices.size() / 2:
		var a := slices[2 * k].duplicate() as Image
		var b := slices[2 * k + 1].duplicate() as Image
		a.resize(wide, wide, Image.INTERPOLATE_BILINEAR)
		b.resize(wide, wide, Image.INTERPOLATE_BILINEAR)
		var one := a.get_data()
		var two := b.get_data()
		for i in one.size():
			one[i] = (one[i] + two[i] + 1) / 2
		out.append(Image.create_from_data(wide, wide, false, Image.FORMAT_L8, one))
	return out
