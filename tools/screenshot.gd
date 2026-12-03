extends SceneTree
## Renders the main screens to PNGs for a quick visual check (needs a display).
##   godot --path . -s tools/screenshot.gd -- <output_dir>

var _out := "user://screenshots"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	var config: Node = root.get_node("/root/Config")
	config.run_save_path = "user://shots/run.json"
	config.meta_save_path = "user://shots/meta.json"
	JsonIO.remove_with_backup(config.run_save_path)
	JsonIO.remove_with_backup(config.meta_save_path)
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _settle()
	await _shot("1_start")
	(main.get_node("%StartPanel/%NameEdit") as LineEdit).text = "Mira"
	main.get_node("%StartPanel/%StartButton").pressed.emit()
	await _settle()
	var game: Node = root.get_node("/root/Game")
	var rc: RunController = game.controller
	rc.run.character.add_item("wolf_pelt", 2)
	rc.run.character.add_item("ring_of_protection")
	rc.run.character.add_item("gemstone")
	rc.run.character.gold = 60
	rc.run.character.skill_points = 5
	_goto(rc, "town_millbrook")
	await _settle()
	await _shot("2_event")
	main.get_node("%StatsPanel").show_inventory_tab()
	await _settle()
	await _shot("3_inventory")
	rc.choose(0)
	rc.advance()
	await _settle()
	await _shot("4_shop")
	rc.leave_shop()
	_goto(rc, "goblin_fight")
	rc.choose(0)
	rc.advance()
	rc.combat_act("weapon_attack", 0)
	CombatRules.add_status(rc.run.combat.player_statuses, "fortify", 2, rc.db)
	CombatRules.add_status(rc.run.combat.player_statuses, "bleed", 1, rc.db)
	for e: Dictionary in rc.run.combat.enemies:
		CombatRules.add_status(e["statuses"], "burn", 2, rc.db)
	rc.run.combat.round_number = 7
	EffectApplier.apply({"add_companion": "wolf_companion"}, rc.run, rc.db, rc.dice)
	rc.present()
	await _settle()
	await _shot("5_combat")
	rc.run.combat = null  # skip the rest of the fight
	rc.run.character.skill_points = 9
	rc.run.flags["allknower_passed"] = true
	_goto(rc, "allknower_chamber")
	main.get_node("%StatsPanel")._tabs.current_tab = 0
	await _settle()
	await _shot("6_allknower")
	rc.choose(0)
	await _settle()
	await _shot("7_gift")
	rc.run.set_flag("mine_quest")
	rc.run.set_flag("bounty_accepted")
	rc.run.set_flag("bounty_done")
	rc.present()
	main.get_node("%StatsPanel")._tabs.current_tab = 2
	await _settle()
	await _shot("8_journal")
	main._open_help()
	await _settle()
	await _shot("9_help")
	JsonIO.remove_with_backup(config.run_save_path)
	JsonIO.remove_with_backup(config.meta_save_path)
	quit()


func _goto(rc: RunController, event_id: String) -> void:
	rc.run.current_event_id = event_id
	rc.run.phase = RunState.PHASE_EVENT
	rc.present()


func _settle() -> void:
	for i: int in 4:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := _out.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("saved ", path)
