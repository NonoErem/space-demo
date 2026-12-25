# Test scene: reads the keyboard, passes the controls to the ship and draws the
# world around it. Flight rules live in core/, not here.
#
# The ship never moves or turns in the scene: the World node is turned the
# opposite way instead. This keeps the interior still for the character in it.
extends Node3D

const ShipNode := preload("res://ship_node.gd")
const Exterior := preload("res://exterior.gd")
const Ship := preload("res://core/ship.gd")
const Planet := preload("res://core/planet.gd")
const PlanetList := preload("res://core/planet_list.gd")
const BiomeLook := preload("res://biome_look.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const LocalGround := preload("res://core/local_ground.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const ViewMath := preload("res://view_math.gd")
const Station := preload("res://core/station.gd")
const StationList := preload("res://core/station_list.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Relations := preload("res://core/relations.gd")
const Cast := preload("res://core/cast.gd")
const Factions := preload("res://core/factions.gd")
const Looks := preload("res://core/looks.gd")
const Facts := preload("res://core/facts.gd")
const TalkScreen := preload("res://talk_screen.gd")
const WardrobeScreen := preload("res://wardrobe_screen.gd")
const Wardrobe := preload("res://core/wardrobe.gd")
const Resident := preload("res://core/resident.gd")
const Crew := preload("res://core/crew.gd")
const CrewView := preload("res://crew_view.gd")
const Interior := preload("res://interior.gd")
const Character := preload("res://character.gd")
const Airlock := preload("res://core/airlock.gd")
const OutpostPlan := preload("res://core/outpost_plan.gd")
const Ground := preload("res://ground.gd")
const OrbitGuide := preload("res://core/orbit_guide.gd")
const Haze := preload("res://haze.gdshader")
const Clouds := preload("res://clouds.gd")
const Rainfall := preload("res://rainfall.gd")
const OrbitMap := preload("res://orbit_map.gd")
const TimeWarp := preload("res://core/time_warp.gd")
const Surface := preload("res://core/surface.gd")
const Outdoors := preload("res://outdoors.gd")
const LooseObjects := preload("res://loose_objects.gd")
const ObjectKind := preload("res://core/object_kind.gd")
const LooseBody := preload("res://loose_body.gd")
const Hands := preload("res://hands.gd")
const CabinObjects := preload("res://cabin_objects.gd")
const Gun := preload("res://gun.gd")
const Stars := preload("res://stars.gd")
const CannonView := preload("res://cannon_view.gd")
const AimView := preload("res://aim_view.gd")
const Gunnery := preload("res://core/gunnery.gd")
const Turret := preload("res://core/turret.gd")
const Shell := preload("res://core/shell.gd")
const Portal := preload("res://core/portal.gd")
const PortalView := preload("res://portal_view.gd")
const SystemList := preload("res://core/system_list.gd")
const StarSystem := preload("res://core/star_system.gd")
const PauseMenu := preload("res://pause_menu.gd")
const QuestLog := preload("res://core/quest_log.gd")
const Travel := preload("res://core/travel.gd")
const Place := preload("res://core/place.gd")
const Sunlight := preload("res://core/sunlight.gd")
const OutsideView := preload("res://core/outside_view.gd")
const VillageView := preload("res://village_view.gd")
const VillageSolid := preload("res://village_solid.gd")

const QUESTS := "res://data/quests.json"
# Bodies larger than this get a finer sphere, or its flat faces would sit
# kilometres below the surface.
const LARGE_RADIUS := 1000000.0  # m
const SPHERE_SEGMENTS := 128  # round each planet's sphere
const SPHERE_RINGS := 64
const LARGE_SPHERE_SEGMENTS := 512  # for planets larger than LARGE_RADIUS
const LARGE_SPHERE_RINGS := 256
const VIEW := 75.0  # degrees from top to bottom, the cameras' usual
const ENEMIES_LISTED := 3  # in the readouts, the nearest
const GUN_LOOK_SPEED := 0.0025  # radians per pixel of mouse movement, at a cannon
const GUN_EYE_OUT := 0.6  # m out of the cannon's face, where its gunner looks from
const ZOOM := 10.0  # how much the right button magnifies
const WARP_MESSAGE_SECONDS := 4.0
const NOTICE_SECONDS := 10.0
const FLASH_SECONDS := 0.8  # for the light of a passage to fade
const FLASH_COLOR := Color(0.7, 0.88, 1.0, 0.9)
# Where the outside view looks from: this way from the ship, so many times as
# far as the ship reaches from its centre (about 39 m for the starter). The
# camera keeps the downward tilt main.tscn gives it.
const OUTSIDE_VIEW := Vector3(0.0, 0.29827, 0.95448)  # (0, 10, 32), made unit length
const OUTSIDE_REACHES := 4.0
const HIT_COLOR := Color(1.0, 0.2, 0.1, 0.25)   # a shell into the hull
const LOST_COLOR := Color(1.0, 0.35, 0.1, 0.9)  # the ship destroyed
const PORTAL_PROMPT_RANGE := 3000.0  # m
const HEARING := 25.0  # m: residents this close to the player witness what they do

const THROTTLE_PER_SECOND := 0.5
const DUST_COUNT := 400
const DUST_RANGE := 300.0
const DUST_CLEARANCE := 15.0  # no dust this close, or it would be in the cabin
# Dust only shows that the ship moves. Faster than this it would just flicker.
const DUST_MAX_SPEED := 400.0
const DUST_MIN_HEIGHT := 300.0  # space dust, so none close to the ground
const LANDING_HELP_BELOW := 200.0  # m of height
# Orbit advice: how far off each angle may be, in degrees, and the altitude
# below which it first suggests climbing.
const PITCH_MARGIN := 4.0
const BANK_MARGIN := 10.0
# Turn rates below this (deg/s) are not worth warning about: an orbit alone
# needs about 0.5.
const TURN_SHOWN := 1.0
const DRIFT_MARGIN := 10.0
const ORBIT_START_ALTITUDE := 5000.0
const FAR_LAYER := 4  # render layer of planets' spheres, lit by _far_sun alone
const SKY_COLOR := Color(0.35, 0.58, 0.9)
const NIGHT_LIGHT := 0.05  # how much of the sky colour is left at night
# In the order of data/planets.json: sun, Cradle, Ember, Thimble. Also for any
# system not listed in SYSTEM_LOOKS.
const PLANET_COLORS: Array[Color] = [Color(1.0, 0.93, 0.65), Color(0.2, 0.45, 0.8),
		Color(0.8, 0.35, 0.2), Color(0.55, 0.55, 0.57)]
# By system name: the colours of its bodies, in the order of its planets file,
# and of its sunlight.
const SYSTEM_LOOKS := {
	"Ruby": {
		"bodies": [Color(1.0, 0.32, 0.18), Color(0.42, 0.5, 0.3), Color(0.72, 0.68, 0.58)],
		"light": Color(1.0, 0.76, 0.66),
	},
}

# What to fly in. With a systems file (main_full.tscn), several star systems
# joined by portals; otherwise the one system of the two other files.
@export_file("*.json") var systems_file := ""
@export_file("*.json") var planets_file := "res://data/planets.json"
@export_file("*.json") var stations_file := "res://data/stations.json"

# What is drawn of one star system. All are built at the start, so that a
# passage does not stall the game, and only the ship's is shown.
class SystemMeshes:
	var root := Node3D.new()
	var planets: Array[MeshInstance3D] = []
	var haze: Dictionary[int, MeshInstance3D] = {}  # by planet index
	var stations: Array[Node3D] = []
	var portals: Array[PortalView] = []
	var villages: Array[VillageView] = []
	var colors: Array[Color] = []
	var light := Color.WHITE


var _throttle := 0.0
var _travel: Travel  # null with one star system
var _systems: Array[SystemMeshes] = []
var _portals: Array[Portal] = []  # those of the system shown
var _portal_views: Array[PortalView] = []
var _places: Array[Place] = []  # those of the system shown
var _village_views: Array[VillageView] = []
var _solid := VillageSolid.new()  # while the ship stays where one went out
var _colors: Array[Color] = []
var _flash := ColorRect.new()
var _hull_seen := 1.0  # the ship's, as last shown, to tell when it is hit
var _lost_seen := 0
var _planets: Array[Planet] = []
var _planet_meshes: Array[MeshInstance3D] = []
var _haze_meshes: Dictionary[int, MeshInstance3D] = {}  # by planet index
var _space_color: Color
var _stations: Array[Station] = []
var _station_meshes: Array[Node3D] = []
var _relations := Relations.new(Cast.shared(), Factions.shared())
var _facts := Facts.new()
# A broken file is reported once, and the game goes on without quests.
var _quests: QuestLog = _load_quests()
var _crew := Crew.new()
var _crew_view := CrewView.new()
var _crew_seen: Array = []  # the crew's version, posts and pilot at the helm, as last drawn
var _talk_screen := TalkScreen.new()
var _wardrobe_screen := WardrobeScreen.new()
var _dressing := false  # aboard, at the wardrobe
var _unhappy_told: Dictionary[String, bool] = {}  # crew the player was told are unhappy, by character id
var _landed_seen: Planet  # where the ship was landed last frame, to notice landing
var _pause_menu := PauseMenu.new()
var _weapon_seen := Looks.Weapon.HOLSTERED  # the gun as last kept in step with the looks
var _destroyed_seen := 0  # enemies shot down whose effect on standings is counted
var _captured_before_pause := false  # to take the mouse again on resuming
var _talking := false  # on foot, to somebody; docked talk goes with the dock
var _target := 0  # planets first, then stations, portals and places
var _ground := Ground.new()
var _clouds := Clouds.new()
var _rainfall := Rainfall.new()
var _wet_maps := 0  # of the clouds', the last one towns were made as wet as
var _sunlight := 1.0  # the sun's, with no cloud or planet before it
var _far_sun: DirectionalLight3D  # the same sun for the planets' spheres, which may be lit when the ship is not
var _landed_ground: LocalGround  # around the ship, made on first going out after landing
var _height_maps: Dictionary[Planet, BiomeMap] = {}  # each planet's heights, made with its look
var _dust := MultiMesh.new()
var _dust_instance := MultiMeshInstance3D.new()
var _dust_points: PackedVector3Array = []
var _dust_offset := Vector3.ZERO
var _interior := Interior.new()
var _character := Character.new()
var _seated := false  # in the pilot's seat
var _outside := false  # the seated pilot looks from outside the ship
var _outside_view := OutsideView.new(OUTSIDE_VIEW)  # turned round the ship by dragging
var _outside_rest := Basis.IDENTITY  # the outside camera's facing before it is turned, from main.tscn
var _gunner := -1  # the cannon at whose seat the player sits, or -1
var _gun_camera := Camera3D.new()  # the gunner's view
var _gun_look := Vector3.FORWARD  # where the gunner looks, and the cannon is asked to point; ship axes
var _map_open := false
var _map := OrbitMap.new()
var _outdoors := Outdoors.new()
var _loose := LooseObjects.new()
var _aboard: CabinObjects
var _gun: Gun
var _crosshair := Label.new()  # while the gun is drawn
var _cannon_view := CannonView.new()
var _sight := Label.new()  # where the gunner asks the cannon to point
var _barrel_mark := Label.new()  # where it points now
var _aim_view := AimView.new()
var _trigger := false      # the mouse button went down for the cannon
var _clicked := false      # and has not been answered yet, however briefly
var _on_planet: Planet  # the one the player is standing on outside, or null
var _stars := Stars.new()
var _warp_label := Label.new()
var _warp_message := ""  # why time is, or stayed, normal
var _warp_message_left := 0.0

@onready var _ship: ShipNode = $Ship
@onready var _outside_camera: Camera3D = $Ship/Camera
@onready var _exterior: Exterior = $Ship/Exterior
@onready var _world: Node3D = $World
@onready var _sun: DirectionalLight3D = $World/Sun
@onready var _environment: Environment = $WorldEnvironment.environment.duplicate()
@onready var _label: Label = $Hud/Label
@onready var _marker: Label = $Hud/Marker
@onready var _prompt := Label.new()


func _ready() -> void:
	$WorldEnvironment.environment = _environment  # a copy: the sky changes it
	_space_color = _environment.background_color
	_far_sun = _sun.duplicate()
	_far_sun.light_cull_mask = FAR_LAYER
	_sun.light_cull_mask &= ~FAR_LAYER
	_world.add_child(_far_sun)
	_load_systems()
	# The first station is the starting destination.
	_target = _planets.size() if not _stations.is_empty() else maxi(_planets.size() - 1, 0)
	_world.add_child(_ground)
	_world.add_child(_stars)
	add_child(_clouds)
	add_child(_rainfall)
	_sunlight = _sun.light_energy
	add_child(_talk_screen)
	_talk_screen.quests = _quests
	_pause_menu.game = self
	_pause_menu.resumed.connect(_resumed)
	add_child(_pause_menu)
	_talk_screen.leave_requested.connect(_leave_talk)
	add_child(_wardrobe_screen)
	_wardrobe_screen.close_requested.connect(_close_wardrobe)
	$Hud.add_child(_prompt)
	_crosshair.text = "+"
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_crosshair.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_crosshair.grow_vertical = Control.GROW_DIRECTION_BOTH
	_crosshair.add_theme_constant_override("outline_size", 6)  # seen on white too
	_crosshair.add_theme_color_override("font_outline_color", Color.BLACK)
	_crosshair.visible = false
	$Hud.add_child(_crosshair)
	_sight.text = "(        )"  # open, so as not to hide a far target
	_sight.add_theme_constant_override("outline_size", 6)
	_sight.add_theme_color_override("font_outline_color", Color.BLACK)
	_sight.visible = false
	$Hud.add_child(_sight)
	_barrel_mark.text = "+"
	_barrel_mark.add_theme_constant_override("outline_size", 6)
	_barrel_mark.add_theme_color_override("font_outline_color", Color.BLACK)
	_barrel_mark.visible = false
	$Hud.add_child(_barrel_mark)
	_aim_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_aim_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aim_view.visible = false
	$Hud.add_child(_aim_view)
	_world.add_child(_cannon_view)
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map.visible = false
	$Hud.add_child(_map)
	$Hud.move_child(_map, 0)  # the readouts stay on top
	_warp_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_warp_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_warp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_warp_label.offset_left = -16.0
	_warp_label.offset_right = -16.0
	_warp_label.offset_top = 16.0
	$Hud.add_child(_warp_label)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(FLASH_COLOR, 0.0)
	_flash.visible = false
	$Hud.add_child(_flash)
	_add_dust()
	_turn_world()
	_aim_sunlight()
	_interior.build(_ship.layout)
	_exterior.build(_ship.design, _ship.hull)
	_outside_rest = _outside_camera.basis
	_place_outside_camera()
	_ship.add_child(_interior)
	_gun_camera.near = Interior.NEAR
	_gun_camera.far = 2000000.0
	_ship.add_child(_gun_camera)
	_ship.add_child(_outdoors)
	_outdoors.add_hull(_ship.hull)
	_rainfall.set_roofs(_ship.hull.solid)
	_ship.add_child(_loose)
	_ship.add_child(_solid)
	_character.clicked.connect(_throw)
	_character.position = _ship.layout.start + Vector3(0.0, 0.01, 0.0)
	_interior.add_child(_character)
	_character.ship = _ship
	_aboard = CabinObjects.new(_ship)
	_interior.add_child(_aboard)
	_interior.add_child(_crew_view)
	_gun = Gun.new(_interior)
	_relations.looks.carry(not _gun.weapons.is_empty())  # the gun is carried, put away
	Wardrobe.shared().dress(_relations.looks, Wardrobe.shared().first())
	_draw_gun(false)
	_ship.add_child(_gun)
	_set_seated(false)


# A parent is processed before its children, so the ship gets this frame's input.
func _physics_process(delta: float) -> void:
	_update_crew()
	_update_gun()
	_update_standings()
	_update_shown_people()
	_update_news()
	_update_promises()
	_update_crew_mood()
	_update_quests()
	# Loose things stay only as long as the ship is on the ground with them.
	if _loose.is_set_up() and _ship.get_state().landed_on == null:
		_clear_outside()
	if _ship.get_state().landed_on == null:
		_landed_ground = null
	# Shots in flight cannot be sped up with the rest.
	if _ship.time_warp().factor() > 1:
		_gun.clear_flying()
	_gun.advance(delta)
	if _character.swimming:  # the hands are needed
		if not _loose.put_down(_character):  # no room: just where it is
			_loose.drop_held()
		if _gun.drawn:
			_draw_gun(false)
	if _on_planet != null:
		_solid.advance(delta, _character.position)
	_loose.follow(_character)
	_aboard.follow(_character)
	_trigger = _trigger and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if _ship.docked_at != null:
		return
	if _gunner >= 0:
		_ship.aim_cannon(_gunner, _ship.get_state().orientation * _gun_look)
		if _trigger or _clicked:
			_ship.fire_cannon(_gunner)  # as often as it can
	_clicked = false
	if _ship.ai_pilot().on:
		if _seated and _flying_keys_down():
			_ship.set_ai_pilot(false)
			_throttle = _ship.throttle()  # no jump
			show_notice("You have the controls")
		else:
			var why := _ship.fly_by_ai(_gunner, delta)
			if why == "":
				return
			_throttle = _ship.throttle()  # no jump
			show_notice(("You have the controls: " if _seated else "Nobody at the helm: ") + why)
	if not _seated:
		_ship.set_controls(_throttle, 0.0, 0.0, 0.0)
		return
	_throttle += _axis(KEY_DOWN, KEY_UP) * THROTTLE_PER_SECOND * delta
	if Input.is_physical_key_pressed(KEY_X):
		_throttle = 0.0
		_ship.cruising = false
	_throttle = clampf(_throttle, 0.0, 1.0)
	if _ship.get_state().landed_on != null:
		_throttle = 0.0  # or the ship would shoot forward on take-off
		_ship.cruising = false

	_ship.set_controls(_throttle, _axis(KEY_W, KEY_S), _axis(KEY_A, KEY_D), _axis(KEY_Q, KEY_E),
			_axis(KEY_CTRL, KEY_SHIFT), Input.is_physical_key_pressed(KEY_C))


# Takes the controls back from the pilot, if they fly: cruise and flight
# assist off are not for it.
func _take_controls() -> void:
	if _ship.ai_pilot().on:
		_ship.set_ai_pilot(false)
		_throttle = _ship.throttle()  # no jump
		show_notice("You have the controls")


# Whether a key that flies the ship is held: it takes the controls back from the
# AI pilot.
func _flying_keys_down() -> bool:
	for key: Key in [KEY_W, KEY_S, KEY_A, KEY_D, KEY_Q, KEY_E, KEY_UP, KEY_DOWN, KEY_X, KEY_C, KEY_SHIFT, KEY_CTRL]:
		if Input.is_physical_key_pressed(key):
			return true
	return false


# At a cannon, the mouse aims and holding the button fires. Only a press that no
# button on the screen took counts.
func _unhandled_input(event: InputEvent) -> void:
	if _gunner < 0:
		_drag_outside_view(event)
		return
	var motion := event as InputEventMouseMotion
	if motion != null and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless"):
		_turn_gun_look(motion.relative)
	var click := event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		# The first click only takes the mouse back.
		var had_mouse := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless"
		if click.pressed:
			_capture_mouse(true)
		_trigger = click.pressed and had_mouse and _ship.docked_at == null
		_clicked = _clicked or _trigger
		if _trigger and _ship.time_warp().factor() > 1:
			_say_no_firing()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	# At a cannon, the first Escape only frees the mouse; the next one pauses.
	if key.physical_keycode == KEY_ESCAPE and _gunner >= 0 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_capture_mouse(false)
		return
	if key.physical_keycode == KEY_ESCAPE:
		pause()
		get_viewport().set_input_as_handled()  # the character need not free the mouse too
		return
	if key.physical_keycode == KEY_V and _seated:
		_outside = not _outside
		if not _outside:  # back out later, from behind again
			_outside_view.reset()
			_place_outside_camera()
		_update_view()
		return
	if key.physical_keycode == KEY_H and _on_planet == null:
		_ship.switch_generator()
		return
	# Time can be sped up from anywhere in the ship, docked or not.
	if key.physical_keycode == KEY_PERIOD:
		_faster_time()
		return
	if key.physical_keycode == KEY_COMMA:
		_ship.slower_time()
		return
	if _talking:
		if key.physical_keycode == KEY_E:
			_leave_talk()
		elif key.physical_keycode >= KEY_1 and key.physical_keycode <= KEY_9:
			_talk_screen.press(key.physical_keycode - KEY_1)
		return
	if _dressing:
		if key.physical_keycode == KEY_I:
			_close_wardrobe()
		elif key.physical_keycode >= KEY_1 and key.physical_keycode <= KEY_9:
			_wardrobe_screen.press(key.physical_keycode - KEY_1)
		return
	if _ship.docked_at != null:
		if key.physical_keycode == KEY_F:
			_undock()
		elif key.physical_keycode >= KEY_1 and key.physical_keycode <= KEY_9:
			_talk_screen.press(key.physical_keycode - KEY_1)
		return
	if _on_planet != null:
		if key.physical_keycode == KEY_F:
			if _can_get_in():
				_get_in()
			else:
				_use_airlock()
		elif key.physical_keycode == KEY_E:
			# A drawn gun stays drawn to talk: they see it (Conversation).
			var resident := _resident_to_talk_to()
			if _character.swimming:
				show_notice("Your hands are busy swimming")
			elif resident != null:
				_start_talk(resident)
			else:
				_draw_gun(false)  # the hands are needed
				_loose.use(_character)
		else:
			_gun_key(key.physical_keycode, _loose)
		return
	if key.physical_keycode == KEY_F and not _sitting():
		_go_out()
		return
	if key.physical_keycode == KEY_I and not _sitting():
		# Standing still to change: floating, it would stop the player in the air.
		if not _character.is_on_floor():
			show_notice("Stand on the floor to change")
		elif _aboard.held != null:
			show_notice("Put down what you hold first")
		else:
			_open_wardrobe()
		return
	if key.physical_keycode == KEY_E and not _sitting():
		var member := _member_to_talk_to()
		if member != null:
			_start_talk(member)
		else:
			_draw_gun(false)
			_aboard.use(_character)
		return
	if not _sitting() and _gun_key(key.physical_keycode, _aboard):
		return
	if key.physical_keycode == KEY_R:
		var seat := _interior.seat_at(_character.position)
		if _seated:
			_set_seated(false)
		elif _gunner >= 0:
			_set_gunner(-1)
		elif seat != Interior.NO_SEAT:
			_aboard.drop_held()
			_draw_gun(false)
			if seat == Interior.PILOT:
				_set_seated(true)
			else:
				_set_gunner(seat)
		return
	if _gunner >= 0:
		if key.physical_keycode == KEY_B:
			_ship.place_target()
		elif key.physical_keycode == KEY_K:
			_ship.place_enemy()
		return
	if not _seated:
		return
	# M and N by the letter on the key, wherever the keyboard has them.
	if key.keycode == KEY_M:
		_map_open = not _map_open
	elif key.keycode == KEY_N and _map_open:
		_map.wide = not _map.wide
	elif key.physical_keycode == KEY_F:
		_dock()
	elif key.physical_keycode == KEY_B:
		_ship.place_target()
	elif key.physical_keycode == KEY_K:
		_ship.place_enemy()
	elif key.physical_keycode == KEY_J:
		if _crew.gunners().is_empty():
			show_notice("No gunner aboard")
		else:
			_ship.set_auto_gunners(not _ship.gunnery().auto)
			show_notice("Gunners: fire at will" if _ship.gunnery().auto else "Gunners: hold fire")
	elif key.physical_keycode == KEY_P:
		var pilot := _crew.pilot()
		_ship.pilot_aboard = pilot != null  # as it is now, not as it was last frame
		var why := _ship.set_ai_pilot(not _ship.ai_pilot().on)
		if why != "":
			show_notice("Nobody takes the helm: " + why)
		elif _ship.ai_pilot().on:
			show_notice("%s has the helm" % pilot.name)
		else:
			show_notice("You have the controls")
		if not _ship.ai_pilot().on:
			_throttle = _ship.throttle()  # no jump
	elif key.physical_keycode == KEY_SPACE and _ship.get_state().landed_on == null:
		_take_controls()
		_ship.cruising = not _ship.cruising
		if _ship.cruising and _throttle == 0.0:
			_throttle = 1.0
		elif not _ship.cruising and not _ship.assisted:
			_throttle = 0.0  # it would otherwise become full thrust
	elif key.physical_keycode == KEY_G:
		_take_controls()
		# Throttle means something else in each mode, so start again from zero:
		# without assist the ship coasts, with it the ship brakes.
		_ship.assisted = not _ship.assisted
		_ship.cruising = false
		_throttle = 0.0
	elif key.physical_keycode == KEY_T and _target_count() > 0:
		_target = (_target + 1) % _target_count()


func _process(delta: float) -> void:
	_turn_world()
	_aim_sunlight()
	_draw_planets()
	_draw_ground()
	_draw_sky()
	_draw_clouds()
	_draw_rainfall(delta)
	_zoom()
	_draw_stations()
	_draw_portals()
	_draw_villages(delta)
	_cannon_view.show_state(_ship.gunnery(), _ship.get_state())
	_exterior.set_thrust(_ship.throttle(), _ship.maneuvering())
	_exterior.open_floats(_ship.floats_open(), delta)
	var barrels: Array[Vector3] = []
	for turret: Turret in _ship.gunnery().turrets:
		barrels.append(turret.barrel)
	_exterior.aim(barrels)
	_draw_dust(delta)
	_aim_gun_camera()
	_draw_map()
	_draw_hud()
	_draw_warp(delta)
	_watch_hull()
	_flash.color.a = move_toward(_flash.color.a, 0.0, delta * FLASH_COLOR.a / FLASH_SECONDS)
	_flash.visible = _flash.color.a > 0.0


func _target_count() -> int:
	return _planets.size() + _stations.size() + _portals.size() + _places.size()


func _load_systems() -> void:
	var systems: Array[StarSystem] = []
	if not systems_file.is_empty():
		systems = SystemList.load_file(systems_file)
	if systems.is_empty():
		if not systems_file.is_empty():
			push_error("%s: no star system, flying the one of %s instead" % [systems_file, planets_file])
		_planets = PlanetList.load_file(planets_file)
		_stations = StationList.load_file(stations_file, _planets)
		_systems.append(_build_system("", _planets, _stations, _portals, _places))
		_show_system(0)
	else:
		_travel = Travel.new(systems, _ship.get_state())
		_ship.travel = _travel
		for system in systems:
			_systems.append(_build_system(system.name, system.planets, system.stations, system.portals,
					system.places))
		_show_system(_travel.here)
		_ship.system_changed.connect(_arrive)
	_ship.planets = _planets
	_ship.stations = _stations
	_ship.match_reference()


# Draws the system of that index. With one system only, _planets and _stations
# must be set already.
func _show_system(index: int) -> void:
	for i in _systems.size():
		_systems[i].root.visible = i == index
	var shown := _systems[index]
	_planet_meshes = shown.planets
	_haze_meshes = shown.haze
	_station_meshes = shown.stations
	_portal_views = shown.portals
	_village_views = shown.villages
	_colors = shown.colors
	_sun.light_color = shown.light
	_far_sun.light_color = shown.light
	if _travel != null:
		_planets = _travel.system().planets
		_stations = _travel.system().stations
		_portals = _travel.system().portals
		_places = _travel.system().places
	_ground.places = _places
	show_heights(_ground.heights)  # this system's spheres as the others'


# The ship has just come out of a portal.
func _arrive() -> void:
	_show_system(_travel.here)
	_gun.clear_flying()  # they would still feel the other system's planets
	# The way back is the likeliest thing to look for.
	_target = _planets.size() + _stations.size() if not _portals.is_empty() else 0
	_flash.color = FLASH_COLOR
	_flash.visible = true
	_warp_message = "Arrived in the %s system" % _travel.system().name
	_warp_message_left = WARP_MESSAGE_SECONDS


func _faster_time() -> void:
	if _ship.faster_time():
		_warp_message_left = 0.0
	else:
		var what := "No faster time: " if _ship.time_warp().factor() > 1 else "No time warp: "
		_warp_message = what + _warp_block_text()
		_warp_message_left = WARP_MESSAGE_SECONDS


func _say_no_firing() -> void:
	_warp_message = "No firing in faster time"
	_warp_message_left = WARP_MESSAGE_SECONDS


func _warp_block_text() -> String:
	var warp := _ship.time_warp()
	var how := "" if _seated else "sit in the pilot's seat and "  # these keys work from there
	match warp.block:
		TimeWarp.Block.OUTSIDE:
			return "get back in the ship"
		TimeWarp.Block.CONTROLS:
			return "release the flight controls"
		TimeWarp.Block.ASSIST:
			return "%sswitch assist off (%s)" % [how, _key_name(KEY_G)]
		TimeWarp.Block.ENGINE:
			return "%sstop the engines (%s)" % [how, _key_name(KEY_X)]
		TimeWarp.Block.SLOWING:
			return "wait for the cruise drive to slow down"
		TimeWarp.Block.TURNING:
			return "%sstop turning (%s)" % [how, _key_name(KEY_C)]
		TimeWarp.Block.ENEMY:
			return "an enemy is near"
		TimeWarp.Block.TOO_CLOSE:
			return "too close to %s" % warp.block_planet.name
	return ""


# Shows a line for a while, where time warp's messages go: such as which ship this
# is, at the start.
func show_notice(text: String) -> void:
	_warp_message = text
	_warp_message_left = NOTICE_SECONDS


func _draw_warp(delta: float) -> void:
	var warp := _ship.time_warp()
	if warp.take_dropped():
		_warp_message = "Time back to normal: " + _warp_block_text()
		_warp_message_left = WARP_MESSAGE_SECONDS
	_warp_message_left = maxf(_warp_message_left - delta, 0.0)
	var lines := PackedStringArray()
	if warp.factor() > 1:
		lines.append("TIME x%d   %s slower, %s faster" % [warp.factor(), _key_sign(KEY_COMMA),
				_key_sign(KEY_PERIOD)])
	if _warp_message_left > 0.0:
		lines.append(_warp_message)
	_warp_label.text = "\n".join(lines)


# Through the door of a landed ship to the ground outside it.
func _go_out() -> void:
	if not _interior.can_exit(_character.position) or not _ship.step_out():
		return
	_on_planet = _ship.get_state().landed_on
	_aboard.drop_held()  # it stays aboard
	_throttle = 0.0
	var state := _ship.get_state()
	if _landed_ground == null:
		_landed_ground = LocalGround.around(_on_planet, state.x, state.y, state.z, state.orientation,
				-_ship.get_limits().ground_clearance, _ship.get_limits().draft)
	var ground := _landed_ground
	_outdoors.set_ground(ground)
	if not _solid.is_built():
		_solid.build(_places, state)
	var door := _ship.door_outside()
	# On the ground there, or floating where it is out of one's depth.
	var feet := maxf(ground.height_at(door.x, door.y) + 0.05, ground.water_at(door.x, door.y) - Surface.SWIM_DEPTH)
	_character.go_outside(Vector3(door.x, feet, door.y), _on_planet, ground)
	_outdoors.set_floats(_ship.hull, _ship.floats_open())
	_loose.set_up(_on_planet, ground)
	_gun.set_up(_on_planet, ground)
	_update_view()


# Takes away what was put out beside a landed ship.
func _clear_outside() -> void:
	_loose.clear()
	_gun.clear_outside()
	_solid.clear()


func _can_get_in() -> bool:
	return Surface.can_get_in(Vector2(_character.position.x, _character.position.z), _ship.door_outside())


# Asks an outpost's airlock for the other side, or to come to this one.
func _use_airlock() -> void:
	var found := _solid.airlock_by(_character.position)
	if not found.is_empty():
		var lock: Airlock = found[0]
		lock.ask(lock.side_for(found[1]))


func _get_in() -> void:
	if not _ship.get_in(_character.position.x, _character.position.z):
		return
	if not _loose.put_down(_character):  # it stays outside
		_loose.discard_held()
	_on_planet = null
	_character.go_inside(_ship.layout.entry + Vector3(0.0, 0.01, 0.0))
	_update_view()


# Q draws or puts away the gun, 1 and 2 choose it. Returns whether the key was
# one of those. Drawing lets go of what is held.
func _gun_key(code: Key, hands: Hands) -> bool:
	if code == KEY_Q:
		if not _relations.looks.carries_gun():
			show_notice("The gun is aboard, in the wardrobe (%s)" % _key_name(KEY_I))
			return true
		# The hands must be empty first; there may be no room to put it down.
		if _character.swimming:
			show_notice("Your hands are busy swimming")
			return true
		if not _gun.drawn and not hands.put_down(_character):
			return true
		_draw_gun(not _gun.drawn)
	elif code == KEY_1 or code == KEY_2:
		_gun.select(code - KEY_1)
	else:
		return false
	return true


# Draws the gun or puts it in its holster, as others will see it (Looks). A
# gun left aboard (the wardrobe) stays away.
func _draw_gun(out: bool) -> void:
	var looks := _relations.looks
	var carried := looks.carries_gun() and not _gun.weapons.is_empty()
	_gun.draw(out and carried, _character)
	if carried:
		looks.weapon = Looks.Weapon.DRAWN if _gun.drawn else Looks.Weapon.HOLSTERED
	else:
		looks.weapon = Looks.Weapon.NONE
	_weapon_seen = looks.weapon


# Keeps the gun and what others see of it together. A conversation can put the
# gun away (the "holster" effect): the gun follows. Otherwise what is seen
# follows the gun.
func _update_gun() -> void:
	var looks := _relations.looks
	if looks.weapon != _weapon_seen:
		_draw_gun(looks.weapon == Looks.Weapon.DRAWN)
	elif _gun.drawn != (looks.weapon == Looks.Weapon.DRAWN):
		_draw_gun(_gun.drawn)


# A click: fires the gun if it is drawn, else throws what is held.
func _throw() -> void:
	if _gun.drawn and not _sitting() and _ship.docked_at == null:
		if _ship.time_warp().factor() > 1:
			_say_no_firing()  # the shot could not be followed
			return
		var recoil: Variant = _gun.fire(_character, _ship, _on_planet)
		if recoil != null:
			_character.kick(recoil)
		return
	if _on_planet != null:
		_loose.throw(_character)
	elif not _sitting() and _ship.docked_at == null:
		_aboard.throw(_character)


func _draw_map() -> void:
	_map.visible = _map_open and _seated and _ship.docked_at == null
	if _map.visible:
		_map.show_state(_ship.get_state(), _planets, _colors, _portals)


# In the pilot's seat or not.
func _set_seated(seated: bool) -> void:
	if seated:
		_leave_gun()
	_seated = seated
	_character.active = not _sitting()
	_update_view()


# At the seat of a cannon (its number), or at none (-1).
func _set_gunner(cannon: int) -> void:
	_leave_gun()
	if cannon >= 0 and cannon < _ship.gunnery().turrets.size():
		_seated = false
		_gunner = cannon
		_ship.man_cannon(cannon)
		_gun_look = _turret().barrel
		_aim_gun_camera()
	_character.active = not _sitting()  # walking again, it takes the mouse
	if _gunner >= 0:
		_capture_mouse(true)  # after the character has let it go
	_update_view()


# Left alone, a cannon turns back to the way it faces.
func _leave_gun() -> void:
	if _gunner >= 0:
		_ship.aim_cannon(_gunner, _ship.get_state().orientation * _turret().facing)
	_gunner = -1
	_ship.man_cannon(-1)


# In a seat, the pilot's or a gunner's: not walking.
func _sitting() -> bool:
	return _seated or _gunner >= 0


func _load_quests() -> QuestLog:
	var loaded := QuestLog.load_file(QUESTS)
	return loaded if loaded != null else QuestLog.new()


# Each enemy shot down since the last frame lowers the standing with its faction,
# and so raises it with that faction's enemies (Relations.shot_down), and is a
# fact. The ship's gunnery is made once, so its list only grows.
func _update_standings() -> void:
	var destroyed := _ship.gunnery().destroyed
	var crew: Array[String] = []  # aboard, they all see it
	for member in _crew.members:
		crew.append(member.character)
	for i in range(_destroyed_seen, destroyed.size()):
		_relations.shot_down(destroyed[i], crew)
		_facts.record(Facts.shot_down_fact(destroyed[i]))
	_destroyed_seen = destroyed.size()


# Says where those not at home are and who hears the player now, so that news
# of what the player does spreads from place to place (Relations, News). The
# crew are with the ship: at a place it has landed in, or a station it is
# docked at. People from the formula need no saying: they are at home. The
# crew are always with the player, so always met.
func _update_news() -> void:
	var state := _ship.get_state()
	var where: Dictionary[String, String] = {}
	var ship_at := "ship"
	# Every system's people, not only those of the one shown: news goes on there.
	var systems: Array[StarSystem] = []
	if _travel != null:
		systems = _travel.systems
	else:
		var only := StarSystem.new()
		only.places = _places
		only.stations = _stations
		systems.append(only)
	for system in systems:
		for place in system.places:
			var here := place.id if place.id != "" else "%s/%s" % [system.name, place.name]
			for resident in place.residents:
				if resident.number < 0:
					where[resident.character] = here  # written in, not from the formula
			if state.landed_on == place.body and place.distance(state.x, state.y, state.z) <= place.radius:
				ship_at = here
		for station in system.stations:
			var here := "station:%s/%s" % [system.name, station.name]
			if station.character != "":
				where[station.character] = here
			if _ship.docked_at == station:
				ship_at = here
	var earshot: Array[String] = []
	for member in _crew.members:
		where[member.character] = ship_at
		if _on_planet == null:
			earshot.append(member.character)  # aboard, the crew hear it all
	if _on_planet != null:
		earshot = _solid.within(_character.position, HEARING)
	_relations.earshot = earshot
	_relations.update_news(_ship.time_warp().elapsed, where)
	for member in _crew.members:
		_relations.meet(member.character)


# On landing, chooses again who is shown in the places of that planet, for this
# hour of game time (Place.show_people), while the player is still aboard: so
# nobody vanishes in front of them. The crew are not shown in the village.
func _update_shown_people() -> void:
	var landed := _ship.get_state().landed_on
	if landed == _landed_seen:
		return
	_landed_seen = landed
	if landed == null:
		return
	var hour := floori(_ship.time_warp().elapsed / 3600.0)
	var away: Array[String] = []
	for member in _crew.members:
		away.append(member.character)
	var changed := false
	for place in _places:
		if place.body != landed or place.people == null:
			continue
		var sought := _relations.knowledge.sought(place.id)
		if place.shown_hour != hour or place.shown_sought != sought:
			place.show_people(hour, away, sought)
			changed = true
	if not changed:
		return
	for system in _systems:
		for village in system.villages:
			village.update_people()
	if _solid.is_built():
		_solid.build(_places, _ship.get_state())


# Tells the player once when someone in the crew becomes unhappy, and lets those
# unhappy enough leave at the next stop (Crew.QUITS): landed or docked. For now
# they are home at once, as when sent home.
#
# Not while talking or at the wardrobe aboard; the station's panel, docked,
# does not count, or nobody would ever leave at a station.
func _update_crew_mood() -> void:
	var lines := PackedStringArray()
	var stopped := _ship.get_state().landed_on != null or _ship.docked_at != null
	var leaving: Array[Resident] = []
	if stopped and not _talking and not _dressing:
		leaving = _crew.quitting(_relations)
	for member in _crew.members:
		var id := member.character
		if member in leaving:
			lines.append("%s has left the crew%s" % [member.name, _because(id)])
			_unhappy_told.erase(id)
		elif not _crew.is_unhappy(member, _relations):
			_unhappy_told.erase(id)
		elif not _unhappy_told.has(id):
			_unhappy_told[id] = true
			lines.append("%s is unhappy with you%s" % [member.name, _because(id)])
	for member in leaving:
		_crew.leave(member)
	if not lines.is_empty():
		show_notice("\n".join(lines))


# ": you shot down one of our ships", or "" when no one thing weighs most.
func _because(character: String) -> String:
	var worst := _relations.worst_reason(character)
	return "" if worst == "" else ": " + worst


# Tells the player of a promise about to run out, or broken, at normal speed.
func _update_promises() -> void:
	var notices := _relations.update_promises()
	if not notices.is_empty():
		_ship.time_warp().stop()
		show_notice("\n".join(notices))


# Says what the facts recorded since the last frame did to the quests.
func _update_quests() -> void:
	var news := _quests.news(_facts)
	if not news.is_empty():
		show_notice("\n".join(news))


# Stops the game and opens the pause menu (pause_menu.gd), with its crew,
# people, quests and factions pages.
func pause() -> void:
	_captured_before_pause = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	# The pilot flies while the AI pilot has the helm and the player is not in the seat.
	var flying := _crew.pilot() != null and _ship.ai_pilot().on and not _seated
	_pause_menu.open(_crew.roster(_gunner, flying, _relations), _quests_lines(),
			_relations.standings_page(), _relations.knowledge.page(_relations.cast))


# The quests page: the promises still to keep, then the quests.
func _quests_lines() -> PackedStringArray:
	var lines := _relations.promises.page(_relations.cast, _relations.news.now)
	if not lines.is_empty():
		lines.append("")
	lines.append_array(_quests.page(_facts))
	return lines


func _resumed() -> void:
	if _captured_before_pause:
		_capture_mouse(true)


func _capture_mouse(captured: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


# The pilot, looking from outside, turns the view round the ship by dragging
# with the left button held. Not at a cannon, in the cockpit or on foot.
func _drag_outside_view(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion == null or not (_seated and _outside) or motion.button_mask & MOUSE_BUTTON_MASK_LEFT == 0:
		return
	_outside_view.drag(motion.relative)
	_place_outside_camera()


# The outside view: as far from the ship as its size asks, a little above and
# behind, then turned round the ship's centre as the pilot dragged it.
func _place_outside_camera() -> void:
	var turned := _outside_view.rotation()
	_outside_camera.position = turned * (OUTSIDE_VIEW * _ship.hull.reach * OUTSIDE_REACHES)
	_outside_camera.basis = turned * _outside_rest


func _update_view() -> void:
	var outside := (_seated and _outside) or _gunner >= 0
	_exterior.visible = outside or _on_planet != null
	_interior.visible = not _exterior.visible
	if _gunner >= 0:
		_gun_camera.make_current()
	elif outside:
		_outside_camera.make_current()
	elif _seated:
		_interior.seat_camera.make_current()
	else:
		_character.camera.make_current()


func _turn_world() -> void:
	_world.basis = Basis(_ship.get_state().orientation.inverse())


func _dock() -> void:
	if not _ship.dock():
		return
	_throttle = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # for the buttons
	var station := _ship.docked_at
	_facts.record(Facts.station_fact(station.name))
	_talk_screen.open("Docked at %s  (%s to undock)" % [station.name, _key_name(KEY_F)],
			_dialogue_of(station.character), _relations, _facts, "Undock")


func _undock() -> void:
	_talk_screen.close()
	_ship.undock()


# Who E would talk to now, or null.
func _resident_to_talk_to() -> Resident:
	if _on_planet == null:
		return null
	return _solid.resident_to_talk_to(_character.position, _character.is_on_floor(), _loose.held == null)


# Who of the crew E would talk to aboard now, or null.
func _member_to_talk_to() -> Resident:
	if _on_planet != null or _sitting():
		return null
	return _crew_view.member_to_talk_to(_character.position, _character.is_on_floor(), _aboard.held == null)


func _start_talk(resident: Resident) -> void:
	_talking = true
	_character.active = false  # stands still, and the mouse is free for the replies
	_crew.places = _places
	_talk_screen.open("Talking  (%s to leave)" % _key_name(KEY_E),
			_dialogue_of(resident.character), _relations, _facts, "Leave", _crew, resident)


# The conversation of someone in the cast, or null if there is none to be had.
func _dialogue_of(character: String) -> Dialogue:
	return Dialogue.for_character(_relations.cast.find(character))


# Sends the crew to their posts (Crew.posts): the gunners make their cannons
# fire on their own, and the pilot lets the ship be flown for the player. Draws
# them there, or standing by, and those who left back where they live, once that
# has changed.
func _update_crew() -> void:
	var cannons := _ship.gunnery().turrets.size()
	_crew.cannons = cannons
	var posts := _crew.posts(_gunner)
	var crewed: Array[bool] = []
	for someone in posts:
		crewed.append(someone != null)
	_ship.set_crewed(crewed)
	var pilot := _crew.pilot()
	_ship.pilot_aboard = pilot != null
	var at_helm := pilot if pilot != null and _ship.ai_pilot().on and not _seated else null
	var seen := [_crew.version, posts, at_helm]
	if seen == _crew_seen:
		return
	var moved_home: bool = _crew_seen.is_empty() or _crew_seen[0] != _crew.version
	_crew_seen = seen
	var seated: Array[Resident] = []
	var seats: Array[Vector3] = []
	var facing: Array[Vector3] = []
	for i in mini(posts.size(), _ship.layout.gun_seats.size()):
		if posts[i] != null:
			seated.append(posts[i])
			seats.append(_ship.layout.gun_seats[i])
			facing.append(_ship.layout.gun_facing[i])
	if at_helm != null:
		seated.append(at_helm)
		seats.append(_ship.layout.seat)
		facing.append(Vector3.FORWARD)
	var standing: Array[Resident] = []
	for someone in _crew.members:
		if not seated.has(someone):
			standing.append(someone)
	_crew_view.show_crew(standing, _ship.layout.standing_spots(), seated, seats, facing)
	if not moved_home:
		return
	for system in _systems:
		for village in system.villages:
			village.update_people()
	if _solid.is_built():
		_solid.build(_places, _ship.get_state())


# Aboard, the clothes and the gun: they are kept on the ship.
func _open_wardrobe() -> void:
	_dressing = true
	_draw_gun(false)
	_character.active = false  # stands still, and the mouse is free for the buttons
	_wardrobe_screen.open("Wardrobe  (%s to close)" % _key_name(KEY_I), Wardrobe.shared(), _relations.looks)


func _close_wardrobe() -> void:
	if not _dressing:
		return
	_dressing = false
	_wardrobe_screen.close()
	_character.active = true


# The button of the talk panel, or the key.
func _leave_talk() -> void:
	if not _talking:
		_undock()
		return
	_talking = false
	_talk_screen.close()
	_character.active = true


# -1, 0 or 1. Physical keys keep the same positions on any keyboard layout.
func _axis(negative: Key, positive: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))


# What is printed on that key with the player's layout (such as Z for W on AZERTY).
func _key_name(physical: Key) -> String:
	if DisplayServer.get_name() == "headless":
		return OS.get_keycode_string(physical)
	return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(physical))


# Like _key_name, but a punctuation key as its sign: ";" rather than "Semicolon".
func _key_sign(physical: Key) -> String:
	if DisplayServer.get_name() == "headless":
		return _key_name(physical)
	var code := DisplayServer.keyboard_get_keycode_from_physical(physical)
	return String.chr(code) if code > KEY_SPACE and code < 127 else OS.get_keycode_string(code)


# From the ship to a planet's centre. Subtracted in double precision first.
func _offset_to(planet: Planet) -> Vector3:
	var state := _ship.get_state()
	return Vector3(planet.x - state.x, planet.y - state.y, planet.z - state.z)


func _build_system(system_name: String, planets: Array[Planet], stations: Array[Station],
		portals: Array[Portal], places: Array[Place]) -> SystemMeshes:
	var built := SystemMeshes.new()
	var look: Dictionary = SYSTEM_LOOKS.get(system_name, {})
	built.colors.assign(look.get("bodies", PLANET_COLORS))
	built.light = look.get("light", _sun.light_color)
	_world.add_child(built.root)
	_add_planets(built, planets)
	_add_stations(built, stations)
	for portal in portals:
		var view := PortalView.new(portal)
		built.root.add_child(view)
		built.portals.append(view)
	for place in places:
		var village := VillageView.new(place)
		built.root.add_child(village)
		built.villages.append(village)
	return built


func _add_planets(built: SystemMeshes, planets: Array[Planet]) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = SPHERE_SEGMENTS
	sphere.rings = SPHERE_RINGS
	for i in planets.size():
		var color := built.colors[i % built.colors.size()]
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		if planets[i].parent == null:
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED  # the sun glows
		var own := sphere
		if planets[i].radius > LARGE_RADIUS:
			own = sphere.duplicate()
			own.radial_segments = LARGE_SPHERE_SEGMENTS
			own.rings = LARGE_SPHERE_RINGS
		var mesh := MeshInstance3D.new()
		mesh.mesh = own
		mesh.material_override = material
		if planets[i].parent != null and planets[i].biomes != "":
			# Biomes, worked out for each pixel, with weak patches over them.
			var map := BiomeMap.make(BiomeRules.shared(), planets[i].biomes, planets[i].radius,
					Vector3(planets[i].axis_x, planets[i].axis_y, planets[i].axis_z), planets[i].surface_gravity)
			_height_maps[planets[i]] = map
			mesh.mesh = BiomeLook.patched(own, BiomeLook.HALF, 0.6)
			mesh.material_override = BiomeLook.material(map, BiomeRules.shared(), _pole_turn(planets[i]),
					Vector3.ZERO, planets[i].radius)
		elif planets[i].parent != null:
			# Patches, so that its spin can be seen.
			mesh.mesh = BiomeLook.patched(own, color)
			material.vertex_color_use_as_albedo = true
			material.vertex_color_is_srgb = true  # the same shade as a plain colour
			material.albedo_color = Color.WHITE
		built.root.add_child(mesh)
		built.planets.append(mesh)
		if planets[i].atmosphere_height > 0.0:
			var haze := ShaderMaterial.new()
			haze.shader = Haze
			haze.render_priority = -2  # over the stars, under the clouds and all glass
			haze.set_shader_parameter("surface",
					planets[i].radius / (planets[i].radius + planets[i].atmosphere_height))
			var shell := MeshInstance3D.new()
			shell.mesh = own
			shell.material_override = haze
			built.root.add_child(shell)
			built.haze[i] = shell


func _draw_planets() -> void:
	for i in _planets.size():
		var offset := _offset_to(_planets[i])
		var distance := offset.length()
		if distance == 0.0:
			continue
		var ratio := ViewMath.drawn_distance(distance) / distance
		_planet_meshes[i].position = offset * ratio
		_planet_meshes[i].basis = _spin_basis(_planets[i]) * _pole_turn(_planets[i]) \
				* Basis.from_scale(Vector3.ONE * (_planets[i].radius * ratio))
		if _haze_meshes.has(i):
			var shell := _haze_meshes[i]
			var top := _planets[i].radius + _planets[i].atmosphere_height
			shell.position = _planet_meshes[i].position
			shell.scale = Vector3.ONE * (top * ratio)
			# Inside the air, the sky takes over little by little.
			var strength := clampf((distance - _planets[i].radius) / _planets[i].atmosphere_height, 0.0, 1.0)
			var haze := shell.material_override as ShaderMaterial
			haze.set_shader_parameter("strength", strength)
			haze.set_shader_parameter("sun_direction", _sun.global_basis.z.normalized())
			shell.visible = strength > 0.0


# Planets' heights on or not: solid (Planet.set_ground()), and drawn, near the
# ship (ground.gd) and on the spheres from afar, places on their terraces. On
# from the start, for good; off only for tests that want plain spheres.
func show_heights(on: bool) -> void:
	# What stands outside a landed ship stood on the ground as it was.
	if on != _ground.heights:
		_clear_outside()
		_landed_ground = null
	_ground.heights = on
	for planet in _planets:
		if planet.biomes == "":
			continue
		if on and not _height_maps.has(planet):
			_height_maps[planet] = BiomeMap.make(BiomeRules.shared(), planet.biomes, planet.radius,
					Vector3(planet.axis_x, planet.axis_y, planet.axis_z), planet.surface_gravity)
		planet.set_ground(_height_maps[planet] if on else null)
	for planet in _planets:
		Place.lay_terraces(planet, _places)  # its places stand on their terraces, or at 0 m
	for i in _planets.size():
		var look := _planet_meshes[i].material_override as ShaderMaterial
		if look != null:
			BiomeLook.show_terraces(look, _planets[i].terraces)
			var segments := SPHERE_SEGMENTS if _planets[i].radius <= LARGE_RADIUS else LARGE_SPHERE_SEGMENTS
			BiomeLook.show_heights(look, on, on, TAU * _planets[i].radius / segments)


# The sphere's poles on the spin axis (see biome_look.gd).
func _pole_turn(planet: Planet) -> Basis:
	return BiomeLook.pole_turn(Vector3(planet.axis_x, planet.axis_y, planet.axis_z))


func _spin_basis(planet: Planet) -> Basis:
	return Basis(Vector3(planet.axis_x, planet.axis_y, planet.axis_z).normalized(), planet.spin_angle)


# The light comes from where the sun is: the body that orbits nothing.
func _aim_sunlight() -> void:
	for planet in _planets:
		if planet.parent != null:
			continue
		var toward := _offset_to(planet).normalized()
		if toward != Vector3.ZERO:
			var up := Vector3.UP if absf(toward.y) < 0.99 else Vector3.RIGHT
			_sun.basis = Basis.looking_at(-toward, up)  # light travels along -Z
			_far_sun.basis = _sun.basis
		return


# Close to a planet, a detailed surface replaces its sphere.
func _draw_ground() -> void:
	var state := _ship.get_state()
	var planet := state.nearest_planet(_planets)
	var index := _planets.find(planet)
	var color := _colors[maxi(index, 0) % _colors.size()]
	# The sun has no ground to draw.
	var shown := _ground.update(planet if planet != null and planet.parent != null else null,
			color, state.x, state.y, state.z)
	for i in _planet_meshes.size():
		_planet_meshes[i].visible = not (shown and i == index)
		# In its air, until its ground is ready, the sphere is what is near the
		# ship: in the same light, which its clouds' shadows allow for.
		var near := i == index and planet.altitude(state.x, state.y, state.z) < planet.atmosphere_height
		_planet_meshes[i].layers = 1 if near else FAR_LAYER
	# The ground is at its true distance, so its air must be too, or the glow
	# would be painted over it.
	if shown and _haze_meshes.has(index):
		var shell := _haze_meshes[index]
		shell.position = _offset_to(planet)
		shell.scale = Vector3.ONE * (planet.radius + planet.atmosphere_height)
	_dust_instance.visible = planet == null \
			or state.height_above(planet, _ship.get_limits()) > DUST_MIN_HEIGHT


# Inside an atmosphere the sky turns from black to blue on the way down.
func _draw_sky() -> void:
	var state := _ship.get_state()
	var color := _space_color
	var stars := 1.0
	for planet in _planets:
		var altitude := planet.altitude(state.x, state.y, state.z)
		if altitude < planet.atmosphere_height:
			var up := -_offset_to(planet).normalized()
			# The sun's light travels along its -Z, so +Z points at the sun.
			var daylight := clampf(up.dot(_sun.basis.z) * 4.0 + 0.5, NIGHT_LIGHT, 1.0)
			var amount := 1.0 - clampf(altitude / planet.atmosphere_height, 0.0, 1.0)
			color = color.lerp(SKY_COLOR, amount * daylight)
			stars *= 1.0 - clampf(amount * daylight * 2.0, 0.0, 1.0)  # gone well before noon blue
	_environment.background_color = color
	_ground.sky = color
	for mesh in _planet_meshes:
		BiomeLook.show_sky(mesh.material_override as ShaderMaterial, color)
	_stars.set_strength(stars)


# The clouds of the planet below, over the whole screen.
func _draw_clouds() -> void:
	var state := _ship.get_state()
	var planet := state.nearest_planet(_planets)
	var clouds: Dictionary = {}
	if planet != null and planet.biomes != "":
		clouds = BiomeRules.shared().worlds[planet.biomes].get("clouds", {})
	# At their true distance with the ground, as small and near as the sphere without.
	var distance := _offset_to(planet).length() if planet != null else 0.0
	var drawn := 1.0 if _ground.visible or distance == 0.0 else ViewMath.drawn_distance(distance) / distance
	var shaded := _ground.shaded_looks()
	var sphere := _planet_meshes[_planets.find(planet)].material_override as ShaderMaterial if planet != null else null
	if sphere != null:
		shaded.append(sphere)
	# Everything is in the shade of the clouds over the ship: near it all that is
	# lit is. What is in the clouds' shadow by itself (the ground) allows for it.
	# And in the planet's own shadow at night, when all one sees of it is too.
	_clouds.sunlit = Sunlight.at(_planets, state.x, state.y, state.z)
	_sun.light_energy = _sunlight * (1.0 - _clouds.shade) * _clouds.sunlit
	_clouds.update(planet, clouds, _height_maps.get(planet), state.x, state.y, state.z,
			_ship.time_warp().elapsed, drawn, _world.global_basis, _sun.global_basis.z.normalized(), SKY_COLOR, NIGHT_LIGHT, shaded)
	if sphere != null and _planet_meshes[_planets.find(planet)].layers == FAR_LAYER:
		sphere.set_shader_parameter("cloud_sunlit", 1.0)  # by _far_sun, which nothing dims
		sphere.set_shader_parameter("cloud_dimmed", 0.0)


# The rain or snow round the camera.
func _draw_rainfall(delta: float) -> void:
	var state := _ship.get_state()
	var planet := state.nearest_planet(_planets)
	var camera := get_viewport().get_camera_3d()
	if planet == null or camera == null:
		_rainfall.visible = false
		return
	var to_scene := _world.global_basis * _spin_basis(planet)
	var own := planet.turned(state.x - planet.x, state.y - planet.y, state.z - planet.z, -planet.spin_angle)
	var up := -(_world.global_basis * _offset_to(planet)).normalized()
	var light := clampf(up.dot(_sun.global_basis.z) * 4.0 + 0.5, NIGHT_LIGHT, 1.0) * (1.0 - 0.3 * _clouds.shade)
	_rainfall.update(_clouds.raining, _clouds.snowing, _clouds.rain_way, own, to_scene, _ship.global_transform,
			camera.global_position, light, delta)


# Holding the right button looks through a glass, from wherever one looks.
func _zoom() -> void:
	var zoom := ZOOM if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and _ship.docked_at == null \
			and not _talking and not _dressing and not _map.visible else 1.0
	var view := 2.0 * rad_to_deg(atan(tan(deg_to_rad(VIEW / 2.0)) / zoom))
	for camera: Camera3D in [_outside_camera, _interior.seat_camera, _character.camera, _gun_camera]:
		camera.fov = view
	_character.zoom = zoom


# A ring around a hub: a placeholder shape.
func _add_stations(built: SystemMeshes, stations: Array[Station]) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.75, 0.78, 0.8)
	var ring := TorusMesh.new()
	ring.inner_radius = 50.0
	ring.outer_radius = 65.0
	var hub := BoxMesh.new()
	hub.size = Vector3(20, 60, 20)
	for station in stations:
		var node := Node3D.new()
		for shape: Mesh in [ring, hub]:
			var part := MeshInstance3D.new()
			part.mesh = shape
			part.material_override = material
			node.add_child(part)
		built.root.add_child(node)
		built.stations.append(node)


func _draw_stations() -> void:
	var state := _ship.get_state()
	for i in _stations.size():
		var station := _stations[i]
		var offset := Vector3(station.x - state.x, station.y - state.y, station.z - state.z)
		var distance := offset.length()
		var ratio := 1.0 if distance == 0.0 else ViewMath.drawn_distance(distance) / distance
		_station_meshes[i].position = offset * ratio
		_station_meshes[i].scale = Vector3.ONE * ratio


func _draw_portals() -> void:
	var state := _ship.get_state()
	for i in _portals.size():
		var portal := _portals[i]
		var offset := Vector3(portal.x - state.x, portal.y - state.y, portal.z - state.z)
		var distance := offset.length()
		var ratio := 1.0 if distance == 0.0 else ViewMath.drawn_distance(distance) / distance
		_portal_views[i].place(offset * ratio, ratio)


# Places are only seen from near, so they are drawn where they are.
func _draw_villages(delta: float) -> void:
	var state := _ship.get_state()
	var rained := _clouds.wet_maps != _wet_maps
	_wet_maps = _clouds.wet_maps
	for i in _places.size():
		var place := _places[i]
		# Subtracted in double precision first.
		var offset := Vector3(place.x - state.x, place.y - state.y, place.z - state.z)
		var seen := _village_views[i].visible
		_village_views[i].show_at(offset, place.frame())
		if not _village_views[i].visible:
			continue
		if rained or not seen:
			_village_views[i].set_wet(_wet_at(place), not seen)
		_village_views[i].show_wet(_environment.background_color, _village_views[i].global_transform, delta)


# How wet the rain has left a place.
func _wet_at(place: Place) -> float:
	var state := _ship.get_state()
	var planet := state.nearest_planet(_planets)
	if planet == null or planet.biomes == "":
		return 0.0
	var own := planet.turned(place.x - planet.x, place.y - planet.y, place.z - planet.z, -planet.spin_angle)
	return _clouds.wet_over(Vector3(own[0], own[1], own[2]), planet, BiomeRules.shared().worlds[planet.biomes].get("clouds", {}))


func _add_dust() -> void:
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.5
	_dust.transform_format = MultiMesh.TRANSFORM_3D
	_dust.mesh = cube
	_dust.instance_count = DUST_COUNT

	var random := RandomNumberGenerator.new()
	random.seed = 1
	for i in DUST_COUNT:
		_dust_points.append(Vector3(
			random.randf_range(-DUST_RANGE, DUST_RANGE),
			random.randf_range(-DUST_RANGE, DUST_RANGE),
			random.randf_range(-DUST_RANGE, DUST_RANGE)))

	_dust_instance.multimesh = _dust
	_world.add_child(_dust_instance)


# The dust stays in a box around the ship: a speck leaving one side comes back
# on the other.
func _draw_dust(delta: float) -> void:
	var state := _ship.get_state()
	var v := state.relative_velocity(_planets)
	# In time warp the ship covers that much more ground each second.
	var velocity := (Vector3(v[0], v[1], v[2]) * _ship.time_warp().factor()).limit_length(DUST_MAX_SPEED)
	_dust_offset = _wrapped(_dust_offset - velocity * delta)
	for i in DUST_COUNT:
		var point := _wrapped(_dust_points[i] + _dust_offset)
		var size := Basis.IDENTITY if point.length() > DUST_CLEARANCE else Basis.from_scale(Vector3.ZERO)
		_dust.set_instance_transform(i, Transform3D(size, point))


func _wrapped(point: Vector3) -> Vector3:
	return Vector3(
		wrapf(point.x, -DUST_RANGE, DUST_RANGE),
		wrapf(point.y, -DUST_RANGE, DUST_RANGE),
		wrapf(point.z, -DUST_RANGE, DUST_RANGE))


func _draw_hud() -> void:
	var speed := _ship.get_state().relative_speed(_planets)
	_label.text = "Throttle %d%%   Speed %s/s   Cruise %s\nUp/Down arrows throttle, %s stop, Space cruise, %s target, %s dock, %s assist\n%s/%s yaw, %s/%s roll, %s/%s nose up/down, Shift/Ctrl thrust up/down, %s stop turning" % [
		roundi(_throttle * 100.0), _distance_text(speed), "ON" if _ship.cruising else "off",
		_key_name(KEY_X), _key_name(KEY_T), _key_name(KEY_F), _key_name(KEY_G),
		_key_name(KEY_A), _key_name(KEY_D), _key_name(KEY_Q), _key_name(KEY_E),
		_key_name(KEY_S), _key_name(KEY_W), _key_name(KEY_C),
	]
	_label.text += "\n%s cockpit or outside view, %s stand up, M map, time %s slower %s faster, hold right button to zoom" % [
		_key_name(KEY_V), _key_name(KEY_R), _key_sign(KEY_COMMA), _key_sign(KEY_PERIOD)]
	if _outside:
		_label.text += ", drag with left button to look around"
	if _map.visible:
		# The keys give way to the map's own.
		_label.text = "%s\nM close the map, N %s" % [_label.text.get_slice("\n", 0),
				"zoom in" if _map.wide else "whole system"]
	_label.text += "\n" + _gravity_text()
	var reference := _ship.get_state().reference_body(_planets)
	if reference == null:
		for planet in _planets:
			if planet.parent == null:
				reference = planet
	if reference != null:
		_label.text += "\nSpeeds are relative to %s%s" % [reference.name, _frame_text()]
	_label.text += "\n" + _landing_text()
	_label.text += _turning_text()
	_label.text += _orbit_text()
	if _on_planet != null:
		_label.text = _surface_text()
	elif _gunner >= 0:
		_label.text = "At cannon %d of %d: the mouse aims (Escape frees it), %s stand up, hold right button to zoom, time %s slower %s faster" % [
			_gunner + 1, _ship.gunnery().turrets.size(), _key_name(KEY_R), _key_sign(KEY_COMMA),
			_key_sign(KEY_PERIOD)] + _cannon_text()
	elif not _seated:
		_label.text = _walking_text(speed)
	elif not _map.visible:
		_label.text += "\n" + _generator_text() + _cannon_text()
	if _crew.text() != "":
		_label.text += "\n" + _crew.text()
	var quest := _quests.tracked(_facts)
	if quest != "":
		_label.text += "\n" + quest
	_label.text += "\n" + _relations.looks.text()
	if _on_planet != null and _on_planet.atmosphere_height <= 0.0 and not _solid.has_air(_character.position):
		_label.text += ", helmet on"
	var flying := _ship.docked_at == null
	_label.visible = flying
	_draw_marker(speed)
	_marker.visible = _marker.visible and flying and _seated and not _map.visible
	_draw_prompt()
	_crosshair.visible = _gun.drawn and not _sitting() and _ship.docked_at == null
	_draw_sight()


# A red flash for each hit, a strong one when the ship is destroyed.
func _watch_hull() -> void:
	var gunnery := _ship.gunnery()
	if gunnery.lost > _lost_seen:
		_flash.color = LOST_COLOR
		_flash.visible = true
	elif gunnery.health() < _hull_seen:
		_flash.color = HIT_COLOR
		_flash.visible = true
	_lost_seen = gunnery.lost
	_hull_seen = gunnery.health()


# What Gunnery.aim_at says of the enemy to aim at, or {} without an enemy: for a
# gunner, from the cannon, the one Gunnery.choose_enemy picks; for the pilot, the
# nearest.
func _enemy_aim() -> Dictionary:
	return _ship.gunnery().choose_enemy(_ship.get_state(), _planets, _gunner)


# The cannon at whose seat the player sits, or else the first. Only while the
# ship has one.
func _turret() -> Turret:
	return _ship.gunnery().turrets[maxi(_gunner, 0)]


# How far along the cannon the sight is: far off, or at the range of the lead, so
# that the two marks match when the aim is right.
func _sight_reach(aim: Dictionary) -> float:
	return maxf((aim["lead"] as Vector3).length(), 100.0) if aim.has("lead") else 10000.0


# The mouse turns the gunner's view, and so the way the cannon is asked to point,
# no further than its arc.
func _turn_gun_look(relative: Vector2) -> void:
	var look_speed := GUN_LOOK_SPEED * _gun_camera.fov / VIEW  # slower zoomed in
	# However fast the mouse, never more than the arc at once, or it would come
	# round the far side.
	var look := _gun_look.rotated(Vector3.UP, clampf(-relative.x * look_speed, -Turret.ARC, Turret.ARC))
	var right := look.cross(Vector3.UP)
	if not right.is_zero_approx():
		look = look.rotated(right.normalized(), clampf(-relative.y * look_speed, -Turret.ARC, Turret.ARC))
	_gun_look = _turret().within(look)


# The gunner looks out from just outside the cannon, the way it is asked to point,
# along the line of the sight, so that it stays in the middle.
func _aim_gun_camera() -> void:
	if _gunner < 0:
		return
	var turret := _turret()
	_gun_camera.position = turret.mouth + _gun_look * GUN_EYE_OUT
	_gun_camera.basis = Basis.looking_at(_gun_look, Vector3.UP)


# For the gunner: the sight where the cannon is asked to point, a mark where its
# barrel points now, how far it can turn, and help to aim at the enemy. For the
# pilot, only where the enemy is.
func _draw_sight() -> void:
	var camera := get_viewport().get_camera_3d()
	var flying := _ship.docked_at == null and camera != null
	var gunning := flying and _gunner >= 0
	var piloting := flying and _seated and not _map.visible
	_sight.visible = false
	_barrel_mark.visible = false
	if not gunning and not piloting:
		_aim_view.clear()
		return
	var aim := _enemy_aim()
	_aim_view.clear()
	if not aim.is_empty():
		_show_enemy_aim(camera, aim, gunning)
	if not gunning:
		return
	var turret := _turret()
	var reach := _sight_reach(aim)
	# The ship stands still in the scene, in its own axes.
	_place_mark(_sight, camera, turret.mouth + _gun_look * reach)
	_place_mark(_barrel_mark, camera, turret.mouth + turret.barrel * reach)
	_aim_view.show_ring(camera, turret.facing, Turret.ARC, reach, turret.mouth)


func _place_mark(mark: Label, camera: Camera3D, point: Vector3) -> void:
	mark.visible = not camera.is_position_behind(point)
	if mark.visible:
		mark.position = camera.unproject_position(point) - mark.size / 2.0


# The box or arrow on the enemy, and for a gunner the lead to aim at.
func _show_enemy_aim(camera: Camera3D, aim: Dictionary, lead: bool) -> void:
	var turn := _ship.get_state().orientation.inverse()
	var lead_point: Variant = null
	if lead and aim.has("lead"):
		lead_point = _turret().mouth + turn * (aim["lead"] as Vector3)  # from the muzzle
	var closing: float = aim["closing"]
	_aim_view.show_aim(camera, turn * (aim["offset"] as Vector3), lead_point,
			"%s  %s %d m/s" % [_distance_text(aim["distance"]),
			"closing" if closing >= 0.0 else "leaving", roundi(absf(closing))])


# The cannon, its target and its latest shell. Starts with a line break.
func _cannon_text() -> String:
	var gunnery := _ship.gunnery()
	if gunnery.weapon == null:
		return ""
	if not gunnery.armed():
		return "
No cannon. Your hull %d%%" % ceili(gunnery.health() * 100.0)
	var state := _ship.get_state()
	var recoil := gunnery.weapon.recoil_speed(state.mass)
	var how := "hold click to fire" if _gunner >= 0 else "sit at one to fire"
	var text := "\nCannon: %s (%s kg at %d m/s, each shot pushes you back %.2f m/s), %s new target, %s add an enemy" % [
		how, String.num(gunnery.weapon.projectile_mass, 2).trim_suffix(".0"), roundi(gunnery.weapon.muzzle_speed),
		recoil, _key_name(KEY_B), _key_name(KEY_K)]
	text += "\nYour hull %d%%" % ceili(gunnery.health() * 100.0)
	var ai := _ship.ai_pilot()
	var pilot := _crew.pilot()
	if pilot == null:
		text += "\nNo pilot aboard: nobody flies when you leave the seat"
	else:
		text += "\nPilot %s: %s (%s from the pilot's seat)" % [pilot.name,
				"at the helm, " + ai.doing_text() if ai.on else "standing by", _key_name(KEY_P)]
	if _crew.gunners().is_empty():
		text += "\nNo gunner aboard: a cannon fires only while you sit at it"
	else:
		var posts := _crew.posts(_gunner)
		text += "\nGunners %s (%s from the pilot's seat)%s" % ["fire at will" if gunnery.auto else "hold fire",
				_key_name(KEY_J), "" if posts.any(func(someone: Resident) -> bool: return someone != null)
				else ": standing by, the cannon is yours" if _gunner >= 0 else ": standing by"]
		for i in posts.size():
			if posts[i] != null:
				text += "\nCannon %d: %s%s" % [i + 1, posts[i].name,
						", working at the enemy" if gunnery.engaged(i) else ""]
	if gunnery.fired > 0:
		text += "\nFired %d: %.2f m/s of recoil in all" % [gunnery.fired, gunnery.fired * recoil]
	var target := gunnery.target
	if target != null:
		var away := Vector3(target.x - state.x, target.y - state.y, target.z - state.z)
		var moving := Vector3(target.vx - state.vx, target.vy - state.vy, target.vz - state.vz)
		text += "\nTarget %s away, moving at %.1f m/s from you" % [_distance_text(away.length()), moving.length()]
	# The nearest few; the rest are only counted.
	var near: Array[Dictionary] = []
	for enemy in gunnery.enemies:
		var aim := gunnery.aim_at(state, enemy.ship, _planets)
		aim["health"] = enemy.health()
		near.append(aim)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["distance"] < b["distance"])
	for aim: Dictionary in near.slice(0, ENEMIES_LISTED):
		var closing: float = aim["closing"]
		text += "\nEnemy %s away, %s at %d m/s, hull %d%%" % [_distance_text(aim["distance"]),
				"closing" if closing >= 0.0 else "moving away", roundi(absf(closing)),
				ceili((aim["health"] as float) * 100.0)]
	if near.size() > ENEMIES_LISTED:
		text += "\nand %d more" % (near.size() - ENEMIES_LISTED)
	if not gunnery.shells.is_empty():
		text += "\n" + _shell_text(gunnery.shells[-1])
	if not gunnery.report.is_empty():
		text += "\n" + gunnery.report
	return text


