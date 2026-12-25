# A conversation in progress. Which greeting opens it and which replies are
# offered depend on their conditions (dialogue.gd): the facts, what the
# character and their faction think of the player, who the character is (the
# relations' cast), what they see of the player (the relations' looks) and the
# crew.
#
# Talking to someone with a gun drawn costs their opinion, once, and frightens
# them.
#
# Where a node says so ("ask"), the player can also ask about things: a list of
# topics, each once in a conversation, then back to the node. That part is not
# in the file: what there is to ask, and what they answer, is in topics.gd.
#
# There too, the player can pass on what somebody told them about the speaker,
# and tell that somebody so (knowledge.gd, concerns.gd). Each is once, and helps.
#
# The player can give their word: to do an errand, where a reply says so, or to
# pass on what they were just told. And take it back while there is time, where
# they can ask things, or at a greeting where they cannot. Someone let down
# brings it up first, once, unless they have something else to say.
#
# With a gun drawn, or someone afraid already, the player can press them: the
# same topics, answered as to a friend, but for secrets. Someone not afraid
# enough refuses, and is not asked again in that conversation. Either way, each
# time costs their opinion; the first is news.
extends RefCounted

const Dialogue := preload("res://core/dialogue.gd")
const Relations := preload("res://core/relations.gd")
const Facts := preload("res://core/facts.gd")
const Crew := preload("res://core/crew.gd")
const Resident := preload("res://core/resident.gd")
const Character := preload("res://core/character.gd")
const Looks := preload("res://core/looks.gd")
const Promises := preload("res://core/promises.gd")
const Memory := preload("res://core/memory.gd")
const Population := preload("res://core/population.gd")
const QuestLog := preload("res://core/quest_log.gd")
const Topics := preload("res://core/topics.gd")
const Manners := preload("res://core/manners.gd")

const GUNPOINT := -3  # opinion, the first time someone is talked to at gunpoint
const GUNPOINT_REASON := "you drew a gun on me"
const GUN_FRIGHTENS := 2  # fear, up to this, of a drawn gun
const PRESS := "You are going to answer me."
const PRESSED := "What do you want to know?"  # what one who is afraid says to that
const PRESS_MORE := "And another thing."
const PRESS_DONE := "That is all."
const PRESS_END := "(Leave)"
const PRESS_OVER := "Are you finished?"  # what they say after that, without a gun to speak of
const PRESSING := -2  # opinion, each time
const PRESSING_REASON := "you tried to frighten answers out of me"
const PRESSING_FRIGHTENS := 1
const ASK := "Can I ask you something?"
const ASK_MORE := "Can I ask you something else?"
const ASK_BACK := "Never mind."  # back to where the player asked
const ASK_DONE := "Thank you."  # the same, once answered
const WORD_BACK := "I told %s."
const WORD_DONE := "I thought you should know."  # instead of ASK_DONE
const WORD_HELPS := 1  # opinion, for bringing word, and for saying so
const GIVE_WORD := "I will tell them. You have my word."
const WORD_DAYS := 2.0  # to do so
const TAKE_BACK := "I gave you my word %s. I cannot do it."
const COLD := "cold"  # the greeting, in every file, of one put out with the player
const ASK_END := "Look after yourself."

var dialogue: Dialogue
var _relations: Relations
var _facts: Facts
var _crew: Crew          # null where nobody can join
var _quests: QuestLog    # null where there are no quests
var _speaker: Resident   # the one talking, if they could join a crew
var _node := ""  # "" once the conversation is over
var _who: Character  # from the cast; null for one not in it
var _id := ""  # who is talking: the speaker's id, or the dialogue's for a notable's own
# For {family}, {friend}, {rival}: tie -> whom a tie condition found. Kept
# only from lists of conditions that held: the node's from its greeting and the
# replies chosen to reach it; each reply's own from its conditions.
var _node_found: Dictionary[String, String] = {}
var _reply_found: Dictionary[int, Dictionary] = {}  # reply's place in the node -> its finds
var _finding: Dictionary[String, String] = {}  # while a list of conditions is checked
enum Asking { NO, CHOOSING, ANSWERED }
var _asking := Asking.NO
var _done := ASK_DONE  # what leads back from an answer
var _topics: Array[Topics.Topic] = []  # what there is to ask, where the player can
var _asked: Array[String] = []  # the topics asked about in this conversation, by key
var _pressed: Array[String] = []  # and those pressed for
var _pressing := false  # whether the asking is a threat
var _may_promise := false  # they have just told a worry with a word to carry
var _refused := false  # to answer under a threat
var _opening := ""  # the node of the greeting
var _said := ""  # what they say instead of the node's text, being asked or just after


