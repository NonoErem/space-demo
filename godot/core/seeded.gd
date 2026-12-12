# Numbers that look random but are the same every time for the same inputs:
# the formula people are made from (population.gd).
#
# This is a hash, not a random generator that must be stepped in order: the
# value for one set of inputs costs the same as for any other, and nothing
# before it is computed. It works on 32-bit parts kept inside GDScript's
# 64-bit integers, so it never overflows and gives the same result on every
# machine.
extends RefCounted

const MASK := 0xFFFFFFFF


# A whole number from 0 to 2^32 - 1, from the seed and the parts, which may be
# whole numbers or text (String or StringName).
static func value(seed: int, parts: Array) -> int:
	var h := _mix(seed & MASK)
	for part: Variant in parts:
		h = step(h, text_hash(String(part)) if part is String or part is StringName else int(part))
	return h


# The value after one more whole number part: value(s, [a, b]) is
# step(value(s, [a]), b). Lets a caller keep the value of the parts it always
# gives, and add the rest.
static func step(h: int, part: int) -> int:
	return _mix((h & MASK) ^ _mix(part & MASK) ^ ((part >> 32) & MASK))


# From 0 up to, not including, 1.
static func unit(seed: int, parts: Array) -> float:
	return value(seed, parts) / 4294967296.0


# A whole number from 0 up to, not including, count (at least 1).
static func pick(count: int, seed: int, parts: Array) -> int:
	return value(seed, parts) % maxi(count, 1)


# One 32-bit number mixed into another of the same, all bits into all others:
# for formulas that hash many numbers fast (biome_map.gd's noise).
static func mix(x: int) -> int:
	return _mix(x & MASK)


# FNV-1a over the text's UTF-8 bytes: the same on every machine.
static func text_hash(text: String) -> int:
	var h := 0x811C9DC5
	for byte: int in text.to_utf8_buffer():
		h = _times(h ^ byte, 0x01000193)
	return h


# lowbias32, by Chris Wellons: mixes all 32 bits into all others. The
# multiplications are written out as in _times(), for speed.
static func _mix(x: int) -> int:
	x ^= x >> 16
	x = (x * 0x352D + (((x * 0x7FEB) & 0xFFFF) << 16)) & MASK
	x ^= x >> 15
	x = (x * 0xA68B + (((x * 0x846C) & 0xFFFF) << 16)) & MASK
	x ^= x >> 16
	return x


# a * b, keeping the low 32 bits, in two halves so that nothing overflows.
static func _times(a: int, b: int) -> int:
	var low := a * (b & 0xFFFF)
	var high := (a * (b >> 16)) & 0xFFFF
	return (low + (high << 16)) & MASK
