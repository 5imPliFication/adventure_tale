class_name EndPanel
extends CenterContainer
## End-of-life screen: how the adventurer's story ended, plus the Hall of Heroes.

signal new_run_requested

const HALL_ROWS := 8

@onready var _headline: Label = %Headline
@onready var _summary: Label = %Summary
@onready var _hall: Label = %Hall
@onready var _new_run: Button = %NewRunButton


func _ready() -> void:
	_new_run.pressed.connect(new_run_requested.emit)


func show_summary(summary: Dictionary, meta: MetaState) -> void:
	_headline.text = "%s — %s" % [summary["name"], summary["epitaph"]]
	_summary.text = "Level %d %s · %d turns · %d gold" % [summary["level"], summary["class_name"], summary["turns"], summary["gold"]]
	var rows: PackedStringArray = []
	for i: int in mini(meta.hall_of_heroes.size(), HALL_ROWS):
		var h: Dictionary = meta.hall_of_heroes[i]
		rows.append("%s, level %d %s: %s" % [h.get("name", "?"), int(h.get("level", 1)), h.get("class_name", "?"), h.get("epitaph", "")])
	_hall.text = "\n".join(rows)
	_new_run.grab_focus()