# The name to show: the cast's, with the job of one from the formula, or the
# id of one not in it.
var speaker_name: String:
	get:
		if _who == null:
			return _id
		if _who.number >= 0 and _who.job != "":
			return "%s, %s" % [_who.name, _who.job.replace("_", " ")]
		return _who.name


# Who is talking, as relations know them.
var speaker_id: String:
	get:
		return _id


func _init(spoken: Dialogue, relations: Relations, facts: Facts, crew: Crew = null,
		speaker: Resident = null, quests: QuestLog = null) -> void:
	_quests = quests
	dialogue = spoken
	_relations = relations
	_facts = facts
	_crew = crew
	_speaker = speaker
	_id = speaker.character if speaker != null and speaker.character != "" else dialogue.id
	_who = relations.cast.find(_id)
	facts.record(Facts.MET + _id)
	relations.memory.remember(_id, Memory.TALKED)
	relations.meet(_id)  # what they have heard of those tied to them counts now
	if relations.looks.weapon == Looks.Weapon.DRAWN:
		relations.apply(_id, "gunpoint", GUNPOINT, GUNPOINT_REASON)
		relations.frighten_to(_id, GUN_FRIGHTENS)
	if _who != null:
		relations.knowledge.meet(_id)
		relations.knowledge.hear_of_place(Topics.home_of(_who))
	_topics = Topics.shared().offered(_id, relations, _asked)
	for greeting: Dictionary in dialogue.greetings:
		if _all_hold(greeting["when"]):
			_node = greeting["node"]
			_opening = _node
			_node_found = _finding.duplicate()
			break
	var broken := relations.promises.to_answer_for(_id)
	# Only where the replies would do as an answer to it.
	var ordinary: bool = _node == COLD or (not is_over() and dialogue.nodes[_node].has("ask"))
	if broken != null and _who != null and ordinary and relations.looks.weapon != Looks.Weapon.DRAWN:
		broken.spoken_of = true
		_said = Manners.shared().say(_who, "let_down")


func is_over() -> bool:
	return _node == ""


func line() -> String:
	if _said != "":
		return _said
	return "" if is_over() else _filled(dialogue.nodes[_node]["text"], _node_found)


# The replies offered now.
func replies() -> Array[String]:
	var texts: Array[String] = []
	if _asking == Asking.CHOOSING:
		for topic in _topics:
			texts.append(topic.question)
		if not _pressing and _take_back() != "":
			texts.append(_take_back())
		texts.append(ASK_BACK)
		return texts
	if _asking == Asking.ANSWERED:
		if _may_promise:
			texts.append(GIVE_WORD)
		if not _topics.is_empty() and (_pressing or dialogue.nodes[_node].has("ask")):
			texts.append(PRESS_MORE if _pressing else ASK_MORE)
		texts.append(_done)
		texts.append(PRESS_END if _pressing else ASK_END)
		return texts
	for i in _offered():
		texts.append(_filled(dialogue.nodes[_node]["replies"][i]["text"], _found_for(i)))
	if _word() != "":
		texts.append(_word())
	if _can_ask():
		texts.append(ASK)
	elif _can_talk_business() and _take_back() != "":
		texts.append(_take_back())
	if _can_press():
		texts.append(PRESS)
	return texts


