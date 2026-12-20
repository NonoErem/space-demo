# What a ship can do. Negative or non-finite values count as 0.
extends RefCounted

var max_speed := 0.0       # m/s
var acceleration := 0.0    # m/s^2, used for speeding up and braking
var max_pitch_rate := 0.0  # rad/s
var max_yaw_rate := 0.0    # rad/s
var max_roll_rate := 0.0   # rad/s
# How fast the turn rates change, in rad/s^2. 0: that axis starts and stops
# instantly. Set these after construction.
var pitch_acceleration := 0.0
var yaw_acceleration := 0.0
var roll_acceleration := 0.0
# How fast the engines turn the ship at full thrust, rad/s^2 about its own axes
# (x: nose up, y: nose left), when they are not in line with its centre of mass.
var engine_turn := Vector3.ZERO


func _init(speed := 0.0, accel := 0.0, pitch_rate := 0.0, yaw_rate := 0.0, roll_rate := 0.0) -> void:
	max_speed = speed
	acceleration = accel
	max_pitch_rate = pitch_rate
	max_yaw_rate = yaw_rate
	max_roll_rate = roll_rate

# Cruise drive. Set these after construction.
var cruise_speed := 0.0         # m/s, never below max_speed in effect
var cruise_acceleration := 0.0  # m/s^2, also used to slow down after cruising
var cruise_turn_factor := 1.0   # 0 to 1, applied to turn rates above max_speed

# Planets.
var min_altitude := 0.0   # m, cruise cannot go lower than this
var approach_rate := 0.0  # 1/s, cruise speed allowed per metre above min_altitude

# Vertical thrusters, along the ship's own up.
var lift_speed := 0.0         # m/s, assisted
var lift_acceleration := 0.0  # m/s^2, unassisted
var descent_rate := 0.0       # 1/s, assisted descent per metre of height; 0: no cap
var settle_speed := 3.0       # m/s, the descent cap never goes below this

# Landing. Height is measured from the bottom of the landing gear.
var ground_clearance := 0.0  # m, from the ship's centre to the bottom of the gear
# How far its gear goes under water: the legs stand on the bottom where it is
# shallower than this, and floats hold the ship up where it is deeper.
var draft := 0.0  # m; 0: it comes down on the sea as on ground
var touchdown_speed := 5.0   # m/s downwards
var touchdown_drift := 2.0   # m/s sideways
var touchdown_tilt := deg_to_rad(15.0)
var level_altitude := 0.0    # m, assisted: levels itself below this height
var level_rate := 0.6        # rad/s
