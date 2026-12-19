# The people of one place, from a formula: none is made in advance or stored.
# Person n of a place is the same every time it is asked for, from the game's
# seed, the place's id and n (seeded.gd). Never go through everyone: ask for
# people by number. See docs/systems/population.md.
#
# What a place says of its people, checked by problem():
#
# { "count": 40, "faction": "hamlet", "names": "cradle",
#   "jobs": [["pad_warden", 1], ["gunner", 3]], "household": [1, 5] }
#
# Jobs go to people in order from number 0, so whoever has a job is found by
# number. Households fill blocks of twice household[1] numbers, one after
# another within each block, their sizes from the formula. Only the last, at
# the end of the place, may be smaller than household[0].
#
# Make one with from_data(), which sets the place before the seed.
extends RefCounted

const Population := preload("res://core/population.gd")
const Seeded := preload("res://core/seeded.gd")
const Character := preload("res://core/character.gd")
const Factions := preload("res://core/factions.gd")
const NAMES_FILE := "res://data/names.json"

const NO_JOB := "none"  # in "job none", for those without a job
const GAME_SEED := 20261209  # fixed until games are saved, and a new game chooses one
const MOST_PEOPLE := 1000000000  # in one place
const LARGEST_HOUSEHOLD := 12
const TIE_REACH := 30  # friends and rivals are within this many numbers of each other
const FRIENDS := 0.04  # the share of such pairs who are friends
const RIVALS := 0.02   # and rivals
const FROM_ALLIES := 0.1  # the share of a place's people from one of its faction's allies
const ROLES: Array[String] = ["gunner", "pilot"]  # jobs that would join a crew, as Crew.ROLES (tested)
const TIE_FIELD := 0x7469  # mixed in for ties, apart from every other field
const YOUNGEST := 18
const OLDEST := 80

var place_name := ""  # as people say it: "Hamlet"
var place := "":  # the place's id, before "/" in a person's id
	set(value):
		place = value
		_base = Seeded.value(seed, [place])
var count := 0
var faction := ""
var culture := ""
var jobs: Array[Array] = []  # [job, how many], in order from number 0
var household_min := 1
var household_max := 1
var seed := GAME_SEED:
	set(value):
		seed = value
		_base = Seeded.value(seed, [place])
var _allies: Array[String] = []
var _base := 0  # the value of the seed and the place, which every other adds to

static var _cultures: Dictionary = {}  # culture -> {"first": [[...], [...]], "family": [...]}


# From what a place says (problem() first). Allies of its faction lend it a
# few people.
static func from_data(place_id: String, data: Dictionary, factions: Factions) -> Population:
	var people := Population.new()
	people.place = place_id  # and with it the place's part of every value
	people.count = data["count"]
	people.faction = data["faction"]
	people.culture = data["names"]
	people.jobs.assign(data.get("jobs", []))
	people.household_min = data["household"][0]
	people.household_max = data["household"][1]
	for other: String in factions.tied_to(people.faction):
		if factions.tie(people.faction, other) == "ally":
			people._allies.append(other)
	return people


# Why a place's "people" cannot be used, or "".
static func problem(data: Variant, factions: Factions) -> String:
	if not data is Dictionary:
		return "people must be an object"
	for part: String in data:
		if not part in ["count", "faction", "names", "jobs", "household"]:
			return "people has an unknown part, %s" % part
	var many: Variant = data.get("count")
	if not _is_count(many) or many < 1 or many > MOST_PEOPLE:
		return "people needs a count from 1 to %d" % MOST_PEOPLE
	if not data.get("faction") is String or not factions.has(data["faction"]):
		return "people needs one of the factions"
	if not data.get("names") is String or not cultures().has(data["names"]):
		return "people needs names from one of the cultures in %s" % NAMES_FILE
	var household: Variant = data.get("household")
	if not household is Array or household.size() != 2 or not _is_count(household[0]) \
			or not _is_count(household[1]) or household[0] < 1 or household[0] > household[1] \
			or household[1] > LARGEST_HOUSEHOLD:
		return "people needs a household of [smallest, largest], from 1 to %d" % LARGEST_HOUSEHOLD
	var given := 0
	var listed: Variant = data.get("jobs", [])
	if not listed is Array:
		return "jobs must be a list"
	var names: Array[String] = []
	for job: Variant in listed:
		if not job is Array or job.size() != 2 or not job[0] is String or job[0] == "" \
				or job[0].contains(" ") or not _is_count(job[1]) or job[1] < 1:
			return "a job is [name, how many], the name one word"
		if job[0] in names:
			return "job %s is listed twice" % job[0]
		if job[0] == NO_JOB:
			return "no job may be called %s: it means having none" % NO_JOB
		names.append(job[0])
		given += int(job[1])
	if given > many:
		return "more jobs than people"
	return ""


