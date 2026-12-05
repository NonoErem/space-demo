# The loose objects aboard: a ball and a crate, to see what the cabin feels.
extends "res://hands.gd"

const ShipNode := preload("res://ship_node.gd")
const CabinBody := preload("res://cabin_body.gd")

# Name of the kind, and where it starts: from where the player starts, with y
# the height of its middle off the floor.
const ABOARD := {"ball": Vector3(0.8, 0.12, -1.5), "crate": Vector3(-0.8, 0.26, -1.5)}

var _ship: ShipNode


func _init(ship: ShipNode) -> void:
	super()
	_ship = ship
	for kind in kinds:
		if ABOARD.has(kind.name):
			_add(kind).position = ship.layout.free_spot(ship.layout.start + ABOARD[kind.name],
					kind.size.length() / 2.0)


# Thrown while floating, the player goes the other way.
func throw(character: Character) -> bool:
	if held == null:
		return false
	var kind := held.kind
	var ahead := -character.camera.global_basis.z
	if not super(character):
		return false
	if character.is_floating():
		character.velocity -= ahead * kind.throw_speed() * kind.mass / ObjectKind.PLAYER_MASS
	return true


func _mask() -> int:
	return Character.INSIDE_LAYER | CabinBody.CABIN_LAYER


func _add(kind: ObjectKind) -> LooseBody:
	return _adopt(CabinBody.new(kind, _ship))