# Picks a reply by its position among those offered. Returns false if there is no
# such reply.
func choose(index: int) -> bool:
	if _asking != Asking.NO:
		return _choose_asking(index)
	var offered := _offered()
	var word := 0 if _word() == "" else 1
	if word == 1 and index == offered.size():
		_pass_on()
		return true
	if _can_ask() and index == offered.size() + word:
		_asking = Asking.CHOOSING
		_said = Manners.shared().say(_who, "ask")
		return true
	var returning := not _can_ask() and _can_talk_business() and _take_back() != ""
	if returning and index == offered.size() + word:
		_return_word()
		return true
	if _can_press() and index == offered.size() + word + (1 if _can_ask() or returning else 0):
		_press()
		return true
	if index < 0 or index >= offered.size():
		return false
	_said = ""
	# Where it is in the file: opinion counts each reply once, shown or not.
	var written := offered[index]
	var reply: Dictionary = dialogue.nodes[_node]["replies"][written]
	# Without room, a reply to join does nothing but lead to "full".
	if reply.has("join") and not _crew.join(_speaker, _plain_name()):
		_node = reply["full"]
		return true
	if reply.has("join"):
		_relations.memory.remember(_id, Memory.CREW)
		_facts.record(Facts.CREW_JOINED)
		_facts.record(Facts.joined_fact(_speaker.role))
	if reply.has("leave"):
		_crew.leave(_speaker)
	for effect: Dictionary in reply["do"]:
		match effect["kind"]:
			"set":
				_facts.record(_fact(effect["name"]))
			"holster":
				_relations.looks.holster()
			"start":
				if _quests != null:
					_quests.start(effect["name"], _who, _relations.cast, _relations.memory)
			"advance":
				if _quests != null:
					_quests.advance(effect["name"], _id, effect["role"], _facts)
					for copy in _quests.copies:
						if copy["quest"]["id"] == effect["name"] and _quests.is_done(copy, _facts):
							_relations.word_kept(Promises.QUEST, copy["id"])
			"promise":
				var copy := {} if _quests == null else _quests.copy_of(effect["name"], _id)
				if not copy.is_empty():
					_relations.give_word(_id, Promises.QUEST, copy["id"], "about \"%s\"" % copy["title"],
							copy["quest"]["days"])
			"trust":
				_relations.change_trust(_id, "%s/%s/%d" % [dialogue.id, _node, written], effect["value"], effect["reason"])
			"fear":
				_relations.frighten(_id, "%s/%s/%d" % [dialogue.id, _node, written], effect["value"])
			"opinion":
				_relations.apply(_id, "%s/%s/%d" % [dialogue.id, _node, written], effect["value"], effect["reason"])
			"standing":
				# Once per reply of the file, however many speak it, and for
				# the faction of the place they speak for.
				_relations.change_standing(_standing_faction(),
						"%s/%s/%d" % [dialogue.id, _node, written], effect["value"], effect["reason"])
	_node_found = _found_for(written)
	_reply_found.clear()
	var next: Variant = reply.get("next")
	_node = "" if next == null else next
	return true


# Where the player can bring word, or give theirs back: where they could ask
# something, or at the greeting, however cold, but not at gunpoint.
func _can_talk_business() -> bool:
	if is_over() or _who == null:
		return false
	return dialogue.nodes[_node].has("ask") \
			or (_node == _opening and _relations.looks.weapon != Looks.Weapon.DRAWN)


# The reply that gives back the player's word to them, the first given if there
# are several. "" for none.
func _take_back() -> String:
	var promise := _relations.promises.to_do_for(_id)
	return "" if promise == null else TAKE_BACK % promise.text


func _return_word() -> void:
	_relations.return_word(_relations.promises.to_do_for(_id))
	_done = ASK_DONE
	_said = Manners.shared().say(_who, "release")
	_asking = Asking.ANSWERED


# What the player can tell them here: that their own word was carried, or
# somebody else's word about them. "" for nothing.
func _word() -> String:
	if not _can_talk_business():
		return ""
	var known := _relations.knowledge
	if known.awaits_word(_id):
		return WORD_BACK % _relations.cast.find(known.of(_id).concern.about).short_name()
	var teller := known.word_for(_id)
	return "" if teller == "" else known.of(teller).concern.word["say"]


func _pass_on() -> void:
	var known := _relations.knowledge
	if known.awaits_word(_id):
		var concern := known.of(_id).concern
		_said = concern.word["back"]
		_relations.settle_word(_id)
		_relations.apply(_id, "word back", WORD_HELPS,
				"you took my word to %s" % _relations.cast.find(concern.about).short_name())
	else:
		var teller := known.word_for(_id)
		_said = known.of(teller).concern.word["reply"]
		_relations.carry_word(teller)
		_relations.apply(_id, "word:" + teller, WORD_HELPS,
				"you brought me word from %s" % _relations.cast.find(teller).short_name())
	_done = WORD_DONE
	_asking = Asking.ANSWERED


# Whether they have told a worry with a word to carry, which the player has
# neither carried nor promised to.
func _could_carry() -> bool:
	var told := _relations.knowledge.of(_id)
	return told != null and told.fully and not told.concern.word.is_empty() \
			and not _relations.knowledge.has_carried(_id) and _relations.promises.find(Promises.WORD, _id) == null


