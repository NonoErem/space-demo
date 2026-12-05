# A star system: its bodies, what is built there and its portals.
extends RefCounted

const Planet := preload("res://core/planet.gd")
const Station := preload("res://core/station.gd")
const Portal := preload("res://core/portal.gd")
const Place := preload("res://core/place.gd")

var name := ""
var planets: Array[Planet] = []
var stations: Array[Station] = []
var portals: Array[Portal] = []  # the ends in this system
var places: Array[Place] = []    # on its planets
