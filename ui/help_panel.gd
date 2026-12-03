class_name HelpPanel
extends PanelContainer
## Rules reference overlay (F1). Built from the live rules data, so it never goes out of date.

signal closed

@onready var _text: RichTextLabel = %HelpText
@onready var _close: Button = %CloseButton


func _ready() -> void:
	_close.pressed.connect(_close_panel)


func open(db: GameDB) -> void:
	_text.text = build_text(db)
	show()
	EventBus.sfx.emit("open_panel")
	_close.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and (event as InputEventKey).keycode in [KEY_ESCAPE, KEY_F1]:
		get_viewport().set_input_as_handled()
		_close_panel()


func _close_panel() -> void:
	hide()
	EventBus.sfx.emit("close_panel")
	closed.emit()


static func build_text(db: GameDB) -> String:
	var h := func(title: String) -> String: return "\n[color=#d9a441][b]%s[/b][/color]\n" % title
	var out := PackedStringArray()
	var combat: Dictionary = db.rule("combat", {})

	out.append(h.call("Event checks"))
	out.append("Risky choices roll [b]d20 + your stat score[/b] (+ proficiency and item bonuses) against a DC. Every point you put into a stat is +5%. Natural 20 always succeeds, natural 1 always fails. The button shows the exact chance.")

	out.append(h.call("Combat: the d20"))
	var rows := PackedStringArray()
	var table: Array = combat.get("roll_multipliers", [])
	for roll: int in range(1, 21):
		var label := "WIN" if roll >= int(combat.get("perfect_roll", 20)) else "×%.2f" % float(table[roll - 1]) if table.size() >= roll else "?"
		rows.append("%d: %s" % [roll, label])
	out.append("Each attack throws a d20 that multiplies [b]your ATK and DEF[/b] for the round:\n" + "   ".join(rows))
	out.append("Damage = ATK² ÷ (ATK + DEF). Crits deal ×%.1f. Healing, buffs, items and fleeing don't throw the die." % float(combat.get("crit_mult", 1.5)))
	var ot: Dictionary = combat.get("overtime", {})
	if int(ot.get("start_round", 0)) > 0:
		out.append("[b]Overtime:[/b] from round %d, both sides' ATK and DEF grow by ×%.1f per round, so long fights end fast." % [int(ot["start_round"]), float(ot.get("per_round", 0))])

	out.append(h.call("Stats"))
	var desc: Dictionary = db.rule("ability_descriptions", {})
	for stat: String in db.abilities():
		out.append("[b]%s[/b] (%s): %s" % [stat, db.ability_name(stat), desc.get(stat, "")])

	out.append(h.call("Passives"))
	out.append("Gear, race, traits and stats give [b]crit[/b], [b]dodge[/b], [b]counter[/b] (strike back when hit), [b]status resist[/b], element [b]resistances / weaknesses[/b], [b]immunities[/b], and [b]on-hit effects[/b]. Your current passives are on the Character tab; hover an enemy for theirs.")
	out.append("Elements: " + ", ".join(PackedStringArray(Passives.ELEMENTS.filter(func(e: String) -> bool: return e != "true"))) + ". Golems shrug off physical blows but crack under magic; sea creatures fear lightning; the undead fear holy fire.")

	out.append(h.call("Status effects"))
	var ids: Array = db.statuses.keys()
	ids.sort()
	for id: String in ids:
		var s := db.status_def(id)
		out.append("[color=%s]%s[/color] (%d rounds, up to %s): %s" % ["#7fc97f" if s.get("kind") == "buff" else "#e06c6c",
			s.get("name", id), int(s.get("duration", 1)), Passives.roman(int(s.get("max_level", 1))), s.get("description", "")])

	out.append(h.call("Growing stronger"))
	out.append("Each level gives %d skill points (+1 stat each); the cap is level %d. Enemies grow with you. A rare teacher deep underground trades 7 points for a legendary trait." % [
		int(db.rule("leveling", {}).get("points_per_level", 0)), (db.rule("xp_thresholds", [0]) as Array).size()])
	out.append("Mana (from Mind) powers skills; it refills slowly each turn and fully when you rest.")
	out.append("Companions fight beside you, sometimes take hits meant for you, and come round after a fight if knocked out.")
	out.append("Charisma lowers shop prices, unlocks quick talk-your-way-out options, and lets you [b]Parley[/b] (talk enemies down) in some fights.")
	return "\n".join(out)