func _shell_text(shell: Shell) -> String:
	var state := _ship.get_state()
	var away := Vector3(shell.x - state.x, shell.y - state.y, shell.z - state.z).length()
	var text := "Last shell: %s away after %s" % [_distance_text(away), Gunnery.time_text(shell.age)]
	var path := Gunnery.path_of(shell, _planets)
	if path.is_empty():
		return text
	var planet: Planet = path["planet"]
	var lowest: float = path["lowest"] - planet.radius
	match path["end"]:
		"orbit":
			var highest: float = lowest
			if path.has("apoapsis"):
				highest = path["apoapsis"]["radius"] - planet.radius
			text += ", in orbit around %s: %s to %s up, once round in %s" % [planet.name,
					_distance_text(lowest), _distance_text(highest), Gunnery.time_text(path["period"])]
			if lowest < planet.atmosphere_height:
				text += " (dips into the air)"
		"ground":
			text += ", falling to %s: about %s to go" % [planet.name, Gunnery.time_text(path["ground"]["time"])]
		_:
			text += ", leaving %s" % planet.name
	return text


func _walking_text(speed: float) -> String:
	var landed := _ship.get_state().landed_on
	var where := "" if landed == null else "\nLanded on %s" % landed.name
	var moves := "%s %s %s %s walk" % [_key_name(KEY_W), _key_name(KEY_A), _key_name(KEY_S), _key_name(KEY_D)]
	if _character.on_ladder():
		moves += ", Space climb, Ctrl down"
	elif _character.walks_light():
		moves += ", Space jump"
	elif _character.is_floating():
		moves = "Push off with %s %s %s %s, Space up, Ctrl down; %s holds on" % [_key_name(KEY_W),
				_key_name(KEY_A), _key_name(KEY_S), _key_name(KEY_D), _key_name(KEY_C)]
	var text := "%s, mouse look, right button zoom, Esc free the mouse\nShip speed %s/s   Throttle %d%%   Cruise %s   Assist %s%s" % [
		moves, _distance_text(speed), roundi(_throttle * 100.0), "ON" if _ship.cruising else "off",
		"ON" if _ship.assisted else "OFF", where,
	]
	text += "\n%s\n%s take or put down, click to throw" % [_generator_text(), _key_name(KEY_E)]
	if _on_planet == null:
		text += ", %s wardrobe" % _key_name(KEY_I)
	return text + _gun_text() + _turning_text()


