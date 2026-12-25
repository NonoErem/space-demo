# Prints what the people shown in each place say when asked how they are, to a
# stranger and to a friend, to read whether they sound like different people
# (docs/systems/interaction.md). Run by hand, for one place or all:
# godot --headless --path godot --script res://tools/meet_people.gd -- firn
extends SceneTree

const Cast := preload("res://core/cast.gd")
const Concerns := preload("res://core/concerns.gd")
const Manners := preload("res://core/manners.gd")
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
	quit()
