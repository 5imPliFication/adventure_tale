class_name CombatPanel
extends VBoxContainer
## The fight screen: enemies (click to target), last round's log, action buttons, flee.
## Keys 1-9 pick actions; F flees.

signal action_chosen(action_id: String, target: int)
signal flee_chosen
signal item_chosen(item_id: String)
signal parley_chosen

@onready var _header: Label = %Header
@onready var _status_line: RichTextLabel = %StatusLine
@onready var _enemies: HBoxContainer = %Enemies
@onready var _log: RichTextLabel = %Log
@onready var _actions: VBoxContainer = %Actions
@onready var _flee: Button = %FleeButton
@onready var _rules_hint: Label = %RulesHint
@onready var _parley: Button = %ParleyButton

var _view: Dictionary = {}
var _target := -1
var _action_ids: Array[String] = []


func _ready() -> void:
	_flee.pressed.connect(flee_chosen.emit)
	_parley.pressed.connect(parley_chosen.emit)


func show_view(view: Dictionary) -> void:
	_view = view
	var living: Array = view["enemies"].filter(func(e: Dictionary) -> bool: return e["alive"])
	if _target < 0 or _target >= view["enemies"].size() or not view["enemies"][_target]["alive"]:
		_target = living[0]["index"] if not living.is_empty() else -1
	_header.text = "Round %d  ·  Your ATK %d  ·  DEF %d  ·  Mana %d/%d" % [view["round"], view["player_atk"], view["player_def"], view["mana"], view["max_mana"]]
	var status_parts: PackedStringArray = []
	if float(view["overtime"]) > 1.0:
		status_parts.append("[color=#e0a04a]OVERTIME ×%.1f: both sides hit harder each round[/color]" % view["overtime"])
	if view["stunned"]:
		status_parts.append("[color=#e06c6c]You are STUNNED: any action skips your turn.[/color]")
	if not view["player_statuses"].is_empty():
		status_parts.append("You: " + _status_text(view["player_statuses"]))
	var comp: Dictionary = view["companion"]
	if not comp.is_empty():
		status_parts.append("[color=#9aa0a6]%s: HP %d/%d%s[/color]" % [comp["name"], comp["hp"], comp["max_hp"], " (knocked out)" if int(comp["hp"]) <= 0 else ""])
	_status_line.text = "\n".join(status_parts)
	_status_line.visible = not status_parts.is_empty()
	_rules_hint.text = view["roll_hint"]
	_log.text = "\n".join(PackedStringArray(view["log"])) if not view["log"].is_empty() else "[color=#9aa0a6]Choose your action.[/color]"
	var flee: Dictionary = view["flee"]
	_flee.visible = flee["allowed"]
	_flee.text = "F.  Flee  [DEX %d · %d%%]" % [flee["dc"], roundi(float(flee["chance"]) * 100.0)]
	var parley: Dictionary = view["parley"]
	_parley.visible = parley["allowed"]
	_parley.text = "P.  Parley: talk them down  [CHA %d · %d%%]" % [parley["dc"], roundi(float(parley["chance"]) * 100.0)]
	_build_enemies()
	_build_actions()


func reset() -> void:
	_target = -1


func _build_enemies() -> void:
	_free_children(_enemies)
	for e: Dictionary in _view["enemies"]:
		var box := VBoxContainer.new()
		box.custom_minimum_size = Vector2(200, 0)
		var portrait := Assets.texture("enemies", str(e["id"]))
		if portrait != null:
			var art := TextureRect.new()
			art.texture = portrait
			art.custom_minimum_size = Vector2(0, 110)
			art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			art.modulate = Color(1, 1, 1, 1) if e["alive"] else Color(0.35, 0.35, 0.35, 0.8)
			box.add_child(art)
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = "%s\n%s" % [e["description"], e["passives"]]
		if e["alive"]:
			button.text = "%s\nHP %d/%d · ATK %d · DEF %d" % [e["name"], e["hp"], e["max_hp"], e["atk"], e["def"]]
			if not e["statuses"].is_empty():
				button.text += "\n" + _status_text(e["statuses"], false)
			button.button_pressed = e["index"] == _target
			var index: int = e["index"]
			button.pressed.connect(func() -> void: _select(index))
		else:
			button.text = "%s\n(defeated)" % e["name"]
			button.disabled = true
		box.add_child(button)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 6)
		bar.max_value = e["max_hp"]
		bar.value = e["hp"]
		bar.add_theme_stylebox_override("fill", _flat(Color(0.78, 0.27, 0.25)))
		bar.add_theme_stylebox_override("background", _flat(Color(0.22, 0.12, 0.12)))
		box.add_child(bar)
		_enemies.add_child(box)