# Starts with a line break.
func _gun_text() -> String:
	var text := "\n%s draws the gun" % _key_name(KEY_Q)
	if not _relations.looks.carries_gun():
		text = "\nGun left aboard (%s wardrobe)" % _key_name(KEY_I)
	if _character.swimming:
		text = ""
	if _gun.drawn:
		var weapon := _gun.weapon()
		text = "\n%s: %d g at %d m/s, recoil %.2f m/s when floating. Click fires, 1 and 2 change, %s puts away" % [
			weapon.name.capitalize(), roundi(weapon.projectile_mass * 1000.0), roundi(weapon.muzzle_speed),
			weapon.recoil_speed(ObjectKind.PLAYER_MASS), _key_name(KEY_Q)]
	var flying := 0
	for shot in _gun.shots:
		if shot.done == 0.0 and shot.projectile.age > 2.0:
			flying += 1
			if flying == 1:
				text += "\nIn flight: %s away at %d m/s" % [_distance_text(shot.projectile.position().length()),
						roundi(shot.projectile.speed())]
	if not _gun.report.is_empty():
		text += "\n" + _gun.report
	return text


func _generator_text() -> String:
	if _ship.generator_on():
		return "Gravity generator ON (%s to switch)" % _key_name(KEY_H)
	return "Gravity generator OFF (%s): you feel %.2f g" % [_key_name(KEY_H), _ship.cabin_weight()]


