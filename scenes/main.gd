extends Control
## Switches between the start, run, and end screens, and routes EventBus signals to the panels.

@onready var _start: StartPanel = %StartPanel
@onready var _run_view: Control = %RunView
@onready var _end: EndPanel = %EndPanel
@onready var _stats: StatsPanel = %StatsPanel
@onready var _event: EventPanel = %EventPanel
@onready var _scroll: ScrollContainer = %EventScroll
@onready var _help: HelpPanel = %HelpPanel
@onready var _settings: SettingsPanel = %SettingsPanel
@onready var _dim: ColorRect = %Dim

## Set when the run ends; shown after the player reads the final outcome.
var _pending_summary: Dictionary = {}
var _showing_outcome := false


func _ready() -> void:
	EventBus.run_started.connect(_on_run_started)
	EventBus.event_presented.connect(_on_event_presented)
	EventBus.outcome_resolved.connect(_on_outcome_resolved)
	EventBus.character_changed.connect(_on_character_changed)
	EventBus.run_ended.connect(_on_run_ended)
	EventBus.notice.connect(_event.show_notice)
	EventBus.combat_updated.connect(_on_combat_updated)
	EventBus.shop_updated.connect(_on_shop_updated)
	_event.item_used.connect(Game.use_item)
	_event.shop_buy.connect(Game.shop_buy)
	_event.shop_sell.connect(Game.shop_sell)
	_event.shop_leave.connect(Game.leave_shop)
	_stats.item_equipped.connect(Game.equip)
	_stats.slot_unequipped.connect(Game.unequip)
	_event.combat_action.connect(Game.combat_act)
	_event.combat_flee.connect(Game.combat_flee)
	_event.combat_parley.connect(Game.combat_parley)
	_stats.stat_raised.connect(Game.spend_point)
	_start.start_requested.connect(_on_start_requested)
	_start.continue_requested.connect(_on_continue_requested)
	_start.settings_requested.connect(_open_settings)
	%HelpButton.pressed.connect(_open_help)
	%SettingsButton.pressed.connect(_open_settings)
	_help.closed.connect(func() -> void: _dim.visible = false)
	_settings.closed.connect(func() -> void: _dim.visible = false)
	_end.new_run_requested.connect(_show_start)
	_event.choice_selected.connect(Game.choose)
	_event.continue_pressed.connect(_on_continue_pressed)
	_stats.item_used.connect(Game.use_item)
	var background := Assets.texture("ui", "background")
	if background != null:
		var rect := TextureRect.new()
		rect.texture = background
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		$Background.add_child(rect)
	_show_start()


func _open_help() -> void:
	_settings.hide()
	_dim.visible = true
	_help.open(GameData.db)


func _open_settings() -> void:
	_help.hide()
	_dim.visible = true
	_settings.open()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F1 and not _help.visible:
		get_viewport().set_input_as_handled()
		_open_help()


func _show_start() -> void:
	_pending_summary = {}
	_start.setup(GameData.db, Game.has_saved_run(), Game.meta)
	_show(_start)
	EventBus.music.emit(_music_rule("title"))


func _show(screen: Control) -> void:
	for s: Control in [_start, _run_view, _end]:
		s.visible = s == screen


func _on_start_requested(class_id: String, display_name: String, race_id: String, difficulty: String) -> void:
	if not Game.start_new_run(class_id, display_name, race_id, difficulty):
		push_error("Could not start a run as '%s'" % class_id)


func _on_continue_requested() -> void:
	if not Game.continue_run():
		_show_start()


func _on_run_started() -> void:
	_pending_summary = {}
	_show(_run_view)


func _on_event_presented(view: Dictionary) -> void:
	_showing_outcome = false
	_event.show_event(view)
	_scroll.scroll_vertical = 0
	_on_character_changed()  # item buttons depend on the phase, not just the character


func _on_outcome_resolved(outcome: Dictionary) -> void:
	_showing_outcome = true
	_event.show_outcome(outcome, "Continue")


func _on_combat_updated(view: Dictionary) -> void:
	_showing_outcome = false
	_event.show_combat(view)
	_on_character_changed()  # item buttons become usable when a fight starts


func _on_shop_updated(view: Dictionary) -> void:
	_showing_outcome = false
	_event.show_shop(view)
	_on_character_changed()


func _on_character_changed() -> void:
	if Game.controller != null:
		_stats.refresh(Game.controller)


func _on_run_ended(summary: Dictionary) -> void:
	_pending_summary = summary
	EventBus.sfx.emit("player_death" if str(summary.get("reason", "")) == "died" else "retire")
	_event.set_continue_label("The end...")
	# A run can also end outside an outcome (e.g. a harmful item); there's no outcome to read then.
	if not _showing_outcome:
		_on_continue_pressed()


func _on_continue_pressed() -> void:
	if not _pending_summary.is_empty():
		_end.show_summary(_pending_summary, Game.meta)
		_show(_end)
		EventBus.music.emit(_music_rule("end"))
	else:
		Game.advance()


func _music_rule(key: String) -> String:
	return str((GameData.db.rule("music", {}) as Dictionary).get(key, ""))
