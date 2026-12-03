class_name StatsPanel
extends PanelContainer
## Sidebar with two tabs:
##   Character: name, level, HP, ATK/DEF (with a breakdown), gold, abilities, traits.
##   Inventory: the 7 equipment slots (unequip) and the bag (equip / use).
## Redraws from Game.controller on EventBus.character_changed.

signal item_used(id: String)
signal item_equipped(id: String)
signal slot_unequipped(slot: String)
signal stat_raised(stat: String)

const MUTED := Color(0.6, 0.62, 0.66)

@onready var _tabs: TabContainer = %Tabs
@onready var _name: Label = %NameLabel
@onready var _class: Label = %ClassLabel
@onready var _hp_bar: ProgressBar = %HpBar
@onready var _hp: Label = %HpLabel
@onready var _mana_bar: ProgressBar = %ManaBar
@onready var _mana: Label = %ManaLabel
@onready var _atk: Label = %AtkLabel
@onready var _def: Label = %DefLabel
@onready var _hint: Label = %StatsHint
@onready var _gold: Label = %GoldLabel
@onready var _turn: Label = %TurnLabel
@onready var _abilities: GridContainer = %Abilities
@onready var _skill_points: Label = %SkillPoints
@onready var _traits: Label = %TraitsLabel
@onready var _summary: Label = %InvSummary
@onready var _slots: GridContainer = %Slots
@onready var _bag: VBoxContainer = %Bag
@onready var _note: Label = %InvNote
@onready var _passives: Label = %PassivesLabel
@onready var _companion_header: Label = %CompanionHeader
@onready var _companion: Label = %CompanionLabel
@onready var _journal: RichTextLabel = %JournalText

var _portrait: TextureRect
var _companion_art: TextureRect


func _ready() -> void:
	_tabs.set_tab_title(0, "Character")
	_tabs.set_tab_title(1, "Inventory")
	_tabs.set_tab_title(2, "Journal")
	_portrait = _art_rect(180)
	_name.get_parent().add_child(_portrait)
	_name.get_parent().move_child(_portrait, 0)
	_companion_art = _art_rect(96)
	_companion.get_parent().add_child(_companion_art)
	_companion.get_parent().move_child(_companion_art, _companion.get_index())
	# Optional heart icon (assets/ui/heart.png or assets/heart.png) in front of the HP text.
	var heart := Assets.icon_rect("ui", "heart", 20)
	if heart != null:
		var row := HBoxContainer.new()
		var parent := _hp.get_parent()
		parent.add_child(row)
		parent.move_child(row, _hp.get_index())
		_hp.reparent(row)
		row.add_child(heart)
		row.move_child(heart, 0)


## Character portrait: portraits/<class>_<race>, else portraits/<class>. Null if neither exists.
static func portrait_for(class_id: String, race_id: String) -> Texture2D:
	var tex := Assets.texture("portraits", "%s_%s" % [class_id, race_id]) if not race_id.is_empty() else null
	return tex if tex != null else Assets.texture("portraits", class_id)


func _art_rect(height: int) -> TextureRect:
	var rect := TextureRect.new()
	rect.custom_minimum_size = Vector2(0, height)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.visible = false
	return rect


func show_inventory_tab() -> void:
	_tabs.current_tab = 1