func _surface_text() -> String:
	var air := "air" if _on_planet.atmosphere_height > 0.0 or _solid.has_air(_character.position) else "no air"
	var around := _solid.outpost_around(_character.position)
	var where := "Outside on %s" % _on_planet.name if around == null else "Inside %s" % around.name
	var room := _solid.room_around(_character.position)
	if room != "":
		where += ", %s" % room
	var text := "%s: gravity %.1f m/s2, %s" % [where, _on_planet.surface_gravity, air]
	text += "\n%s %s %s %s %s, mouse look, right button zoom, Esc free the mouse" % [
		_key_name(KEY_W), _key_name(KEY_A), _key_name(KEY_S), _key_name(KEY_D),
		"swim" if _character.swimming else "walk, Space jump"]
	if not _character.swimming:
		text += "\n%s take or put down, click to throw" % _key_name(KEY_E)
	if _loose.has_rack():
		text += ". Things to try are on the rack, to the right of where you came out"
	if _loose.held != null:
		var kind := _loose.held.kind
		text += "
Holding the %s: %s kg, weighs %.1f N here" % [kind.name, String.num(kind.mass, 2).trim_suffix(".0"),
				kind.weight(_on_planet.surface_gravity)]
	if _character.jump_time > 0.0:
		text += "\nLast jump: %.2f m high, %.1f s" % [_character.jump_height, _character.jump_time]
	if _gun.has_targets():
		text += "\nTargets stand behind where you came out, at 25, 50 and 100 m"
	text += _gun_text()
	var away := Vector2(_character.position.x, _character.position.z).length()
	text += "\nShip %d m away" % roundi(away)
	if away > Surface.RANGE - 1.0:
		text += ": as far as you may go"
	return text + _visit_text()


