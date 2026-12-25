# Prints what the people shown in each place say when asked how they are, to a
# stranger and to a friend, and about the rest (topics.gd), to read whether they sound like different people
# (docs/systems/interaction.md). Run by hand, for one place or all:
# godot --headless --path godot --script res://tools/meet_people.gd -- firn
extends SceneTree

const Cast := preload("res://core/cast.gd")
const Concerns := preload("res://core/concerns.gd")
const Manners := preload("res://core/manners.gd")
const Relations := preload("res://core/relations.gd")
const Topics := preload("res://core/topics.gd")
const SystemList := preload("res://core/system_list.gd")


func _initialize() -> void:
	var wanted := OS.get_cmdline_user_args()
	for place: RefCounted in SystemList.load_file("res://data/systems_full.json")[0].places:
		if not wanted.is_empty() and not place.id in wanted:
			continue
		print("\n== %s" % place.name)
		place.show_people(12)
		for resident: RefCounted in place.residents:
			var who := Cast.shared().find(resident.character)
			var concern := Concerns.shared().of(who.id, Cast.shared())
			print("\n%s, %d, %s (%s) [%s]" % [who.name, who.age, "no job" if who.job == "" else who.job,
					", ".join(who.traits), concern.id])
			print("  To a stranger: ", Manners.shared().say(who, "hold", concern.hint))
			print("  To a friend:   ", Manners.shared().say(who, "tell", concern.told))
			for part: String in concern.word:
				print("  Word, %s: %s" % [part, concern.word[part]])
			_ask(who.id, place)
	quit()


# As a friend, who has heard of the first person shown there and of two places.
func _ask(id: String, place: RefCounted) -> void:
	var relations := Relations.new(Cast.shared())
	relations.apply(place.residents[0].character, "", 1, "you were kind")
	relations.news.tell(place.residents[0].character, 1, [id] as Array[String])
	relations.apply(id, "", 1, "you were kind")
	for heard: String in ["cistern", place.id]:
		relations.knowledge.hear_of_place(heard)
	var asked: Array[String] = ["self:"]
	while asked.size() < 8:
		var topics := Topics.shared().offered(id, relations, asked)
		if topics.is_empty():
			break
		asked.append(topics[0].key())
		print("  ", topics[0].question, " ", Topics.shared().answer(topics[0], id, relations))
