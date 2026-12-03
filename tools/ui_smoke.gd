extends SceneTree
## Drives the real main scene by pressing its buttons: start a run, play, quit and Continue,
## play to the end screen, start again. Saves go to user://smoke/, not the player's files.
##   godot --headless --path . -s tools/ui_smoke.gd
## Exit code 1 on failure.

const MAIN_SCENE := "res://scenes/main.tscn"
const MAX_STEPS := 600

var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var config: Node = root.get_node("/root/Config")
	config.run_save_path = "user://smoke/run.json"
	config.meta_save_path = "user://smoke/meta.json"
	JsonIO.remove_with_backup(config.run_save_path)
	JsonIO.remove_with_backup(config.meta_save_path)
	var game: Node = root.get_node("/root/Game")
	game.meta = root.get_node("/root/SaveManager").load_meta()

	# 1. Start screen: no save yet, so no Continue button.
	var main := await _open_main()
	_expect(_screen(main) == "start", "opens on start screen")
	_expect(not main.get_node("%StartPanel/%ContinueButton").visible, "no Continue without a save")
	(main.get_node("%StartPanel/%NameEdit") as LineEdit).text = "Smokey"
	var race_buttons: Node = main.get_node("%StartPanel/%RaceList")
	_expect(race_buttons.get_child_count() >= 2, "races offered")
	(race_buttons.get_child(1) as Button).pressed.emit()  # second race
	var picked_race := (race_buttons.get_child(1) as Button).text
	main.get_node("%StartPanel/%StartButton").pressed.emit()
	await process_frame
	_expect(root.get_node("/root/GameData").db.race_def(game.controller.run.character.race_id).get("name", "") == picked_race, "race applied (%s)" % picked_race)
	# Help and settings overlays.
	main.get_node("%HelpButton").pressed.emit()
	await process_frame
	_expect(main.get_node("%HelpPanel").visible, "help opens")
	_expect((main.get_node("%HelpPanel/%HelpText") as RichTextLabel).get_parsed_text().contains("Status effects"), "help lists statuses")
	main.get_node("%HelpPanel/%CloseButton").pressed.emit()
	main.get_node("%SettingsButton").pressed.emit()
	await process_frame
	_expect(main.get_node("%SettingsPanel").visible and not main.get_node("%HelpPanel").visible, "settings opens, help closed")
	main.get_node("%SettingsPanel/%CloseButton").pressed.emit()
	await process_frame
	_expect(not main.get_node("%Dim").visible, "overlay dim cleared")
	_expect(_screen(main) == "run", "start button begins a run")
	_expect((main.get_node("%StatsPanel/%NameLabel") as Label).text == "Smokey", "name shown on sheet")
	_expect((main.get_node("%EventPanel/%Title") as Label).text == "The Road Begins", "start event shown")

	# 2. Play a few steps, then "quit" mid-event and Continue from the title screen.
	for i: int in 6:
		await _step(main)
	var tested_continue := _screen(main) == "run"
	if tested_continue:
		var event_id: String = game.controller.run.current_event_id
		var turn: int = game.controller.run.turn
		var title := (main.get_node("%EventPanel/%Title") as Label).text
		main.queue_free()
		await process_frame
		game.controller = null
		main = await _open_main()
		var continue_button: Button = main.get_node("%StartPanel/%ContinueButton")
		_expect(continue_button.visible, "Continue offered after quitting mid-run")
		continue_button.pressed.emit()
		await process_frame
		_expect(_screen(main) == "run", "Continue resumes the run")
		_expect(game.controller.run.current_event_id == event_id and game.controller.run.turn == turn, "resumed at the same event and turn")
		_expect((main.get_node("%EventPanel/%Title") as Label).text == title, "same event on screen")

	# Play on until we're on a plain event screen (not a fight, shop, or outcome).
	var settle := 0
	while _screen(main) == "run" and game.controller.run.phase != RunState.PHASE_EVENT and settle < 100:
		await _step(main)
		settle += 1
	if _screen(main) != "run":
		# The adventurer died early; start a fresh one for the remaining sections.
		main.get_node("%EndPanel/%NewRunButton").pressed.emit()
		await process_frame
		main.get_node("%StartPanel/%StartButton").pressed.emit()
		await process_frame
		(main.get_node("%EventPanel/%Choices").get_child(0) as Button).pressed.emit()
		await process_frame
		main.get_node("%EventPanel/%ContinueButton").pressed.emit()
		await process_frame
	game.controller.run.character.hp = game.controller.run.character.max_hp  # survive the forced fight below

	# 2b. Inventory tab: equip a ring with the Equip button and watch DEF change.
	var tested_inventory := false
	if _screen(main) == "run" and not game.controller.in_combat():
		var c0: Character = game.controller.run.character
		c0.add_item("ring_of_protection")
		game.controller.present()
		await process_frame
		main.get_node("%StatsPanel").show_inventory_tab()
		var def_before := (main.get_node("%StatsPanel/%DefLabel") as Label).text
		var equip_button: Button = null
		for row: Node in main.get_node("%StatsPanel/%Bag").get_children():
			if (row.get_child(0) as Label).text.begins_with("Ring of Protection"):
				for b: Node in row.get_children():
					if b is Button and (b as Button).text == "Equip":
						equip_button = b
		_expect(equip_button != null, "Equip button for the ring")
		if equip_button != null:
			equip_button.pressed.emit()
			await process_frame
			_expect(c0.equipped("accessory_1") == "ring_of_protection", "ring equipped")
			var def_after := (main.get_node("%StatsPanel/%DefLabel") as Label).text
			_expect(def_after != def_before, "DEF label changes (%s -> %s)" % [def_before, def_after])
			tested_inventory = true

	# 2b'. Skill points: press + on STR on the Character tab.
	var tested_points := false
	if _screen(main) == "run" and not game.controller.in_combat():
		var cp: Character = game.controller.run.character
		cp.skill_points = 2
		game.controller.present()
		await process_frame
		var str_before := cp.ability("STR")
		var grid: Node = main.get_node("%StatsPanel/%Abilities")
		var plus := grid.get_child(1) as Button  # STR's "+" (label, button, label, button...)
		_expect(plus != null and not plus.disabled, "+ button enabled with points")
		if plus != null:
			plus.pressed.emit()
			await process_frame
			_expect(cp.ability("STR") == str_before + 1 and cp.skill_points == 1, "+ raised STR and spent a point")
			_expect((main.get_node("%StatsPanel/%SkillPoints") as Label).text.begins_with("1 skill point"), "points label updates")
			tested_points = true

	# 2b''. The journal lists a quest once its flag is set.
	if _screen(main) == "run" and not game.controller.in_combat():
		game.controller.run.set_flag("mine_quest")
		game.controller.present()
		await process_frame
		_expect((main.get_node("%StatsPanel/%JournalText") as RichTextLabel).get_parsed_text().contains("Collapsed Mine"), "journal shows the mine quest")

	# 2c. A shop through the real buttons: town -> market -> buy -> sell -> leave.
	var tested_shop := false
	if _screen(main) == "run" and not game.controller.in_combat():
		game.controller.run.current_event_id = "town_millbrook"
		game.controller.run.phase = RunState.PHASE_EVENT
		game.controller.run.character.gold = 50
		game.controller.run.character.add_item("wolf_pelt")
		game.controller.present()
		await process_frame
		(main.get_node("%EventPanel/%Choices").get_child(0) as Button).pressed.emit()  # Visit the market
		await process_frame
		main.get_node("%EventPanel/%ContinueButton").pressed.emit()
		await process_frame
		var shop: Control = main.get_node("%EventPanel/%ShopPanel")
		_expect(shop.visible, "market opens the shop screen")
		var buy_row: Node = main.get_node("%EventPanel/%ShopPanel/%BuyList").get_child(0)
		(buy_row.get_child(1) as Button).pressed.emit()  # first item: healing potion
		await process_frame
		_expect(game.controller.run.character.gold == 40, "bought a potion for 10 (gold %d)" % game.controller.run.character.gold)
		var sold := false
		for row: Node in main.get_node("%EventPanel/%ShopPanel/%SellList").get_children():
			if (row.get_child(0) as Label).text.begins_with("Wolf Pelt"):
				(row.get_child(1) as Button).pressed.emit()
				sold = true
		await process_frame
		_expect(sold and game.controller.run.character.gold == 43, "sold the pelt for 3 (gold %d)" % game.controller.run.character.gold)
		_expect((main.get_node("%EventPanel/%ShopPanel/%ShopGold") as Label).text.begins_with("Your gold: 43"), "shop shows updated gold")
		main.get_node("%EventPanel/%ShopPanel/%LeaveButton").pressed.emit()
		await process_frame
		_expect(not shop.visible and (main.get_node("%EventPanel/%Choices").get_child_count() > 0), "leaving shows the next event")
		tested_shop = true

	# 3. A fight through the real buttons, including quitting and continuing mid-fight.
	var tested_combat := false
	if _screen(main) == "run" and not game.controller.in_combat():
		game.controller.run.current_event_id = "bandit_ambush"
		game.controller.run.phase = RunState.PHASE_EVENT
		game.controller.present()
		await process_frame
		var fight_button: Button = null
		for b: Node in main.get_node("%EventPanel/%Choices").get_children():
			if (b as Button).text.contains("Fight"):
				fight_button = b
		_expect(fight_button != null, "bandit ambush offers Fight")
		if fight_button != null:
			fight_button.pressed.emit()
			await process_frame
			main.get_node("%EventPanel/%ContinueButton").pressed.emit()
			await process_frame
			var combat: Control = main.get_node("%EventPanel/%CombatPanel")
			_expect(combat.visible, "Continue after 'Fight' opens the combat screen")
			_expect(main.get_node("%EventPanel/%CombatPanel/%Enemies").get_child_count() == 1, "one bandit shown")
			_expect(main.get_node("%EventPanel/%CombatPanel/%FleeButton").visible, "flee offered")
			# One round, then quit and continue mid-fight.
			await _step(main)
			if game.controller.in_combat():
				var round_before: int = game.controller.run.combat.round_number
				main.queue_free()
				await process_frame
				game.controller = null
				main = await _open_main()
				main.get_node("%StartPanel/%ContinueButton").pressed.emit()
				await process_frame
				_expect(main.get_node("%EventPanel/%CombatPanel").visible, "Continue resumes mid-fight")
				_expect(game.controller.run.combat.round_number == round_before, "same round after resume")
			var rounds := 0
			while game.controller != null and game.controller.in_combat() and rounds < 60:
				await _step(main)
				rounds += 1
			var result_text := (main.get_node("%EventPanel/%Result") as RichTextLabel).get_parsed_text()
			_expect(["Victory!", "You escaped", "Defeated"].any(func(w: String) -> bool: return result_text.contains(w)), "fight ends in an outcome (%s)" % result_text.left(60))
			tested_combat = true

	# 4. Play until the end screen.
	var steps := 0
	while _screen(main) == "run" and steps < MAX_STEPS:
		await _step(main)
		steps += 1
	_expect(_screen(main) == "end", "reached the end screen (%d steps)" % steps)
	_expect(not (main.get_node("%EndPanel/%Headline") as Label).text.is_empty(), "epitaph shown")
	_expect((main.get_node("%EndPanel/%Hall") as Label).text.contains("Smokey"), "hall of heroes lists the run")
	_expect(not root.get_node("/root/SaveManager").has_run(), "run save cleared after the end")

	# 5. New run from the end screen.
	main.get_node("%EndPanel/%NewRunButton").pressed.emit()
	await process_frame
	_expect(_screen(main) == "start", "back to start screen")
	_expect(not main.get_node("%StartPanel/%ContinueButton").visible, "no Continue after the run ended")

	main.queue_free()
	JsonIO.remove_with_backup(config.run_save_path)
	JsonIO.remove_with_backup(config.meta_save_path)
	if not (tested_continue and tested_inventory and tested_shop and tested_combat and tested_points):
		_failures.append("a section was skipped (resume %s, inventory %s, shop %s, combat %s)" % [tested_continue, tested_inventory, tested_shop, tested_combat])
	if _failures.is_empty():
		print("UI smoke: OK (resume: %s, inventory: %s, skill points: %s, shop: %s, combat: %s, %d steps to the end screen)" % [tested_continue, tested_inventory, tested_points, tested_shop, tested_combat, steps])
	else:
		for f: String in _failures:
			print("FAIL " + f)
	quit(0 if _failures.is_empty() else 1)


