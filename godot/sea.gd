# The sea's waves, for water.gdshaderinc: which ones there are, and where each
# is now. No game rules here.
#
# Waves are sums of plane waves in the planet's own coordinates, their ways
# spread evenly all round: whichever way the ground faces, most run along it,
# so that the same few numbers serve a whole planet, with no seam. Longer ones
# are faster, as on deep water.
extends RefCounted

const WAVES := 12  # as in water.gdshaderinc
const LENGTHS: Array[float] = [71.0, 53.0, 37.0, 27.0, 19.0, 14.3, 10.1, 7.3, 5.3, 3.7, 2.6, 1.8]  # m
const SLOPE: Array[float] = [0.05, 0.05, 0.05, 0.07]  # each three's steepest
const GRAVITY := 9.8
const GOLDEN := 2.39996  # rad: turns by it never line up
const RUN := 0.12  # lines of surf a second

var time := 0.0
var waves := PackedVector4Array()


func _init() -> void:
	for i in WAVES:
		# Evenly over half a sphere (a wave's opposite runs along the same
		# line), in an order that keeps lengths alike far apart.
		var up := (float((i * 5) % WAVES) + 0.5) / WAVES
		var round := GOLDEN * i
		var way := Vector3(cos(round) * sqrt(1.0 - up * up), up, sin(round) * sqrt(1.0 - up * up)) * (TAU / LENGTHS[i])
		waves.append(Vector4(way.x, way.y, way.z, SLOPE[i / 3]))


# Where the waves are at a point in the planet's own coordinates (m), given to
# a material whose mesh is anchored there.
func show(look: ShaderMaterial, x: float, y: float, z: float) -> void:
	look.set_shader_parameter("water_wave", waves)
	look.set_shader_parameter("water_phase", phases(x, y, z))
	look.set_shader_parameter("water_run", fposmod(time * RUN, 1.0))
	look.set_shader_parameter("water_waves", 1.0)


func phases(x: float, y: float, z: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for wave in waves:
		# The vectors as the shader has them, in single precision, so that
		# waves stay where they are when the anchor moves.
		var many := sqrt(float(wave.x) * wave.x + float(wave.y) * wave.y + float(wave.z) * wave.z)
		out.append(fposmod(wave.x * x + wave.y * y + wave.z * z - sqrt(GRAVITY * many) * time, TAU))
	return out
