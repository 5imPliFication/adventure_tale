class_name Assets
extends RefCounted
## Finds art by naming convention: res://assets/<folder>/<id>.png (or .webp / .jpg).
## Returns null while a file doesn't exist yet, so the UI simply hides that slot until the art
## lands. Folder names and sizes are listed in docs/art-and-sound-list.md.

const ROOT := "res://assets/"
const IMAGE_EXTS: Array[String] = ["png", "webp", "jpg"]
## Folders whose files may also sit loose in res://assets/ (e.g. assets/dagger.png, assets/heart.png).
const ROOT_FALLBACK: Array[String] = ["items", "ui"]
## Icon frame drawn behind item icons and empty equipment slots (assets/ui/item_frame.png or assets/item_frame.png).
const ITEM_FRAME := "item_frame"

static var _cache: Dictionary = {}


## res://assets/<folder>/<id>.<ext>, or null.
static func texture(folder: String, id: String) -> Texture2D:
	if id.is_empty():
		return null
	var key := folder + "/" + id
	if _cache.has(key):
		return _cache[key]
	var tex: Texture2D = _find("%s%s/%s" % [ROOT, folder, id])
	if tex == null and folder in ROOT_FALLBACK:
		tex = _find(ROOT + id)
	_cache[key] = tex
	return tex


static func _find(base: String) -> Texture2D:
	for ext: String in IMAGE_EXTS:
		var tex := load_path("%s.%s" % [base, ext])
		if tex != null:
			return tex
	return null


## An item's icon: its "icon" path if set, else items/<id>.
static func item_texture(id: String, db: GameDB) -> Texture2D:
	var tex := load_path(str(db.item_def(id).get("icon", ""))) if not id.is_empty() else null
	return tex if tex != null else texture("items", id)


## Item icon on the item frame (either may be missing). Empty `id` = an empty slot frame. Null if
## there's nothing to draw. Pixel art stays crisp (nearest filtering).
static func item_icon(id: String, db: GameDB, size: int, empty_slot: String = "") -> Control:
	var frame := texture("ui", ITEM_FRAME)
	var icon := item_texture(id, db) if not id.is_empty() else texture("slots", empty_slot)
	if frame == null and icon == null:
		return null
	var box := Control.new()
	box.custom_minimum_size = Vector2(size, size)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for tex: Texture2D in [frame, icon]:
		if tex == null:
			continue
		var rect := _rect(tex, size)
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		if tex == icon and id.is_empty():
			rect.modulate = Color(1, 1, 1, 0.35)  # empty-slot silhouette
		box.add_child(rect)
	return box


static func _rect(tex: Texture2D, size: int) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = tex
	rect.custom_minimum_size = Vector2(size, size)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## Loads a full res:// path if it exists, else null.
static func load_path(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## Event art: the event's own "image", else assets/events/<id>, else assets/locations/<location>.
static func event_texture(view: Dictionary) -> Texture2D:
	var tex := load_path(str(view.get("image", "")))
	if tex == null:
		tex = texture("events", str(view.get("id", "")))
	if tex == null:
		tex = texture("locations", str(view.get("location", "")))
	return tex


## Small square icon (items, statuses, traits, elements), or null. `size` is in pixels.
static func icon_rect(folder: String, id: String, size: int) -> TextureRect:
	var tex := texture(folder, id)
	if tex == null:
		return null
	return _rect(tex, size)


## Forget cached lookups (e.g. after new files were imported while the game runs in the editor).
static func clear_cache() -> void:
	_cache.clear()
