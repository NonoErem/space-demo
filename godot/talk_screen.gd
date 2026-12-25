# The panel for talking to somebody, docked or on foot. It only displays a
# conversation and sends the player's choices to it.
extends CanvasLayer

signal leave_requested

const Conversation := preload("res://core/conversation.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Relations := preload("res://core/relations.gd")
const Facts := preload("res://core/facts.gd")
const Crew := preload("res://core/crew.gd")
const Resident := preload("res://core/resident.gd")
const QuestLog := preload("res://core/quest_log.gd")

var _dialogue: Dialogue  # null if there is nobody to talk to
var _leave_text := ""
var _relations: Relations
var _facts: Facts
var _crew: Crew
var _talker: Resident  # who may join or leave the crew
var quests: QuestLog  # the game's, which conversations start and move on
var _conversation: Conversation
var _title := Label.new()
var _speaker := Label.new()
var _line := Label.new()
var _choices := VBoxContainer.new()


func _init() -> void:
	layer = 2
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.07, 0.08, 0.11, 0.97)
	panel.add_theme_stylebox_override("panel", background)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.custom_minimum_size = Vector2(640, 0)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for child: Control in [_title, _speaker, _line, _choices]:
		column.add_child(child)
	margin.add_child(column)
	panel.add_child(margin)
	add_child(panel)
	visible = false


# `leave_text` names the button offered once the conversation is over. With a
# crew, speaker is the one talking, who may join or leave it.
func open(title: String, dialogue: Dialogue, relations: Relations, facts: Facts, leave_text: String,
		crew: Crew = null, speaker: Resident = null) -> void:
	_dialogue = dialogue
	_relations = relations
	_facts = facts
	_crew = crew
	_talker = speaker
	_title.text = title
	_leave_text = leave_text
	visible = true
	_talk()


func close() -> void:
	visible = false
	_conversation = null


# Picks the reply, or the action, at this position on screen.
func press(index: int) -> void:
	if not visible or index < 0 or index >= _choices.get_child_count():
		return
	(_choices.get_child(index) as Button).pressed.emit()


func _talk() -> void:
	_conversation = null if _dialogue == null else Conversation.new(_dialogue, _relations, _facts, _crew, _talker,
			quests)
	_show()


func _choose(index: int) -> void:
	_conversation.choose(index)
	_show()


func _show() -> void:
	for button in _choices.get_children():
		_choices.remove_child(button)
		button.queue_free()
	if _conversation == null:
		_speaker.text = ""
		_line.text = "Nobody is here to talk."
	elif _conversation.is_over():
		_speaker.text = _mood_text()
		_line.text = "The conversation is over."
		_add_choice("Talk again", _talk)
	else:
		_speaker.text = _mood_text()
		_line.text = _conversation.line()
		var replies := _conversation.replies()
		for i in replies.size():
			_add_choice(replies[i], _choose.bind(i))
	if _conversation == null or _conversation.is_over():
		_add_choice(_leave_text, leave_requested.emit)


func _mood_text() -> String:
	return "%s (%s)" % [_conversation.speaker_name, _relations.describe(_conversation.speaker_id)]


func _add_choice(text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = "%d. %s" % [_choices.get_child_count() + 1, text]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# No keyboard focus, so that Space cannot press a button by accident.
	button.focus_mode = Control.FOCUS_NONE
	# Deferred: the action replaces the buttons, including the one pressed. By
	# then the screen may have changed, so a button that is gone does nothing.
	button.pressed.connect(func() -> void:
		if visible and button.get_parent() == _choices:
			action.call()
	, CONNECT_DEFERRED)
	_choices.add_child(button)
