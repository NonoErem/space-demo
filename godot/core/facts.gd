# What has happened, as named notes that conversations record and depend on.
# Kept in memory only, not saved. Some are recorded by the game itself, named
# here, so that conversations and quests (quest_log.gd) can wait for them too.
extends RefCounted

const CREW_JOINED := "crew_joined"  # someone joined the crew; also crew_joined:<role>
const DOCKED_AT := "docked_at:"     # then the station's name, as station_fact()
const SHOT_DOWN := "shot_down:"     # then a faction's id: one of its ships was shot down
const MET := "met:"                 # then a character's id: the player has talked to them
const QUEST := "quest:"             # then a quest copy's id, ":" and a stage's number: talked through

var _known: Dictionary[String, bool] = {}


func record(fact: String) -> void:
	_known[fact] = true


func knows(fact: String) -> bool:
	return _known.has(fact)


# The fact recorded on docking at a station: docked_at:lantern_station.
static func station_fact(station_name: String) -> String:
	return DOCKED_AT + station_name.to_lower().replace(" ", "_")


# The fact recorded when one of a faction's ships is shot down:
# shot_down:raiders.
static func shot_down_fact(faction: String) -> String:
	return SHOT_DOWN + faction


# The fact recorded when someone with this role joins: crew_joined:gunner.
static func joined_fact(role: String) -> String:
	return CREW_JOINED + ":" + role


# Stage n of a quest copy was talked through (quest_log.gd).
static func quest_fact(copy_id: String, n: int) -> String:
	return "%s%s:%d" % [QUEST, copy_id, n]