func _can_ask() -> bool:
	return not is_over() and not _topics.is_empty() and dialogue.nodes[_node].has("ask")


# At the greeting, however cold, or where one could ask.
func _can_press() -> bool:
	if is_over() or _refused or _who == null or not (_node == _opening or dialogue.nodes[_node].has("ask")):
		return false
	return (_relations.looks.weapon == Looks.Weapon.DRAWN or _relations.is_afraid(_id)) \
			and not Topics.shared().offered(_id, _relations, _pressed).is_empty()


# One who is afraid gives in; another refuses. A gun is enough for most, but not
# for those with nerve (Character.NERVE).
func _press() -> void:
	if not _relations.is_afraid(_id):
		_refused = true
		_said = Manners.shared().say(_who, "defy")
		_threaten()
		return
	_pressing = true
	_topics = Topics.shared().offered(_id, _relations, _pressed)
	_asking = Asking.CHOOSING
	_said = PRESSED


func _threaten() -> void:
	_relations.apply(_id, "", PRESSING, PRESSING_REASON, "pressed")
	_relations.frighten(_id, "", PRESSING_FRIGHTENS)


# Back to the node, where one could ask politely again.
func _stop_asking() -> void:
	_asking = Asking.NO
	_pressing = false
	_topics = Topics.shared().offered(_id, _relations, _asked)


# While asking: picks a topic, goes on asking, goes back to the node, or ends.
func _choose_asking(index: int) -> bool:
	var offered := replies()
	if index < 0 or index >= offered.size():
		return false
	var could_promise := _may_promise
	_may_promise = false
	if could_promise and index == 0:
		var about := _relations.cast.find(_relations.knowledge.of(_id).concern.about)
		_relations.give_word(_id, Promises.WORD, _id, "to talk to %s" % about.short_name(), WORD_DAYS)
		_said = Manners.shared().say(_who, "accept")
	elif _asking == Asking.CHOOSING and not _pressing and offered[index] == _take_back():
		_return_word()
	elif offered[index] in [ASK_END, PRESS_END]:
		_stop_asking()
		_said = ""
		_node = ""
	elif offered[index] in [ASK_MORE, PRESS_MORE]:
		_asking = Asking.CHOOSING
		_said = PRESSED if _pressing else Manners.shared().say(_who, "more")
	elif offered[index] in [ASK_BACK, _done]:
		if not _pressing:
			_said = Manners.shared().say(_who, "more")
		else:
			_said = "" if _relations.looks.weapon == Looks.Weapon.DRAWN else PRESS_OVER
		_stop_asking()
	elif _pressing:
		_done = PRESS_DONE
		_pressed.append(_topics[index].key())
		_said = Topics.shared().answer(_topics[index], _id, _relations, true)
		if _pressed.size() == 1:
			_said = Manners.shared().say(_who, "afraid", _said)
		_threaten()
		_topics = Topics.shared().offered(_id, _relations, _pressed)
		_asking = Asking.ANSWERED
	else:
		_done = ASK_DONE
		_asked.append(_topics[index].key())
		_said = Topics.shared().answer(_topics[index], _id, _relations)
		_may_promise = _topics[index].kind == Topics.SELF and _relations.confides(_id) and _could_carry()
		# Whom the answer named can be asked about next.
		_topics = Topics.shared().offered(_id, _relations, _asked)
		_asking = Asking.ANSWERED
	return true


# Where the replies offered now are in the node's list.
func _offered() -> PackedInt32Array:
	var offered := PackedInt32Array()
	if is_over():
		return offered
	var all: Array = dialogue.nodes[_node]["replies"]
	for i in all.size():
		var reply: Dictionary = all[i]
		if not _all_hold(reply["when"]):
			continue
		_reply_found[i] = _finding.duplicate()
		var could_join := _crew != null and _speaker != null and _speaker.role != ""
		if reply.has("join") and not (could_join and not _in_crew()):
			continue
		if reply.has("leave") and not (could_join and _in_crew()):
			continue
		offered.append(i)
	return offered


# Whether all hold; what tie conditions found is left in _finding.
func _all_hold(conditions: Array[Dictionary]) -> bool:
	_finding.clear()
	return conditions.all(_holds)


# What reply i found, over what the node found.
func _found_for(i: int) -> Dictionary[String, String]:
	var found := _node_found.duplicate()
	found.merge(_reply_found.get(i, {}), true)
	return found


