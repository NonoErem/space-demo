# Which star system the ship is in, and going through portals. TimeWarp.advance()
# calls begin() before each step of the ship and settle() after the planets have
# moved.
extends RefCounted

const StarSystem := preload("res://core/star_system.gd")
const Portal := preload("res://core/portal.gd")
const Ship := preload("res://core/ship.gd")

var systems: Array[StarSystem] = []
var here := 0  # the index of the ship's system
var _before: Array[PackedFloat64Array] = []  # the ship seen from each ring here
var _passed := false


# The ship starts in the first system. Do not give an empty list.
func _init(all: Array[StarSystem], ship: Ship) -> void:
	systems = all
	_enter(0, ship)


func system() -> StarSystem:
	return systems[here]


# Whether the ship went through a portal since the last call.
func take_passed() -> bool:
	var was := _passed
	_passed = false
	return was


func begin(ship: Ship) -> void:
	_before.clear()
	for portal in system().portals:
		_before.append(portal.offset_of(ship.x, ship.y, ship.z))


# Moves the other systems on by dt, then takes the ship through any ring it
# crossed. Returns whether it did: the planets and stations are then others.
func settle(ship: Ship, dt: float) -> bool:
	for i in systems.size():
		if i != here:
			for planet in systems[i].planets:
				planet.advance(dt)
	var portals := system().portals
	for i in mini(portals.size(), _before.size()):
		var portal := portals[i]
		# A docked or landed ship only goes where its station or ground does.
		if ship.docked_at == null and ship.landed_on == null \
				and portal.crossed(_before[i], portal.offset_of(ship.x, ship.y, ship.z)):
			_carry(ship, portal, portal.other as Portal)
			return true
	return false


# Position, velocity and heading stay the same as seen from the rings. The turn
# rates are about the ship's own axes, so they need no change.
func _carry(ship: Ship, from: Portal, to: Portal) -> void:
	var turn := (to.orientation * from.orientation.inverse()).normalized()
	var place := turn * Vector3(ship.x - from.x, ship.y - from.y, ship.z - from.z)
	var speed := turn * Vector3(ship.vx - from.body.vx, ship.vy - from.body.vy, ship.vz - from.body.vz)
	ship.x = to.x + place.x
	ship.y = to.y + place.y
	ship.z = to.z + place.z
	ship.vx = to.body.vx + speed.x
	ship.vy = to.body.vy + speed.y
	ship.vz = to.body.vz + speed.z
	ship.turn_in_world(turn)
	_enter(to.system, ship)
	_passed = true


func _enter(index: int, ship: Ship) -> void:
	here = index
	ship.portals = system().portals
	_before.clear()