# The nearest place to visit in a town, and which way. Starts with a line
# break; empty where there is none.
func _visit_text() -> String:
	var nearest := _solid.nearest_sign(_character.position)
	if nearest.is_empty():
		return ""
	var to: Vector3 = nearest[1] - _character.position
	to.y = 0.0
	if to.length() < 3.0:
		return "\nHere: %s" % nearest[0]
	var facing := -_character.basis.z  # in the ship's frame, as its position
	var turn := rad_to_deg(Vector2(facing.x, facing.z).angle_to(Vector2(to.x, to.z)))
	var way := "ahead"
	if absf(turn) > 135.0:
		way = "behind you"
	elif absf(turn) > 30.0:
		way = "to your right" if turn > 0.0 else "to your left"
	return "\nNearest place to visit: %s, %d m %s" % [nearest[0], roundi(to.length()), way]


# Warns of a turn that will not stop by itself. Starts with a line break.
func _turning_text() -> String:
	var state := _ship.get_state()
	var rate := rad_to_deg(state.turn_speed())
	if _ship.assisted or _ship.cruising or state.drive_active or rate < TURN_SHOWN:
		return ""
	var how := "hold" if _seated else "sit down and hold"
	return "\nTurning %d deg/s: %s %s to stop" % [ceili(rate), how, _key_name(KEY_C)]