func _build_actions() -> void:
	_free_children(_actions)
	_action_ids.clear()
	var i := 0
	for a: Dictionary in _view["actions"]:
		i += 1
		var button := Button.new()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.tooltip_text = a["description"]
		var tag := ""
		var r: Vector2i = a["ranges"][_target] if _target >= 0 else Vector2i.ZERO
		match str(a["kind"]):
			"attack":
				tag = "[ATK %d → %d–%d%s dmg]" % [a["atk"], r.x, r.y, _element_word(a["element"])]
			"auto":
				tag = "[ignores DEF → %d–%d%s dmg]" % [r.x, r.y, _element_word(a["element"])]
			"buff":
				tag = "[buff]"
			"heal":
				tag = "[heals %s HP]" % RunController.amount_text(a["heal"], a["heal_bonus"])
		if a["area"]:
			tag += " to ALL enemies"
		if int(a["mana_cost"]) > 0:
			tag += "  · %d MP" % a["mana_cost"]
		button.text = "%d.  %s  %s" % [i, a["name"], tag]
		if int(a["uses_left"]) > 0:
			button.text += "  (%d left)" % a["uses_left"]
		if not a["enabled"]:
			button.disabled = true
			button.text += "  (%s)" % a["reason"]
		var id: String = a["id"]
		button.pressed.connect(func() -> void: action_chosen.emit(id, _target))
		_actions.add_child(button)
		_action_ids.append(id)
	for item: Dictionary in _view["items"]:
		i += 1
		var button := Button.new()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.tooltip_text = item["description"] + "\nUses your turn."
		button.text = "%d.  Use %s%s  [%s]" % [i, item["name"], " ×%d" % item["count"] if item["count"] > 1 else "", item["stats"]]
		var item_id: String = item["item"]
		button.pressed.connect(func() -> void: item_chosen.emit(item_id))
		_actions.add_child(button)
		_action_ids.append("item:" + item_id)
	for b: Node in _actions.get_children():
		if not (b as Button).disabled:
			(b as Button).grab_focus()
			break


func _element_word(element: String) -> String:
	return "" if element.is_empty() or element == "physical" else " " + element


func _status_text(statuses: Array, colored: bool = true) -> String:
	var parts: PackedStringArray = []
	for s: Dictionary in statuses:
		var text := "%s (%d)" % [s["name"], s["turns"]]
		if colored:
			text = "[color=%s]%s[/color]" % ["#7fc97f" if s["kind"] == "buff" else "#e06c6c", text]
			var icon := Assets.texture("statuses", str(s.get("id", "")))
			if icon != null:
				text = "[img=18x18]%s[/img] %s" % [icon.resource_path, text]
		parts.append(text)
	return ", ".join(parts)


func _select(index: int) -> void:
	_target = index
	_build_enemies()
	_build_actions()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not is_visible_in_tree():
		return
	if key.keycode == KEY_P and _parley.visible:
		get_viewport().set_input_as_handled()
		parley_chosen.emit()
		return
	if key.keycode == KEY_F and _flee.visible:
		get_viewport().set_input_as_handled()
		flee_chosen.emit()
		return
	var n := key.keycode - KEY_1
	if n >= 0 and n < _action_ids.size() and not (_actions.get_child(n) as Button).disabled:
		get_viewport().set_input_as_handled()
		if _action_ids[n].begins_with("item:"):
			item_chosen.emit(_action_ids[n].trim_prefix("item:"))
		else:
			action_chosen.emit(_action_ids[n], _target)


func _flat(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(3)
	return box


func _free_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