# The person with this number, or null for one not here.
func person(n: int) -> Character:
	if n < 0 or n >= count:
		return null
	var someone := Character.new()
	someone.id = id_of(n)
	someone.number = n
	someone.home = place_name
	var house := household_of(n)
	someone.name = "%s %s" % [_name("first", n), _name("family", house[0])]
	someone.faction = faction
	if not _allies.is_empty() and _unit([n, "faction"]) < FROM_ALLIES:
		someone.faction = _allies[_pick(_allies.size(), [n, "ally"])]
	someone.age = YOUNGEST + _pick(OLDEST - YOUNGEST + 1, [n, "age"])
	var first := _pick(Character.TRAITS.size(), [n, "trait"])
	var second := (first + 1 + _pick(Character.TRAITS.size() - 1, [n, "trait 2"])) % Character.TRAITS.size()
	someone.traits.assign([Character.TRAITS[first], Character.TRAITS[second]])
	someone.job = job_of(n)
	someone.role = someone.job if someone.job in ROLES else ""
	for other in range(house[0], house[0] + house[1]):
		if other != n:
			someone.ties[id_of(other)] = "family"
	return someone


# Everyone person n is tied to: family, then friends and rivals, by id. Asked
# for only when needed: it looks at 2 * TIE_REACH others.
func ties_of(n: int) -> Dictionary[String, String]:
	var ties: Dictionary[String, String] = {}
	if n < 0 or n >= count:
		return ties
	var house := household_of(n)
	for other in range(house[0], house[0] + house[1]):
		if other != n:
			ties[id_of(other)] = "family"
	for other in range(maxi(n - TIE_REACH, 0), mini(n + TIE_REACH + 1, count)):
		if not ties.has(id_of(other)):
			var tie := tie_between(n, other)
			if tie != "":
				ties[id_of(other)] = tie
	return ties


# How two people of this place are tied, family included, or "".
func tie(a: int, b: int) -> String:
	if a < 0 or b < 0 or a >= count or b >= count or a == b:
		return ""
	var house := household_of(a)
	if b >= house[0] and b < house[0] + house[1]:
		return "family"
	return tie_between(a, b)


func id_of(n: int) -> String:
	return "%s/%d" % [place, n]


# The number in a person id of this place, or -1.
func number_of(id: String) -> int:
	var prefix := place + "/"
	if not id.begins_with(prefix) or not id.substr(prefix.length()).is_valid_int():
		return -1
	var n := id.substr(prefix.length()).to_int()
	return n if n >= 0 and n < count and id_of(n) == id else -1


func job_of(n: int) -> String:
	var first := 0
	for job: Array in jobs:
		if n < first + int(job[1]):
			return job[0]
		first += int(job[1])
	return ""


# The numbers of those with this job: [first, how many]; how many is 0 for none.
func with_job(job: String) -> Array[int]:
	var first := 0
	for given: Array in jobs:
		if given[0] == job:
			return [first, int(given[1])]
		first += int(given[1])
	return [0, 0]