# Whether the speeds follow the turning ground of the planet below.
func _frame_text() -> String:
	var state := _ship.get_state()
	var planet := state.nearest_planet(_planets)
	if planet == null:
		return ""
	var share := planet.corotation(state.x, state.y, state.z)
	if share >= 1.0:
		return "'s turning ground"
	if share > 0.0:
		return " (%d%% following its spin)" % ceili(share * 100.0)
	return ""


# What a pilot needs to fly by hand around the planet pulling hardest.
func _gravity_text() -> String:
	var text := "Assist %s" % ("ON" if _ship.assisted else "OFF")
	var data := _ship.get_state().flight_data(_planets)
	if data.is_empty():
		return text
	var planet: Planet = data["planet"]
	text = "%s   %s gravity %.1f m/s2   For orbit: vertical %+d m/s, horizontal %d of %d m/s" % [
		text, planet.name, data["gravity"], roundi(data["vertical"]), roundi(data["horizontal"]),
		roundi(data["orbital"]),
	]
	var state := _ship.get_state()
	var density := planet.air_density(state.x, state.y, state.z)
	if density > 0.0:
		text += "   Air %d%%" % ceili(density * 100.0)
	return text


# Height over the nearest planet, and what a touchdown needs.
func _landing_text() -> String:
	var state := _ship.get_state()
	var planet := state.nearest_planet(_planets)
	if planet == null:
		return ""
	var limits := _ship.get_limits()
	var height := state.height_above(planet, limits)
	var text := "Height above %s %s" % [planet.name, _distance_text(maxf(height, 0.0))]
	if planet.surface_gravity > limits.acceleration and height < planet.radius:
		text += "\n%s pulls harder than the engines: Space cruises away" % planet.name
	if state.landed_on != null:
		text += "   %s (Shift to take off)" % ("AFLOAT" if _ship.floats_open() else "LANDED")
	elif height < LANDING_HELP_BELOW:
		text += "   Tilt %d deg   Touchdown: %d m/s down, %d m/s sideways, %d deg tilt at most" % [
			roundi(rad_to_deg(state.tilt(planet))), roundi(limits.touchdown_speed),
			roundi(limits.touchdown_drift), roundi(rad_to_deg(limits.touchdown_tilt)),
		]
	match state.landing_fault:
		Ship.Fault.TOO_FAST:
			text += "\nHard landing: too fast downwards"
		Ship.Fault.SLIDING:
			text += "\nHard landing: too much sideways speed"
		Ship.Fault.TILTED:
			text += "\nNot landed: the ship is tilted too much"
		Ship.Fault.STEEP:
			text += "\nNot landed: the ground is too steep here"
	return text


