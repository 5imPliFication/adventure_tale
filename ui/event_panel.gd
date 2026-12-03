class_name EventPanel
extends VBoxContainer
## Shows the current event: art, title, text, choice buttons, then the outcome and a Continue button.
## Keys 1-9 pick choices; Space/Enter continues.

signal choice_selected(index: int)
signal continue_pressed
signal combat_action(action_id: String, target: int)
signal combat_flee
signal combat_parley
signal item_used(item_id: String)
signal shop_buy(item_id: String)
signal shop_sell(item_id: String)
signal shop_leave

const MODE_TAGS := {Dice.Mode.ADVANTAGE: " · ADV", Dice.Mode.DISADVANTAGE: " · DIS"}

@onready var _illustration: TextureRect = %Illustration
@onready var _art_box: Control = %ArtBox
@onready var _title: Label = %Title
@onready var _body: RichTextLabel = %Body
@onready var _result: RichTextLabel = %Result
@onready var _choices: VBoxContainer = %Choices
@onready var _continue: Button = %ContinueButton
@onready var _combat: CombatPanel = %CombatPanel
@onready var _shop: ShopPanel = %ShopPanel

var _choice_indices: Array[int] = []


func _ready() -> void:
	_continue.pressed.connect(continue_pressed.emit)
	_combat.action_chosen.connect(func(id: String, target: int) -> void: combat_action.emit(id, target))
	_combat.flee_chosen.connect(combat_flee.emit)
	_combat.parley_chosen.connect(combat_parley.emit)
	_combat.item_chosen.connect(func(id: String) -> void: item_used.emit(id))
	_shop.buy_chosen.connect(func(id: String) -> void: shop_buy.emit(id))
	_shop.sell_chosen.connect(func(id: String) -> void: shop_sell.emit(id))
	_shop.leave_chosen.connect(shop_leave.emit)


func show_event(view: Dictionary) -> void:
	_title.text = view["title"]
	_body.text = view["text"]
	_illustration.texture = Assets.event_texture(view)
	_art_box.visible = _illustration.texture != null
	_result.visible = false
	_result.text = ""
	_continue.visible = false
	_combat.visible = false
	_shop.visible = false
	_build_choices(view["choices"])


func show_combat(view: Dictionary) -> void:
	if not _combat.visible:
		_combat.reset()
	_clear_choices()
	_result.visible = false
	_continue.visible = false
	_combat.visible = true
	_shop.visible = false
	_combat.show_view(view)


func show_shop(view: Dictionary) -> void:
	_clear_choices()
	_result.visible = false
	_continue.visible = false
	_combat.visible = false
	_shop.visible = true
	_shop.show_view(view)


func show_outcome(outcome: Dictionary, continue_label: String) -> void:
	_clear_choices()
	_combat.visible = false
	_shop.visible = false
	var parts: PackedStringArray = ["[color=#9aa0a6]> %s[/color]" % outcome["label"]]
	if not outcome.get("combat_log", []).is_empty():
		parts.append("[color=#9aa0a6]%s[/color]" % "\n".join(PackedStringArray(outcome["combat_log"])))
	if not outcome["roll"].is_empty():
		parts.append(_format_roll(outcome["roll"]))
	if not str(outcome["text"]).is_empty():
		parts.append(outcome["text"])
	if not outcome["log"].is_empty():
		parts.append("[color=#d9a441]%s[/color]" % "  ·  ".join(PackedStringArray(outcome["log"])))
	_result.text = "\n\n".join(parts)
	_result.visible = true
	_continue.text = continue_label
	_continue.visible = true
	_continue.grab_focus()


func set_continue_label(text: String) -> void:
	_continue.text = text


func show_notice(lines: Array[String]) -> void:
	if _combat.visible or _shop.visible:
		return  # the combat log / shop already reflects it
	_result.text = "[color=#d9a441]%s[/color]" % "  ·  ".join(PackedStringArray(lines))
	_result.visible = true


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not is_visible_in_tree():
		return
	if _continue.visible and (key.keycode == KEY_SPACE or key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER):
		get_viewport().set_input_as_handled()
		continue_pressed.emit()
		return
	var n := key.keycode - KEY_1
	if n >= 0 and n < _choice_indices.size() and not _continue.visible:
		var button := _choices.get_child(n) as Button
		if button != null and not button.disabled:
			get_viewport().set_input_as_handled()
			choice_selected.emit(_choice_indices[n])


func _build_choices(choices: Array) -> void:
	_clear_choices()
	for i: int in choices.size():
		var choice: Dictionary = choices[i]
		var button := Button.new()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.text = "%d.  %s%s" % [i + 1, _check_tag(choice["check"]), choice["label"]]
		if not choice["enabled"]:
			button.disabled = true
			button.text += "   (%s)" % choice["reason"]
		var index: int = choice["index"]
		button.pressed.connect(func() -> void: choice_selected.emit(index))
		_choices.add_child(button)
		_choice_indices.append(index)
	if _choices.get_child_count() > 0:
		(_choices.get_child(0) as Button).grab_focus()


func _clear_choices() -> void:
	_choice_indices.clear()
	for child: Node in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()


func _check_tag(check: Dictionary) -> String:
	if check.is_empty():
		return ""
	return "[%s %d · %d%%%s]  " % [check["stat"], check["dc"], roundi(float(check["chance"]) * 100.0), MODE_TAGS.get(check["mode"], "")]


func _format_roll(roll: Dictionary) -> String:
	var dice_text := "rolled %d" % roll["natural"]
	if roll["rolls"].size() > 1:
		var word := "advantage" if roll["mode"] == Dice.Mode.ADVANTAGE else "disadvantage"
		dice_text = "rolled %d & %d with %s, kept %d" % [roll["rolls"][0], roll["rolls"][1], word, roll["natural"]]
	var verdict := "[color=#7fc97f]SUCCESS[/color]" if roll["success"] else "[color=#e06c6c]FAILURE[/color]"
	if roll["natural"] == 20:
		verdict += " (natural 20)"
	elif roll["natural"] == 1:
		verdict += " (natural 1)"
	return "%s check (DC %d): %s, %+d = %d — %s" % [roll["stat_name"], roll["dc"], dice_text, roll["bonus"], roll["total"], verdict]

