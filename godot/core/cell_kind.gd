# One kind of cell a ship is built from (see ship_design.gd).
extends RefCounted

# What the rules look for. Other cells only add mass.
const JOBS: Array[String] = ["", "cockpit", "airlock", "engine", "thruster", "cannon", "ladder"]

var name := ""
var mass := 0.0        # kg
var walkable := false  # one can walk in it
var job := ""          # one of JOBS
# N. An engine pushes forwards; a thruster pushes any way, for turning and for
# going up, down and sideways.
var thrust := 0.0
