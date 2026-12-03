class_name StartPanel
extends CenterContainer
## Title screen: name, class, race, and difficulty (all built from data), Continue if a save exists,
## and Settings.

signal start_requested(class_id: String, display_name: String, race_id: String, difficulty: String)
signal continue_requested
signal settings_requested

@onready var _name_edit: LineEdit = %NameEdit
@onready var _class_list: HBoxContainer = %ClassList
@onready var _class_info: Label = %ClassInfo
@onready var _race_list: HBoxContainer = %RaceList
@onready var _race_info: Label = %RaceInfo
@onready var _difficulty_list: HBoxContainer = %DifficultyList
@onready var _start: Button = %StartButton
@onready var _continue: Button = %ContinueButton
@onready var _settings: Button = %SettingsButton
@onready var _stats: Label = %MetaLabel

var _selected_class := ""
var _selected_race := ""
var _selected_difficulty := "normal"
var _db: GameDB
var _portraits: HBoxContainer
var _class_art: TextureRect
var _race_art: TextureRect


func _ready() -> void:
	_start.pressed.connect(func() -> void: start_requested.emit(_selected_class, _name_edit.text, _selected_race, _selected_difficulty))
	_continue.pressed.connect(continue_requested.emit)
	_settings.pressed.connect(settings_requested.emit)
	# Optional art: a logo replaces the title text; portraits appear once the files exist.
	var logo := Assets.texture("ui", "logo")
	var title := get_node_or_null("VBox/Title") as Label
	if logo != null and title != null:
		var rect := TextureRect.new()
		rect.texture = logo
		rect.custom_minimum_size = Vector2(0, 120)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		title.get_parent().add_child(rect)
		title.get_parent().move_child(rect, title.get_index())
		title.visible = false
	_portraits = HBoxContainer.new()
	_portraits.alignment = BoxContainer.ALIGNMENT_CENTER
	_portraits.add_theme_constant_override("separation", 16)
	_class_art = _art()
	_race_art = _art()
	_portraits.add_child(_class_art)
	_portraits.add_child(_race_art)
	_race_list.get_parent().add_child(_portraits)
	_race_list.get_parent().move_child(_portraits, _start.get_index())


func _art() -> TextureRect:
	var rect := TextureRect.new()
	rect.custom_minimum_size = Vector2(105, 140)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return rect


## Class (or class+race) portrait, plus the race portrait when there's no combined one.
func _update_portraits() -> void:
	if _portraits == null:
		return
	var combined := Assets.texture("portraits", "%s_%s" % [_selected_class, _selected_race])
	_class_art.texture = combined if combined != null else Assets.texture("portraits", _selected_class)
	_race_art.texture = null if combined != null else Assets.texture("races", _selected_race)
	_class_art.visible = _class_art.texture != null
	_race_art.visible = _race_art.texture != null
	_portraits.visible = _class_art.visible or _race_art.visible


func setup(db: GameDB, has_save: bool, meta: MetaState) -> void:
	_db = db
	_fill(_class_list, db.class_order, func(id: String) -> String: return db.class_display_name(id), _on_class)
	_fill(_race_list, db.race_order, func(id: String) -> String: return str(db.race_def(id).get("name", id)), _on_race)
	var difficulties: Dictionary = db.rule("difficulties", {})
	var ids: Array[String] = []
	ids.assign(difficulties.keys())
	_fill(_difficulty_list, ids, func(id: String) -> String: return str(difficulties[id].get("name", id)), _on_difficulty, ids.find("normal"))
	for b: Node in _difficulty_list.get_children():
		(b as Button).tooltip_text = str(difficulties[ids[b.get_index()]].get("description", ""))
	_continue.visible = has_save
	_stats.text = "Adventurers so far: %d" % meta.runs_finished if meta.runs_finished > 0 else ""


func _on_class(id: String) -> void:
	_selected_class = id
	var def := _db.class_def(id)
	_class_info.text = "%s\nHit die d%d · Proficient in %s" % [def.get("description", ""), int(def.get("hit_die", 8)),
		", ".join(PackedStringArray(def.get("proficiencies", [])))]
	_update_portraits()


func _on_race(id: String) -> void:
	_selected_race = id
	_race_info.text = str(_db.race_def(id).get("description", ""))
	_update_portraits()


func _on_difficulty(id: String) -> void:
	_selected_difficulty = id


## Fills a row with toggle buttons (one selected) and calls `on_select(id)` when one is picked.
func _fill(row: HBoxContainer, ids: Array[String], label_for: Callable, on_select: Callable, default_index: int = 0) -> void:
	for child: Node in row.get_children():
		row.remove_child(child)
		child.queue_free()
	var group := ButtonGroup.new()
	for id: String in ids:
		var button := Button.new()
		button.text = label_for.call(id)
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = Vector2(110, 36)
		button.pressed.connect(func() -> void: on_select.call(id))
		row.add_child(button)
	if not ids.is_empty():
		var i := clampi(default_index, 0, ids.size() - 1)
		(row.get_child(i) as Button).button_pressed = true
		on_select.call(ids[i])