# The household of person n: [its first number, its size]. Households fill
# blocks of twice household_max numbers: while more than household_max are
# left, a size is picked from those that leave a rest that can still be split
# into households within [household_min, household_max]; then the rest is one
# household. A full block always can be (two of household_max), so each
# household is within range, but for the last at the end of the place: there,
# if what is left cannot be split, any size in range is picked, and only the
# last household falls short.
func household_of(n: int) -> Array[int]:
	var block := 2 * household_max
	var start := n - n % block
	var end := mini(start + block, count)
	var at := start
	while at < end:
		var left := end - at
		var size := left
		if left > household_max:
			var sizes: Array[int] = []
			for each in range(household_min, household_max + 1):
				if _splits(left - each):
					sizes.append(each)
			if sizes.is_empty():  # only at the end of the place
				sizes.assign(range(household_min, household_max + 1))
			size = sizes[_pick(sizes.size(), [at, "household"])]
		if n < at + size:
			return [at, size]
		at += size
	return [n, 1]  # not reached


# Whether this many people, at least one, make some number k of households
# within range: k x household_min <= many <= k x household_max.
func _splits(many: int) -> bool:
	if many < 1:
		return false
	return ceili(float(many) / household_max) <= floori(float(many) / household_min)


# How two people of this place are tied apart from family: "friend", "rival"
# or "". The same both ways, and nothing beyond TIE_REACH.
func tie_between(a: int, b: int) -> String:
	if a == b or absi(a - b) > TIE_REACH or a < 0 or b < 0 or a >= count or b >= count:
		return ""
	var chance := Seeded.step(Seeded.step(_base ^ TIE_FIELD, mini(a, b)), maxi(a, b)) / 4294967296.0
	if chance < FRIENDS:
		return "friend"
	return "rival" if chance < FRIENDS + RIVALS else ""


# The name tables, read once: culture -> {"first": [...], "family": [...]},
# each a list of syllable lists, one syllable from each in turn.
static func cultures() -> Dictionary:
	if _cultures.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(NAMES_FILE))
		var wrong := _names_problem(data)
		if wrong != "":
			push_error("%s: %s" % [NAMES_FILE, wrong])
			return {}
		_cultures = data["cultures"]
	return _cultures


static func _names_problem(data: Variant) -> String:
	if not data is Dictionary or not data.get("cultures") is Dictionary or data["cultures"].is_empty():
		return "expected an object with some cultures"
	for culture: String in data["cultures"]:
		var tables: Variant = data["cultures"][culture]
		if not tables is Dictionary or tables.keys().size() != 2:
			return "culture %s needs first and family names, only" % culture
		for kind: String in ["first", "family"]:
			var parts: Variant = tables.get(kind)
			if not parts is Array or parts.is_empty():
				return "culture %s: %s names need lists of syllables" % [culture, kind]
			for syllables: Variant in parts:
				if not syllables is Array or syllables.is_empty() or not syllables.all(func(s: Variant) -> bool:
						return s is String and s != ""):
					return "culture %s: %s names need lists of syllables" % [culture, kind]
	return ""


func _name(kind: String, n: int) -> String:
	var text := ""
	var parts: Array = cultures().get(culture, {}).get(kind, [])
	for i in parts.size():
		text += parts[i][_pick(parts[i].size(), [n, kind, i])]
	return text


# parts: the person's number, then a field's name, then any other numbers.
func _value(parts: Array) -> int:
	var h := Seeded.step(_base, parts[0])
	h = Seeded.step(h, _field(parts[1]))
	for i in range(2, parts.size()):
		h = Seeded.step(h, parts[i])
	return h


func _unit(parts: Array) -> float:
	return _value(parts) / 4294967296.0


func _pick(many: int, parts: Array) -> int:
	return _value(parts) % maxi(many, 1)


static var _fields: Dictionary[String, int] = {}


# A field's name as a number, worked out once.
static func _field(name: String) -> int:
	if not _fields.has(name):
		_fields[name] = Seeded.text_hash(name)
	return _fields[name]


static func _is_count(value: Variant) -> bool:
	return (value is int) or (value is float and value == floorf(value) and absf(value) <= 1e15)