# Where the ship points, where its path goes, and with assist off what to
# correct to reach orbit. Each line starts with a line break.
func _orbit_text() -> String:
	var state := _ship.get_state()
	var data := state.flight_data(_planets)
	if data.is_empty() or state.landed_on != null:
		return ""
	var planet: Planet = data["planet"]
	var orbit := OrbitGuide.read(state, planet, _ship.get_limits().acceleration)
	if orbit.is_empty():
		return ""
	var pitch := rad_to_deg(orbit["pitch"])
	var bank := rad_to_deg(orbit["bank"])
	var lowest: float = orbit["lowest"]
	var highest: float = orbit["highest"]
	var text := "\nAround %s: nose %+d deg, bank %+d deg   Engine off, path from %s to %s" % [
		planet.name, roundi(pitch), roundi(bank),
		_path_end(lowest, planet),
		"escape" if highest == INF else _path_end(highest, planet),
	]
	# The drive flies the ship, whatever the assist setting, until it has slowed.
	if _ship.cruising or state.drive_active:
		return text
	if _ship.assisted:
		if orbit["in_orbit"]:
			return text + "\nAssist is braking: press %s to keep this orbit" % _key_name(KEY_G)
		return text + "\nFor orbit guidance, press %s (assist off)" % _key_name(KEY_G)
	if orbit["in_orbit"] and (_throttle == 0.0 or orbit["horizontal"] >= orbit["needed"]):
		var cut := "" if _throttle == 0.0 else ": press %s to cut the engine" % _key_name(KEY_X)
		return text + "\nIN ORBIT" + cut
	if highest == INF:
		var danger := "Too fast: leaving %s" % planet.name
		if orbit["vertical"] < 0.0 and lowest <= planet.atmosphere_height:
			danger = "Heading into %s" % planet.name
		return text + "\n%s. Press %s (assist on) to brake" % [danger, _key_name(KEY_G)]
	var to_go: float = orbit["needed"] - orbit["horizontal"]
	var start_altitude := maxf(ORBIT_START_ALTITUDE, planet.atmosphere_height + 2000.0)
	if orbit["too_fast"]:
		return text + "\nThe path dips too low: press %s, climb above %s and try again" % [
			_key_name(KEY_G), _distance_text(start_altitude)]
	if state.height_above(planet, _ship.get_limits()) < 1.0:
		return text + "\nOn the ground: lift off first (Shift)"

	if to_go > 0.0:
		text += "\nORBIT GUIDE   %d m/s of sideways speed to go" % ceili(to_go)
	else:
		text += "\nORBIT GUIDE   keep going until the whole path clears the air"
	if orbit["in_air"]:
		text += "\n  In the air: climb out first, above %s" % _distance_text(planet.atmosphere_height)
	elif planet.altitude(state.x, state.y, state.z) < start_altitude:
		text += "\n  Low: safer to start above %s" % _distance_text(start_altitude)
	# Wings first: S, W, A and D turn the ship about its own axes, so their
	# advice only holds with the wings roughly level.
	var power := "full, ok"
	if _throttle < 1.0:
		power = "%d%%, raise to 100%% (Up arrow)" % roundi(_throttle * 100.0)
	if absf(bank) > BANK_MARGIN:
		var roll := "roll %s %d deg (%s), then %s" % ["right" if bank > 0.0 else "left", roundi(absf(bank)),
				_key_name(KEY_E if bank > 0.0 else KEY_Q), _key_name(KEY_C)]
		if absf(bank) > 170.0:
			roll = "upside down, roll over either way (%s or %s), then %s" % [
				_key_name(KEY_Q), _key_name(KEY_E), _key_name(KEY_C)]
		return text + "\n  Wings: %s\n  Nose and heading: level the wings first\n  Throttle: %s" % [
			roll, power]
	var aim := rad_to_deg(orbit["aim"])
	var error := aim - pitch
	var nose := "ok"
	if absf(error) > PITCH_MARGIN:
		nose = "tap nose %s %d deg (%s), then %s" % ["up" if error > 0.0 else "down", roundi(absf(error)),
				_key_name(KEY_S if error > 0.0 else KEY_W), _key_name(KEY_C)]
	var drift := rad_to_deg(orbit["drift"])
	var heading := "ok"
	if absf(drift) > DRIFT_MARGIN:
		heading = "yaw %s %d deg (%s), then %s" % ["right" if drift > 0.0 else "left", roundi(absf(drift)),
				_key_name(KEY_D if drift > 0.0 else KEY_A), _key_name(KEY_C)]
	if absf(drift) > DRIFT_MARGIN and orbit["eastward"]:
		heading += " to head east, with the spin"
	text += "\n  Wings: level, ok\n  Nose: hold %+d deg, now %+d: %s\n  Heading: %s\n  Throttle: %s" % [
		roundi(aim), roundi(pitch), nose, heading, power]
	return text


