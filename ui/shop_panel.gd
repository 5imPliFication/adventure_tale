class_name ShopPanel
extends VBoxContainer
## A shop: what's for sale (buy), what the shop will take from your bag (sell), and Leave.
## Equipped items aren't listed for sale; unequip them in the Inventory tab first.

signal buy_chosen(item_id: String)
signal sell_chosen(item_id: String)
signal leave_chosen

const MUTED := Color(0.6, 0.62, 0.66)
const GOLD := Color(0.85, 0.64, 0.25)

@onready var _name: Label = %ShopName
@onready var _greeting: Label = %Greeting
@onready var _gold: Label = %ShopGold
@onready var _buy: VBoxContainer = %BuyList
@onready var _sell: VBoxContainer = %SellList
@onready var _leave: Button = %LeaveButton


func _ready() -> void:
	_leave.pressed.connect(leave_chosen.emit)


func show_view(view: Dictionary) -> void:
	_name.text = view["name"]
	_show_keeper(str(view["id"]))
	_greeting.text = view["greeting"]
	var discount := float(view["discount"])
	_gold.text = "Your gold: %d" % view["gold"]
	if discount >= 0.005:
		_gold.text += "    ·    CHA haggling: %d%% better prices" % roundi(discount * 100)
	elif discount <= -0.005:
		_gold.text += "    ·    Low CHA: %d%% worse prices" % roundi(-discount * 100)
	_free_children(_buy)
	for entry: Dictionary in view["buy"]:
		var label_text: String = entry["name"]
		if int(entry["left"]) > 0:
			label_text += "  (%d left)" % entry["left"]
		var item_id: String = entry["item"]
		_buy.add_child(_row(item_id, label_text, entry["stats"], entry["description"], "Buy %d g" % entry["price"],
			entry["enabled"], entry["reason"], func() -> void: buy_chosen.emit(item_id)))
	_free_children(_sell)
	for entry: Dictionary in view["sell"]:
		var label_text: String = entry["name"] + (" ×%d" % entry["count"] if int(entry["count"]) > 1 else "")
		var item_id: String = entry["item"]
		var button_text := "Sell %d g" % entry["price"] if entry["enabled"] else "—"
		_sell.add_child(_row(item_id, label_text, entry["stats"], entry["description"], button_text,
			entry["enabled"], entry["reason"], func() -> void: sell_chosen.emit(item_id)))
	if view["sell"].is_empty():
		var empty := Label.new()
		empty.text = "(your bag is empty)"
		empty.add_theme_color_override("font_color", MUTED)
		_sell.add_child(empty)
	_leave.grab_focus()


func _row(item_id: String, title: String, stats: String, description: String, button_text: String, enabled: bool, reason: String, on_press: Callable) -> Control:
	var row := HBoxContainer.new()
	var icon := Assets.item_icon(item_id, GameData.db, 32)
	if icon != null:
		row.add_child(icon)
	var label := Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.text = title + ("\n" + stats if not stats.is_empty() else "")
	label.tooltip_text = description
	if not enabled:
		label.add_theme_color_override("font_color", MUTED)
	row.add_child(label)
	var button := Button.new()
	button.text = button_text
	button.custom_minimum_size = Vector2(96, 0)
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = not enabled
	button.tooltip_text = reason
	button.pressed.connect(on_press)
	row.add_child(button)
	return row


## Optional shopkeeper / storefront art (assets/shops/<id>.png), above the shop name.
func _show_keeper(shop_id: String) -> void:
	var art := get_node_or_null("KeeperArt") as TextureRect
	var tex := Assets.texture("shops", shop_id)
	if tex == null:
		if art != null:
			art.visible = false
		return
	if art == null:
		art = TextureRect.new()
		art.name = "KeeperArt"
		art.custom_minimum_size = Vector2(0, 160)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(art)
		move_child(art, 0)
	art.texture = tex
	art.visible = true


func _free_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