func _open_main() -> Node:
	var main: Node = (load(MAIN_SCENE) as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	return main


## One player action: press Continue if it's showing, else use a potion when low, else the first
## enabled choice (or, in a fight, the first enabled combat action).
func _step(main: Node) -> void:
	var cont: Button = main.get_node("%EventPanel/%ContinueButton")
	if cont.visible:
		cont.pressed.emit()
		await process_frame
		return
	var game: Node = root.get_node("/root/Game")
	var c: Character = game.controller.run.character
	if main.get_node("%EventPanel/%ShopPanel").visible:
		# Sell one thing if anything sells, otherwise leave.
		for row: Node in main.get_node("%EventPanel/%ShopPanel/%SellList").get_children():
			var sell := row.get_child(1) as Button if row.get_child_count() > 1 else null
			if sell != null and not sell.disabled:
				sell.pressed.emit()
				await process_frame
				return
		main.get_node("%EventPanel/%ShopPanel/%LeaveButton").pressed.emit()
		await process_frame
		return
	var use_buttons: Array[Button] = []
	for row: Node in main.get_node("%StatsPanel/%Bag").get_children():
		for b: Node in row.get_children():
			if b is Button and (b as Button).text == "Use":
				use_buttons.append(b)
	if not game.controller.in_combat():
		for b: Button in use_buttons:
			_expect(not b.disabled, "Use buttons work on an event screen (turn %d)" % game.controller.run.turn)
	if c.hp * 2 < c.max_hp and not use_buttons.is_empty() and not use_buttons[0].disabled:
		use_buttons[0].pressed.emit()
		await process_frame
		return
	if main.get_node("%EventPanel/%CombatPanel").visible:
		var round_before: int = game.controller.run.combat.round_number
		for b: Node in main.get_node("%EventPanel/%CombatPanel/%Actions").get_children():
			if b is Button and not b.disabled and not b.is_queued_for_deletion():
				b.pressed.emit()
				await process_frame
				_expect(not game.controller.in_combat() or game.controller.run.combat.round_number == round_before + 1, "combat action advances the round")
				return
		_failures.append("no enabled combat action")
		game.controller.run.phase = RunState.PHASE_ENDED
		return
	for b: Node in main.get_node("%EventPanel/%Choices").get_children():
		if b is Button and not b.disabled and not b.is_queued_for_deletion():
			b.pressed.emit()
			await process_frame
			_expect(cont.visible or _screen(main) != "run", "a choice leads to an outcome")
			return
	_failures.append("no enabled choice on '%s'" % game.controller.run.current_event_id)
	game.controller.run.phase = RunState.PHASE_ENDED  # bail out


func _screen(main: Node) -> String:
	if main.get_node("%StartPanel").visible:
		return "start"
	if main.get_node("%EndPanel").visible:
		return "end"
	return "run"


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