# One end of a predicted path. Below the top of the air, drag would change it.
func _path_end(altitude: float, planet: Planet) -> String:
	if altitude <= 0.0:
		return "the ground"
	if altitude < planet.atmosphere_height:
		return "%s (in the air)" % _distance_text(altitude)
	if altitude < planet.highest_ground():
		return "%s (mountains may be higher)" % _distance_text(altitude)
	return _distance_text(altitude)


# " to Yani Varrel", for one the player has met or been told of; else "".
func _to_whom(resident: Resident) -> String:
	if not _relations.knowledge.knows(resident.character):
		return ""
	var who := _relations.cast.find(resident.character)
	return "" if who == null else " to " + who.name.get_slice(",", 0)


# Tells the player when they can dock, or why not yet.
func _draw_prompt() -> void:
	var state := _ship.get_state()
	_prompt.text = ""
	if _talking or _dressing:
		pass  # the panel says what can be done
	elif _on_planet != null:
		var lines := PackedStringArray()
		var resident := _resident_to_talk_to()
		var thing := _loose.aimed(_character)
		if _loose.held != null:
			lines.append("Press %s to put down, click to throw" % _key_name(KEY_E)
					if _loose.has_room(_character) else "No room to let go here: step back or turn")
		elif resident != null:
			lines.append("Press %s to talk%s" % [_key_name(KEY_E), _to_whom(resident)])
		elif thing != null:
			var verb := "pick up the" if thing is LooseBody else "take a"
			lines.append("Press %s to %s %s" % [_key_name(KEY_E), verb, _loose.kind_of(thing).name])
		if _can_get_in():
			lines.append("Press %s to get back in" % _key_name(KEY_F))
		else:
			lines.append_array(_airlock_lines())
		_prompt.text = "
".join(lines)
	elif not _sitting():
		var thing := _aboard.aimed(_character)
		if _aboard.held != null:
			_prompt.text = "Press %s to put down, click to throw" % _key_name(KEY_E)
		elif _member_to_talk_to() != null:
			_prompt.text = "Press %s to talk%s" % [_key_name(KEY_E), _to_whom(_member_to_talk_to())]
		elif thing != null:
			_prompt.text = "Press %s to pick up the %s" % [_key_name(KEY_E), _aboard.kind_of(thing).name]
		elif _interior.seat_at(_character.position) == Interior.PILOT:
			_prompt.text = "Press %s to sit down" % _key_name(KEY_R)
		elif _interior.seat_at(_character.position) >= 0:
			_prompt.text = "Press %s to sit at the cannon" % _key_name(KEY_R)
		elif _interior.can_exit(_character.position) and Surface.can_go_out(state):
			_prompt.text = "Press %s to go outside" % _key_name(KEY_F)
	elif _seated and _ship.docked_at == null:
		for station in _stations:
			if station.distance(state.x, state.y, state.z) > Station.DOCK_RANGE:
				continue
			if _ship.dockable_station() == station:
				_prompt.text = "Press %s to dock at %s" % [_key_name(KEY_F), station.name]
			else:
				_prompt.text = "Slow below %d m/s to dock at %s" % [int(Station.DOCK_SPEED), station.name]
		for portal in _portals:
			if not _map.visible and portal.distance(state.x, state.y, state.z) <= PORTAL_PROMPT_RANGE:
				_prompt.text = "%s: fly through the ring" % portal.name
	var screen := get_viewport().get_visible_rect().size
	_prompt.position = Vector2((screen.x - _prompt.get_minimum_size().x) / 2.0, screen.y * 0.7)


# What the airlock nearby is doing, and what one can ask of it.
func _airlock_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	var found := _solid.airlock_by(_character.position)
	if found.is_empty():
		return lines
	var lock: Airlock = found[0]
	if not lock.is_ready():
		lines.append(lock.text())
	var side := lock.side_for(found[1])
	if side != lock.side:
		var what := "open the airlock"
		if found[1] == OutpostPlan.Near.CHAMBER:
			what = "go out" if side == Airlock.Side.OUTSIDE else "go in"
		lines.append("Press %s to %s" % [_key_name(KEY_F), what])
	return lines


# Name, distance and rough time left, placed over the target.
func _draw_marker(speed: float) -> void:
	var state := _ship.get_state()
	_marker.visible = _target_count() > 0 \
			and not (_target < _planets.size() and state.landed_on == _planets[_target])
	if not _marker.visible:
		return
	var target_name: String
	var offset: Vector3
	var remaining: float  # distance to show
	var travel: float     # the same, as an altitude, for the time estimate
	var beside: Planet    # the body a station, portal or place goes with
	if _target < _planets.size():
		var planet := _planets[_target]
		target_name = planet.name
		offset = _offset_to(planet)
		remaining = planet.altitude(state.x, state.y, state.z)
		travel = remaining
	elif _target < _planets.size() + _stations.size():
		var station := _stations[_target - _planets.size()]
		target_name = station.name
		offset = Vector3(station.x - state.x, station.y - state.y, station.z - state.z)
		remaining = station.distance(state.x, state.y, state.z)
		travel = remaining + _ship.min_altitude
		beside = station.body
	elif _target < _target_count() - _places.size():
		var portal := _portals[_target - _planets.size() - _stations.size()]
		target_name = portal.name
		offset = Vector3(portal.x - state.x, portal.y - state.y, portal.z - state.z)
		remaining = portal.distance(state.x, state.y, state.z)
		travel = remaining + _ship.min_altitude
		beside = portal.body
	else:
		var place := _places[_target - (_target_count() - _places.size())]
		target_name = place.name
		offset = Vector3(place.x - state.x, place.y - state.y, place.z - state.z)
		remaining = place.distance(state.x, state.y, state.z)
		travel = remaining
		beside = place.body
	# A time only makes sense when heading roughly at the target, and not while
	# gravity is bending the path.
	var eta := "--"
	var v := state.relative_velocity(_planets)
	var heading := Vector3(v[0], v[1], v[2]).normalized()
	# Above top speed with assist on, the ship is braking: no estimate then.
	var steady: bool = _ship.cruising or (_ship.assisted and speed <= _ship.get_limits().max_speed * 1.001)
	# A target's own movement only matters little in cruise or close to it.
	var moving := _planets[_target] if _target < _planets.size() else beside
	if moving != null and moving.parent != null:
		steady = steady and (_ship.cruising or state.reference_body(_planets) == moving)
	# Stations and portals do not turn with the ground, as places do.
	if _target >= _planets.size() and _target < _target_count() - _places.size() and moving != null \
			and not _ship.cruising:
		steady = steady and moving.corotation(state.x, state.y, state.z) == 0.0
	# A place does turn with it, so the speed shown must be measured the same way.
	if _target >= _target_count() - _places.size() and not _ship.cruising:
		steady = steady and moving.corotation(state.x, state.y, state.z) >= 1.0
	if speed > 1.0 and steady and heading.dot(offset.normalized()) > 0.95:
		var seconds := ceili(Ship.seconds_to_arrive(travel, speed, _ship.get_limits()))
		eta = "~%d:%02d" % [floori(seconds / 60.0), seconds % 60]
	var details := "%s  %s  %s" % [target_name, _distance_text(remaining), eta]

	var screen := get_viewport().get_visible_rect().size
	var camera := get_viewport().get_camera_3d()
	# Where the target is drawn in the scene.
	var point := _world.basis * (offset.normalized() * ViewMath.drawn_distance(offset.length()))
	if not camera.is_position_behind(point):
		var place := camera.unproject_position(point)
		if Rect2(Vector2.ZERO, screen).has_point(place):
			_marker.text = "+ " + details
			_marker.position = place - Vector2(6.0, _marker.size.y / 2.0)
			return
	# Off screen: say which way to steer, at the bottom of the screen.
	var local := camera.global_basis.inverse() * (point - camera.global_position)
	var hint := "Turn right" if local.x >= 0.0 else "Turn left"
	if absf(local.y) > absf(local.x):
		hint = "Nose up" if local.y >= 0.0 else "Nose down"
	_marker.text = "%s: %s" % [hint, details]
	_marker.position = Vector2(screen.x / 2.0 - 150.0, screen.y - 40.0)


func _distance_text(metres: float) -> String:
	if absf(metres) >= 1000.0:
		return "%.1f km" % (metres / 1000.0)
	return "%d m" % roundi(metres)
