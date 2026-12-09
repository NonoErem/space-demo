# What others see of the player: the gun and the clothes. Characters and
# factions react to it (relations.gd) and conversations can ask about it
# (dialogue.gd). Seen as tags, such as "armed".
extends RefCounted

enum Weapon { NONE, HOLSTERED, DRAWN }

const WEAPON_NAMES: Array[String] = ["none", "holstered", "drawn"]  # as conversations name them
const ARMED := "armed"          # a gun is seen, holstered or drawn
const GUN_DRAWN := "gun_drawn"  # and it is in hand
# What clothes can say (wardrobe.gd).
const OUTFIT_TAGS: Array[String] = ["armour", "plain", "wealthy"]
# Every tag there is, so that data naming another can be refused. Keep it in
# step with OUTFIT_TAGS.
const TAGS: Array[String] = [ARMED, GUN_DRAWN, "armour", "plain", "wealthy"]

var weapon := Weapon.NONE  # NONE: not carried, left aboard
var outfit := ""        # the outfit's id in the wardrobe; "" for none
var outfit_name := ""
var outfit_tags: Array[String] = []  # what the clothes say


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


func carries_gun() -> bool:
	return weapon != Weapon.NONE


# Takes the gun along, holstered, or leaves it aboard.
func carry(yes: bool) -> void:
	weapon = Weapon.HOLSTERED if yes else Weapon.NONE


# Puts a drawn gun back in its holster. Returns whether it was drawn.
func holster() -> bool:
	if weapon != Weapon.DRAWN:
		return false
	weapon = Weapon.HOLSTERED
	return true


# One line for the readouts: "Gun holstered, flight suit".
func text() -> String:
	var gun := "Unarmed"
	match weapon:
		Weapon.HOLSTERED:
			gun = "Gun holstered"
		Weapon.DRAWN:
			gun = "Gun drawn"
	return gun if outfit_name == "" else "%s, %s" % [gun, outfit_name.to_lower()]