func refresh(controller: RunController) -> void:
	var run := controller.run
	var db := controller.db
	var c := run.character
	var atk := CombatRules.attack_power(c, db)
	var def := CombatRules.defense(c, db)

	# --- Character tab ---
	_name.text = c.display_name
	_portrait.texture = portrait_for(c.class_id, c.race_id)
	_portrait.visible = _portrait.texture != null
	var race := str(db.race_def(c.race_id).get("name", ""))
	_class.text = "Level %d %s%s  ·  %d XP" % [c.level, race + " " if not race.is_empty() else "", db.class_display_name(c.class_id), c.xp]
	_hp_bar.max_value = c.max_hp
	_hp_bar.value = c.hp
	_hp.text = "HP %d / %d" % [c.hp, c.max_hp]
	_mana_bar.max_value = maxi(c.max_mana, 1)
	_mana_bar.value = c.mana
	_mana.text = "Mana %d / %d" % [c.mana, c.max_mana]
	_mana.tooltip_text = "Mana powers skills and spells. Max mana grows with Mind (MND) and level; it refills slowly each turn and fully when you rest."
	_atk.text = "ATK %d" % atk
	_def.text = "DEF %d" % def
	var atk_parts := ", ".join(PackedStringArray(CombatRules.breakdown(c, db, "atk")))
	var def_parts := ", ".join(PackedStringArray(CombatRules.breakdown(c, db, "def")))
	_atk.tooltip_text = "Attack: " + atk_parts
	_def.tooltip_text = "Defense: " + def_parts
	_hint.text = "ATK = %s\nDEF = %s" % [" + ".join(PackedStringArray(CombatRules.breakdown(c, db, "atk"))),
		" + ".join(PackedStringArray(CombatRules.breakdown(c, db, "def")))]
	_gold.text = "Gold %d" % c.gold
	_turn.text = "Turn %d" % run.turn
	var can_spend := c.skill_points > 0 and controller.can_change_equipment()
	if c.skill_points > 0:
		_skill_points.text = "%d skill point%s: press + to raise a stat (or save 7 for a rare teacher)" % [c.skill_points, "" if c.skill_points == 1 else "s"]
	else:
		_skill_points.text = ""
	_skill_points.visible = c.skill_points > 0
	var descriptions: Dictionary = db.rule("ability_descriptions", {})
	var cap := int(db.rule("ability_max", 20))
	_free_children(_abilities)
	for stat: String in db.abilities():
		var label := Label.new()
		var prof := "*" if c.is_proficient(stat, db) else ""
		label.text = "%s%s %d (%+d)" % [stat, prof, c.ability(stat), c.modifier(stat)]
		label.tooltip_text = "%s: %s\nCheck bonus %+d" % [db.ability_name(stat), descriptions.get(stat, ""), c.check_bonus(stat, db)]
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_abilities.add_child(label)
		var plus := Button.new()
		plus.text = "+"
		plus.focus_mode = Control.FOCUS_NONE
		plus.custom_minimum_size = Vector2(28, 0)
		plus.tooltip_text = "Spend 1 skill point: %s +1" % db.ability_name(stat)
		plus.disabled = not can_spend or c.ability(stat) >= cap
		plus.modulate.a = 1.0 if c.skill_points > 0 else 0.0
		plus.pressed.connect(func() -> void: stat_raised.emit(stat))
		_abilities.add_child(plus)
	var summary := Passives.summary(Passives.for_player(c, run.combat.player_statuses if run.combat != null else {}, db))
	_passives.text = summary.replace(" · ", "\n") if not summary.is_empty() else "(none)"
	var comp := controller.companion_view()
	_companion_header.visible = not comp.is_empty()
	_companion.visible = not comp.is_empty()
	_companion_art.texture = Assets.texture("companions", str(comp.get("id", "")))
	_companion_art.visible = _companion_art.texture != null
	if not comp.is_empty():
		_companion.text = "%s\nHP %d/%d · ATK %d · DEF %d" % [comp["name"], comp["hp"], comp["max_hp"], comp["atk"], comp["def"]]
		_companion.tooltip_text = comp["description"]
	var entries := controller.journal_entries()
	var parts: PackedStringArray = []
	for e: Dictionary in entries:
		if e["done"]:
			parts.append("[color=#7fc97f]✓ %s[/color]\n[color=#9aa0a6]%s[/color]" % [e["title"], e["text"]])
		else:
			parts.append("[color=#d9a441]%s[/color]\n%s" % [e["title"], e["text"]])
	_journal.text = "\n\n".join(parts) if not parts.is_empty() else "[color=#9aa0a6]No leads yet. Rumors and quests you pick up will be written here.[/color]"
	var trait_names: PackedStringArray = []
	for id: String in c.traits:
		trait_names.append(db.trait_name(id))
	_traits.text = ", ".join(trait_names) if not trait_names.is_empty() else "(none)"

	# --- Inventory tab ---
	var can_change := controller.can_change_equipment()
	var can_use := run.phase in [RunState.PHASE_EVENT, RunState.PHASE_COMBAT, RunState.PHASE_SHOP]
	_summary.text = "ATK %d  ·  DEF %d  ·  Gold %d" % [atk, def, c.gold]
	_free_children(_slots)
	for slot: String in Character.SLOTS:
		var slot_label := Label.new()
		slot_label.text = Character.SLOT_NAMES[slot]
		slot_label.add_theme_color_override("font_color", MUTED)
		_slots.add_child(slot_label)
		var id := c.equipped(slot)
		var item_cell := HBoxContainer.new()
		item_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var slot_icon := Assets.item_icon(id, db, 32, slot)
		if slot_icon != null:
			item_cell.add_child(slot_icon)
		var item_label := Label.new()
		item_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_label.mouse_filter = Control.MOUSE_FILTER_PASS
		if id.is_empty() and slot == "off_hand" and Character.is_two_handed(c.equipped("main_hand"), db):
			item_label.text = "(two-handed)"
			item_label.add_theme_color_override("font_color", MUTED)
		elif id.is_empty():
			item_label.text = "—"
			item_label.add_theme_color_override("font_color", MUTED)
		else:
			item_label.text = "%s  %s" % [db.item_name(id), controller.item_stat_text(id, false, false)]
			item_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			item_label.tooltip_text = str(db.item_def(id).get("description", ""))
		item_cell.add_child(item_label)
		_slots.add_child(item_cell)
		var button := Button.new()
		button.text = "Remove"
		button.focus_mode = Control.FOCUS_NONE
		button.modulate.a = 1.0 if not id.is_empty() else 0.0
		button.disabled = id.is_empty() or not can_change
		button.pressed.connect(func() -> void: slot_unequipped.emit(slot))
		_slots.add_child(button)

	_free_children(_bag)
	var ids: Array = c.items.keys()
	ids.sort()
	for id: String in ids:
		var def_data := db.item_def(id)
		var row := HBoxContainer.new()
		var icon := Assets.item_icon(id, db, 32)
		if icon != null:
			row.add_child(icon)
		var label := Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		var count := c.bag_count(id)
		var stats := controller.item_stat_text(id)
		label.text = "%s%s%s" % [db.item_name(id), " ×%d" % count if count > 1 else "", "\n" + stats if not stats.is_empty() else ""]
		label.tooltip_text = "%s\nWorth %d gold." % [def_data.get("description", ""), int(def_data.get("value", 0))]
		row.add_child(label)
		if c.can_equip(id, db):
			var equip := Button.new()
			equip.text = "Equip"
			equip.focus_mode = Control.FOCUS_NONE
			var gap := c.requirement_gap(id, db)
			equip.disabled = not can_change or not gap.is_empty()
			if not gap.is_empty():
				equip.text = gap.replace("Requires", "Need")
				equip.tooltip_text = gap
			equip.pressed.connect(func() -> void: item_equipped.emit(id))
			row.add_child(equip)
		if def_data.has("use"):
			var use := Button.new()
			use.text = "Use"
			use.focus_mode = Control.FOCUS_NONE
			use.disabled = not can_use
			use.pressed.connect(func() -> void: item_used.emit(id))
			row.add_child(use)
		_bag.add_child(row)
	if ids.is_empty():
		var empty := Label.new()
		empty.text = "(empty)"
		empty.add_theme_color_override("font_color", MUTED)
		_bag.add_child(empty)
	if run.phase == RunState.PHASE_COMBAT:
		_note.text = "Equipment is locked during a fight. Using an item in a fight takes your turn."
	else:
		_note.text = "Hover an item for details. Sell spare gear at shops."


func _free_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