func _holds(condition: Dictionary) -> bool:
	var found := false
	match condition["kind"]:
		"fact":
			found = _facts.knows(_fact(condition["name"]))
		var kind when kind in Dialogue.MEASURES:
			found = Dialogue.compare(_measure(kind), condition["op"], condition["value"])
		"trait":
			found = _who != null and _who.traits.has(condition["name"])
		"faction":
			found = _relations.faction_of(_id) == condition["name"]
		"place":
			found = _who != null and _who.place() == condition["name"]
		"weapon":
			found = _relations.looks.weapon_name() == condition["name"]
		"wearing":
			found = condition["name"] in _relations.looks.outfit_tags
		"crew":
			found = _in_crew()
		"met":
			if condition["name"] in Character.TIES:
				return _tied_one(condition)
			found = _facts.knows(Facts.MET + condition["name"])
		"heard":
			if condition["name"] in Character.TIES:
				return _tied_one(condition)
			found = _relations.news.has_heard(_id, condition["name"], condition["good"])
		"job":
			found = _who != null and _who.job == Dialogue.job_named(condition["name"])
		"offers":
			found = _quests != null and _quests.offers(condition["name"], _who, _relations.cast, _relations.memory)
		"quest":
			if _quests != null and condition["role"] == "":
				found = _quests.takes_part(condition["name"], _id, _facts)
			elif _quests != null:
				found = _quests.has_turn(condition["name"], _id, condition["role"], _facts)
	return found != condition["not"]


func _measure(kind: String) -> int:
	match kind:
		"age":
			return 0 if _who == null else _who.age
		"opinion":
			return _relations.opinion(_id)
		"trust":
			return _relations.trust(_id)
		"fear":
			return _relations.fear(_id)
		"standing":
			return _relations.standing(_relations.faction_of(_id))
	return _relations.attitude(_id)


# "met TIE" or "heard TIE ...", maybe negated. Looks only at those the speaker
# is tied to (a household and a few dozen around), never through everyone.
# The one found is kept in _finding when the condition holds.
func _tied_one(condition: Dictionary) -> bool:
	var tie: String = condition["name"]
	var ties := _relations.cast.ties_of(_id)
	var whom := ""
	for other: String in ties:
		if ties[other] != tie or other == _id:
			continue
		var fits := _relations.memory.reasons(other).has(Memory.TALKED) if condition["kind"] == "met" \
				else _relations.news.has_heard(_id, other, condition["good"])
		if fits:
			whom = other
			break
	if whom != "" and not condition["not"]:
		_finding[tie] = whom
	return (whom != "") != condition["not"]


# The first name of the one with this tie: the one a condition found, else,
# for one from the formula, the nearest by number (for a notable, the first in
# their ties), else "someone".
func _tied_name(tie: String, found: Dictionary[String, String]) -> String:
	var whom: String = found.get(tie, "")
	if whom == "":
		whom = _relations.cast.nearest(_id, tie)
	var someone := _relations.cast.find(whom)
	return "someone" if someone == null else someone.short_name()


func _in_crew() -> bool:
	return _crew != null and _speaker != null and _crew.has(_speaker)


# A fact as stored: "self.NAME" is the speaker's own.
func _fact(name: String) -> String:
	return _id + "." + name.trim_prefix(Dialogue.SELF) if name.begins_with(Dialogue.SELF) else name


# The faction a standing effect and {faction} are for: that of the place of
# one from the formula (some there come from allies), else the speaker's own.
func _standing_faction() -> String:
	var people: Population = _relations.cast.populations.get(_id.get_slice("/", 0))
	if people != null and _id.contains("/"):
		return people.faction
	return _relations.faction_of(_id)


# Their name alone, without a job.
func _plain_name() -> String:
	return _id if _who == null else _who.name


# The text with its placeholders filled in (Dialogue.PLACEHOLDERS), ties from
# what was found.
func _filled(text: String, found: Dictionary[String, String]) -> String:
	if not text.contains("{"):
		return text
	var first := speaker_name.get_slice(",", 0).get_slice(" ", 0) if _who == null else _who.short_name()
	var faction := _standing_faction()  # the place's, for one from the formula
	var values := {"name": _plain_name(), "first_name": first, "place": "" if _who == null else _who.home,
			"faction": _relations.factions.names.get(faction, faction)}
	for tie in Character.TIES:
		if text.contains("{%s}" % tie):
			values[tie] = _tied_name(tie, found)
	return text.format(values)
