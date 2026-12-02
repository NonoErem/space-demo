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
