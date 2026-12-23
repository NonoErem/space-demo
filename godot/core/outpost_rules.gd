# What sealed outposts are made of, read from a JSON file and checked when
# loaded (data/outposts.json). The formula that uses it is outpost_plan.gd.
#
# { "hub": {"jobs": [[job, how many], ...]},
#   "modules": { kind: {optionally "beds": people who sleep there, "jobs"} },
#   "needs": [kind, ...] }
#
# Every outpost has its hub and one module of each kind in "needs"; the others
# are habitats ("habitat" must be there, with beds), as many as its people need.
extends RefCounted

const OutpostRules := preload("res://core/outpost_rules.gd")
const FILE := "res://data/outposts.json"
const HOME := "habitat"
const FEWEST_MODULES := 5  # one on each arm: the hub's sides are open where they start
const MOST_BEDS := 40  # in one module
const MOST_JOBS := 50  # of one kind in one module
const MOST_MODULES := 10  # two on each of the hub's five arms

var hub: Dictionary
var modules: Dictionary[String, Dictionary] = {}  # kind -> its entry
var needs: Array[String] = []

static var _shared: OutpostRules


# The game's rules, read once. Empty if the file cannot be used.
static func shared() -> OutpostRules:
	if _shared == null:
		_shared = from_data(JSON.parse_string(FileAccess.get_file_as_string(FILE)), FILE)
		if _shared == null:
			_shared = OutpostRules.new()
	return _shared


# Returns null, and reports why, if the data cannot be used.
static func from_data(data: Variant, where := "outposts") -> OutpostRules:
	var problem := _problem(data)
	if problem != "":
		push_error("%s: %s" % [where, problem])
		return null
	var rules := OutpostRules.new()
	rules.hub = data["hub"]
	rules.modules.assign(data["modules"])
	rules.needs.assign(data["needs"])
	return rules


# How many habitats this many people need.
func habitats(people: int) -> int:
	return ceili(people / float(modules[HOME]["beds"]))


# Why an outpost's description, "outpost" in a place, cannot be used, or "".
func outpost_problem(outpost: Variant) -> String:
	if not outpost is Dictionary or not modules.has(HOME):
		return "outpost must be an object"
	for part: String in outpost:
		if part != "people":
			return "outpost has an unknown part, %s" % part
	var most := int((MOST_MODULES - needs.size()) * modules[HOME]["beds"])
	if not _is_count(outpost.get("people")) or outpost["people"] < 1 or outpost["people"] > most:
		return "outpost needs people, from 1 to %d" % most
	return ""


static func _problem(data: Variant) -> String:
	if not data is Dictionary or not data.get("hub") is Dictionary or not data.get("modules") is Dictionary \
			or not data.get("needs") is Array:
		return "expected hub, modules and needs"
	if data["hub"].has("beds"):
		return "nobody sleeps in the hub"
	var problem := _module_problem(data["hub"])
	if problem != "":
		return "hub: %s" % problem
	for kind: String in data["modules"]:
		problem = _module_problem(data["modules"][kind])
		if problem != "":
			return "module %s: %s" % [kind, problem]
	if not data["modules"].has(HOME) or not data["modules"][HOME].has("beds"):
		return "%s must be a module with beds" % HOME
	for kind: Variant in data["needs"]:
		if not kind is String or not data["modules"].has(kind):
			return "needs %s, which is no module" % [kind]
	if data["needs"].size() >= MOST_MODULES:
		return "needs too many modules, no room is left for habitats"
	if data["needs"].size() + 1 < FEWEST_MODULES:  # and a habitat
		return "needs too few modules, an arm of the hub would be missing"
	return ""


static func _module_problem(entry: Variant) -> String:
	if not entry is Dictionary:
		return "must be an object"
	for part: String in entry:
		if not part in ["beds", "jobs"]:
			return "has an unknown part, %s" % part
	if entry.has("beds") and (not _is_count(entry["beds"]) or entry["beds"] < 1 or entry["beds"] > MOST_BEDS):
		return "beds must be from 1 to %d" % MOST_BEDS
	if not entry.get("jobs", []) is Array:
		return "jobs must be a list"
	for job: Variant in entry.get("jobs", []):
		if not job is Array or job.size() != 2 or not job[0] is String or job[0] == "" or job[0].contains(" ") \
				or not _is_count(job[1]) or job[1] < 1 or job[1] > MOST_JOBS:
			return "a job is [name, how many], the name one word"
	return ""


static func _is_count(value: Variant) -> bool:
	return value is float and is_finite(value) and value == floorf(value)
