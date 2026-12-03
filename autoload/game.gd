extends Node
## Owns the active RunController and the MetaState, forwards their signals to the EventBus,
## and autosaves at every step. UI calls the methods here; it never touches saves directly.

var controller: RunController
var meta: MetaState


func _ready() -> void:
	meta = SaveManager.load_meta()


func has_saved_run() -> bool:
	return SaveManager.has_run()


func start_new_run(class_id: String, display_name: String, race_id: String = "", difficulty: String = "normal") -> bool:
	var c := _new_controller()
	if not c.start_new(class_id, display_name, 0, race_id, difficulty):
		return false
	meta.runs_started += 1
	SaveManager.save_meta(meta)
	EventBus.run_started.emit()
	c.present()
	return true


## Loads the saved run. Returns false (and discards the save) if it can't be resumed.
func continue_run() -> bool:
	var state := RunState.from_dict(SaveManager.load_run_data())
	var c := _new_controller()
	if not c.resume(state):
		SaveManager.clear_run()
		controller = null
		return false
	EventBus.run_started.emit()
	c.present()
	return true


func is_run_active() -> bool:
	return controller != null and controller.is_active()


func choose(index: int) -> void:
	if controller != null:
		controller.choose(index)


func advance() -> void:
	if controller != null:
		controller.advance()


func combat_act(action_id: String, target: int) -> void:
	if controller != null:
		controller.combat_act(action_id, target)


func combat_flee() -> void:
	if controller != null:
		controller.combat_flee()


func combat_parley() -> void:
	if controller != null:
		controller.combat_parley()


func spend_point(stat: String) -> void:
	if controller != null and controller.spend_point(stat):
		EventBus.sfx.emit("spend_point")
		_save_run()


func equip(item_id: String) -> void:
	if controller != null and controller.equip(item_id):
		EventBus.sfx.emit("equip")
		_save_run()


func unequip(slot: String) -> void:
	if controller != null and controller.unequip(slot):
		EventBus.sfx.emit("unequip")
		_save_run()


func shop_buy(item_id: String) -> void:
	if controller != null:
		EventBus.sfx.emit("buy" if controller.shop_buy(item_id) else "error")


func shop_sell(item_id: String) -> void:
	if controller != null:
		EventBus.sfx.emit("sell" if controller.shop_sell(item_id) else "error")


func leave_shop() -> void:
	if controller != null:
		controller.leave_shop()


func use_item(id: String) -> void:
	if controller == null:
		return
	var in_fight := controller.in_combat()
	var lines := controller.use_item(id)
	if not lines.is_empty():
		if not in_fight:  # in a fight the round's own cues include it
			EventBus.sfx.emit("use_item")
		EventBus.notice.emit(lines)


func _new_controller() -> RunController:
	controller = RunController.new(GameData.db)
	# Connected before start_new() so the first event reaches the UI.
	controller.event_presented.connect(_on_event_presented)
	controller.outcome_resolved.connect(_on_outcome_resolved)
	controller.character_changed.connect(EventBus.character_changed.emit)
	controller.run_ended.connect(_on_run_ended)
	controller.combat_updated.connect(_on_combat_updated)
	controller.shop_updated.connect(_on_shop_updated)
	return controller


func _on_event_presented(view: Dictionary) -> void:
	EventBus.event_presented.emit(view)
	_save_run()


func _on_combat_updated(view: Dictionary) -> void:
	EventBus.combat_updated.emit(view)
	_save_run()


func _on_shop_updated(view: Dictionary) -> void:
	EventBus.shop_updated.emit(view)
	_save_run()


func _on_outcome_resolved(outcome: Dictionary) -> void:
	EventBus.outcome_resolved.emit(outcome)
	_save_run()


func _on_run_ended(summary: Dictionary) -> void:
	SaveManager.clear_run()
	meta.record_run(summary, int(GameData.db.rule("hall_of_heroes_size", 50)))
	SaveManager.save_meta(meta)
	EventBus.run_ended.emit(summary)


func _save_run() -> void:
	if is_run_active():
		SaveManager.save_run(controller.to_save_data())
