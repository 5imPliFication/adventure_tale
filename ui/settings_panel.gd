class_name SettingsPanel
extends PanelContainer
## Settings overlay: fullscreen, UI scale, master / music / sound-effect volume. Changes apply immediately.

signal closed

@onready var _fullscreen: CheckButton = %Fullscreen
@onready var _scale: HSlider = %UiScale
@onready var _scale_label: Label = %UiScaleLabel
@onready var _volume: HSlider = %Volume
@onready var _volume_label: Label = %VolumeLabel
@onready var _music: HSlider = %Music
@onready var _music_label: Label = %MusicLabel
@onready var _sfx: HSlider = %Sfx
@onready var _sfx_label: Label = %SfxLabel
@onready var _close: Button = %CloseButton


func _ready() -> void:
	_scale.min_value = Settings.UI_SCALE_RANGE.x
	_scale.max_value = Settings.UI_SCALE_RANGE.y
	_close.pressed.connect(_close_panel)
	_fullscreen.toggled.connect(func(_on: bool) -> void: _commit())
	_scale.drag_ended.connect(func(_changed: bool) -> void: _commit())
	_scale.value_changed.connect(func(v: float) -> void: _scale_label.text = "UI scale: %d%%" % roundi(v * 100))
	for slider: HSlider in [_volume, _music, _sfx]:
		slider.value_changed.connect(func(_v: float) -> void:
			_update_labels()
			_commit())
	# Let the player hear the effects level while dragging.
	_sfx.drag_ended.connect(func(_changed: bool) -> void: EventBus.sfx.emit("dice_roll"))


func open() -> void:
	_fullscreen.set_pressed_no_signal(Settings.fullscreen)
	_scale.set_value_no_signal(Settings.ui_scale)
	_volume.set_value_no_signal(Settings.master_volume)
	_music.set_value_no_signal(Settings.music_volume)
	_sfx.set_value_no_signal(Settings.sfx_volume)
	_scale_label.text = "UI scale: %d%%" % roundi(Settings.ui_scale * 100)
	_update_labels()
	show()
	EventBus.sfx.emit("open_panel")
	_close.grab_focus()


func _update_labels() -> void:
	_volume_label.text = "Master volume: %d%%" % roundi(_volume.value * 100)
	_music_label.text = "Music: %d%%" % roundi(_music.value * 100)
	_sfx_label.text = "Sound effects: %d%%" % roundi(_sfx.value * 100)


func _commit() -> void:
	Settings.set_values(_fullscreen.button_pressed, _scale.value, _volume.value, _music.value, _sfx.value)


func _close_panel() -> void:
	hide()
	EventBus.sfx.emit("close_panel")
	closed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close_panel()
