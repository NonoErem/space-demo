# What a ship can do. Negative or non-finite values count as 0.
extends RefCounted

var max_speed := 0.0       # m/s
var acceleration := 0.0    # m/s^2, used for speeding up and braking
var max_pitch_rate := 0.0  # rad/s
var max_yaw_rate := 0.0    # rad/s
var max_roll_rate := 0.0   # rad/s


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
var min_altitude := 0.0   # m, the ship cannot go lower than this
var approach_rate := 0.0  # 1/s, speed allowed per metre above min_altitude
