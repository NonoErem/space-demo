# Draws the cannon's shells and target, and enemy ships. Add it under the World node: positions
# are from the ship, along the world's axes. The rules are in core/gunnery.gd.
extends Node3D

const Gunnery := preload("res://core/gunnery.gd")
const Shell := preload("res://core/shell.gd")
const Ship := preload("res://core/ship.gd")
const ViewMath := preload("res://view_math.gd")

# Small things far off are drawn at least this big, in radians seen.
const SHELL_SEEN := 0.0025
const TARGET_SEEN := 0.006
const STREAK := 0.05  # s of flight drawn behind a shell
const ENEMY_SEEN := 0.012
const FLASH_RADIUS := 40.0  # m, at its largest

var _dots: Array[MeshInstance3D] = []
var _streaks := MeshInstance3D.new()
var _target := _ball(Color(0.2, 1.0, 0.4))
var _enemies: Array[Node3D] = []
var _flash := _ball(Color(1.0, 0.55, 0.15))


func _init() -> void:
	_streaks.mesh = ImmediateMesh.new()
	_streaks.material_override = _look(Color(1.0, 0.85, 0.2))
	add_child(_streaks)
	add_child(_target)
	add_child(_flash)
	_flash.visible = false


func show_state(gunnery: Gunnery, ship: Ship) -> void:
	while _dots.size() < gunnery.shells.size():
		var dot := _ball(Color(1.0, 0.85, 0.2))
		_dots.append(dot)
		add_child(dot)
	var lines := _streaks.mesh as ImmediateMesh
	lines.clear_surfaces()
	if not gunnery.shells.is_empty():
		lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in _dots.size():
		_dots[i].visible = i < gunnery.shells.size()
		if not _dots[i].visible:
			continue
		var shell := gunnery.shells[i]
		var ratio := _place(_dots[i], shell, ship, 0.2, SHELL_SEEN)
		var relative := Vector3(shell.vx - ship.vx, shell.vy - ship.vy, shell.vz - ship.vz)
		lines.surface_add_vertex(_dots[i].position)
		# No longer than what it has flown, or it would reach back into the cockpit.
		lines.surface_add_vertex(_dots[i].position - relative * minf(STREAK, shell.age) * ratio)
	if not gunnery.shells.is_empty():
		lines.surface_end()
	_show_enemies(gunnery, ship)
	_flash.visible = gunnery.wreck != null
	if _flash.visible:
		var grown := clampf(gunnery.wreck.age / Gunnery.FLASH, 0.1, 1.0)
		_place(_flash, gunnery.wreck, ship, FLASH_RADIUS * grown, ENEMY_SEEN * grown)
	_target.visible = gunnery.target != null
	if _target.visible:
		_place(_target, gunnery.target, ship, Gunnery.TARGET_RADIUS, TARGET_SEEN)


func _show_enemies(gunnery: Gunnery, ship: Ship) -> void:
	while _enemies.size() < gunnery.enemies.size():
		var model := _enemy_model()
		_enemies.append(model)
		add_child(model)
	for i in _enemies.size():
		_enemies[i].visible = i < gunnery.enemies.size()
		if not _enemies[i].visible:
			continue
		var other := gunnery.enemies[i].ship
		# Subtracted in double precision first.
		var offset := Vector3(other.x - ship.x, other.y - ship.y, other.z - ship.z)
		var distance := offset.length()
		var ratio := 1.0 if distance == 0.0 else ViewMath.drawn_distance(distance) / distance
		var size := maxf(Gunnery.SHIP_RADIUS, distance * ENEMY_SEEN) / Gunnery.SHIP_RADIUS
		_enemies[i].position = offset * ratio
		_enemies[i].basis = Basis(other.orientation) * Basis.from_scale(Vector3.ONE * (size * ratio))


# A placeholder shape, about as big as what can be hit: a hull and wings.
func _enemy_model() -> Node3D:
	var model := Node3D.new()
	for part: Array in [[Vector3(4, 3, 14), Vector3.ZERO, Color(0.8, 0.15, 0.12)],
			[Vector3(16, 0.6, 5), Vector3(0, 0, 3), Color(0.55, 0.1, 0.1)],
			[Vector3(1.5, 1.5, 1.5), Vector3(0, 2, -3), Color(1.0, 0.8, 0.2)]]:
		var box := BoxMesh.new()
		box.size = part[0]
		var mesh := MeshInstance3D.new()
		mesh.mesh = box
		mesh.position = part[1]
		mesh.material_override = _look(part[2])
		model.add_child(mesh)
	return model


# Returns the ratio between where it is drawn and where it is.
func _place(ball: MeshInstance3D, thing: Shell, ship: Ship, radius: float, seen: float) -> float:
	# Subtracted in double precision first.
	var offset := Vector3(thing.x - ship.x, thing.y - ship.y, thing.z - ship.z)
	var distance := offset.length()
	var ratio := 1.0 if distance == 0.0 else ViewMath.drawn_distance(distance) / distance
	ball.position = offset * ratio
	ball.scale = Vector3.ONE * (maxf(radius, distance * seen) * ratio)
	return ratio


# A ball of radius 1, unlit.
func _ball(color: Color) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	var mesh := MeshInstance3D.new()
	mesh.mesh = sphere
	mesh.material_override = _look(color)
	return mesh


func _look(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material
