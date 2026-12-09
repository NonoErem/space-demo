# The crew aboard, drawn as the village's residents are, in the cabin's frame:
# seated at their posts, or standing by. It also says who the player can talk
# to. No game rules here.
extends Node3D

const Resident := preload("res://core/resident.gd")
const VillageView := preload("res://village_view.gd")

const SEAT_HEIGHT := 0.45  # m, as ShipLayout.SEAT_SIZE.y
const SEATED_BODY := 0.9   # m: the body is shorter, sitting
const LEAN_BACK := 0.15    # m behind the seat's middle

var _members: Array[Resident] = []
var _feet := PackedVector3Array()


# Puts those standing on the spots (ShipLayout.standing_spots()), in order; those
# beyond the last spot are not shown. Those seated sit on the seats given, each
# with the way it faces.
func show_crew(standing: Array[Resident], spots: Array[Vector3], seated: Array[Resident] = [],
		seats: Array[Vector3] = [], facing: Array[Vector3] = []) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_members.clear()
	_feet.clear()
	for i in mini(standing.size(), spots.size()):
		_members.append(standing[i])
		_feet.append(spots[i])
		VillageView.add_person(self, spots[i], VillageView.coat_of(standing[i]))
	for i in mini(seated.size(), mini(seats.size(), facing.size())):
		_members.append(seated[i])
		_feet.append(seats[i])
		_add_seated(seats[i] - facing[i] * LEAN_BACK, VillageView.coat_of(seated[i]))


# Who the player, with their feet there in the cabin's frame, can talk to, or null.
func member_to_talk_to(from: Vector3, on_floor: bool, hands_empty: bool) -> Resident:
	var i := Resident.within_reach(from, _feet, on_floor, hands_empty)
	return null if i < 0 else _members[i]


# Someone sitting on a seat whose floor is there: a shorter body on the seat.
func _add_seated(under: Vector3, coat: Color) -> void:
	var torso := CapsuleMesh.new()
	torso.radius = VillageView.BODY_RADIUS
	torso.height = SEATED_BODY
	var head := SphereMesh.new()
	head.radius = VillageView.HEAD_RADIUS
	head.height = VillageView.HEAD_RADIUS * 2.0
	VillageView.add_mesh(self, torso, coat, under + Vector3.UP * (SEAT_HEIGHT + SEATED_BODY / 2.0))
	VillageView.add_mesh(self, head, VillageView.SKIN,
			under + Vector3.UP * (SEAT_HEIGHT + SEATED_BODY + VillageView.HEAD_RADIUS))
