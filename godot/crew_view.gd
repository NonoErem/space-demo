# The crew standing aboard, drawn as the village's residents are, in the cabin's
# frame. It also says who the player can talk to. No game rules here.
extends Node3D

const Resident := preload("res://core/resident.gd")
const VillageView := preload("res://village_view.gd")

var _members: Array[Resident] = []
var _feet := PackedVector3Array()


# Puts each member on one of the spots (ShipLayout.standing_spots()), in order.
# Those beyond the last spot are not shown.
func show_crew(members: Array[Resident], spots: Array[Vector3]) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_members = members.slice(0, spots.size())
	_feet.clear()
	for i in _members.size():
		_feet.append(spots[i])
		VillageView.add_person(self, spots[i])


# Who the player, with their feet there in the cabin's frame, can talk to, or null.
func member_to_talk_to(from: Vector3, on_floor: bool, hands_empty: bool) -> Resident:
	var i := Resident.within_reach(from, _feet, on_floor, hands_empty)
	return null if i < 0 else _members[i]
