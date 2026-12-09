# What others see of the player: the gun, and later the clothes. Characters and
# factions react to it (relations.gd) and conversations can ask about it
# (dialogue.gd). Seen as tags, such as "armed".
extends RefCounted

enum Weapon { NONE, HOLSTERED, DRAWN }

const WEAPON_NAMES: Array[String] = ["none", "holstered", "drawn"]  # as conversations name them
const ARMED := "armed"          # a gun is seen, holstered or drawn
const GUN_DRAWN := "gun_drawn"  # and it is in hand
# Every tag there is, so that data naming another can be refused.
const TAGS: Array[String] = [ARMED, GUN_DRAWN]

var weapon := Weapon.NONE
var outfit_tags: Array[String] = []  # what the clothes say; none yet


func tags() -> Array[String]:
	var seen: Array[String] = []
	if weapon != Weapon.NONE:
		seen.append(ARMED)
	if weapon == Weapon.DRAWN:
		seen.append(GUN_DRAWN)
	seen.append_array(outfit_tags)
	return seen


func weapon_name() -> String:
	return WEAPON_NAMES[weapon]


# Puts a drawn gun back in its holster. Returns whether it was drawn.
func holster() -> bool:
	if weapon != Weapon.DRAWN:
		return false
	weapon = Weapon.HOLSTERED
	return true


# One line for the readouts.
func text() -> String:
	match weapon:
		Weapon.HOLSTERED:
			return "Gun holstered"
		Weapon.DRAWN:
			return "Gun drawn"
	return "Unarmed"
