# What has happened, as named notes that conversations record and depend on.
# Kept in memory only, not saved.
extends RefCounted

var _known: Dictionary[String, bool] = {}


func record(fact: String) -> void:
	_known[fact] = true


func knows(fact: String) -> bool:
	return _known.has(fact)
