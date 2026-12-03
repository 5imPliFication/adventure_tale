extends Node
## Plays sound effects and music by id. Files are found by convention:
##   res://assets/sfx/<cue>.ogg      (or <cue>_1.ogg, <cue>_2.ogg ... for random variations; .wav/.mp3 work too)
##   res://assets/music/<track>.ogg  (looped)
## Missing files are skipped silently, so sounds appear as they're added. Cue ids come from
## RunController.CUES plus the UI cues in UI_CUES; docs/art-and-sound-list.md lists them all.
## Listens to EventBus, so neither the rules nor the panels need to know about audio.

const SFX_DIR := "res://assets/sfx/"
const MUSIC_DIR := "res://assets/music/"
const EXTS: Array[String] = ["ogg", "wav", "mp3"]
const MAX_VARIATIONS := 6
const VOICES := 8
## Gap between cues fired by the same moment, so they don't all land on one frame.
const CUE_STAGGER := 0.09
const MUSIC_FADE := 0.8
## Cues the UI fires itself (the rest come from the run's outcomes and fights).
const UI_CUES: Array[String] = ["click", "hover", "tab", "open_panel", "close_panel", "equip", "unequip",
	"spend_point", "buy", "sell", "error", "player_death", "retire"]

var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _music: Array[AudioStreamPlayer] = []
var _active_music := 0
var _music_id := ""
var _streams: Dictionary = {}  # cue id -> Array of AudioStream (empty when no file)
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i: int in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = Settings.SFX_BUS
		add_child(p)
		_voices.append(p)
	for i: int in 2:
		var m := AudioStreamPlayer.new()
		m.bus = Settings.MUSIC_BUS
		m.volume_db = -80.0
		add_child(m)
		_music.append(m)
	EventBus.sfx.connect(play)
	EventBus.music.connect(play_music)
	EventBus.event_presented.connect(func(view: Dictionary) -> void: play_music(str(view.get("music", ""))))
	EventBus.shop_updated.connect(func(view: Dictionary) -> void: play_music(str(view.get("music", ""))))
	EventBus.combat_updated.connect(func(view: Dictionary) -> void:
		play_music(str(view.get("music", "")))
		play_cues(view.get("cues", [])))
	EventBus.outcome_resolved.connect(func(outcome: Dictionary) -> void: play_cues(outcome.get("cues", [])))
	get_tree().node_added.connect(_on_node_added)


## Plays one cue (a random variation if several exist). Does nothing if there's no file for it.
func play(cue: String) -> void:
	var options := _streams_for(cue)
	if options.is_empty():
		return
	var p := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	p.stream = options[_rng.randi() % options.size()]
	p.pitch_scale = _rng.randf_range(0.96, 1.04) if options.size() == 1 else 1.0
	p.play()


## Plays several cues a beat apart, in order.
func play_cues(cues: Array) -> void:
	var delay := 0.0
	for cue: Variant in cues:
		if _streams_for(str(cue)).is_empty():
			continue
		if delay <= 0.0:
			play(str(cue))
		else:
			get_tree().create_timer(delay).timeout.connect(play.bind(str(cue)))
		delay += CUE_STAGGER


## Cross-fades to a looping track. "" or a track with no file fades the music out.
func play_music(track: String) -> void:
	if track == _music_id:
		return
	_music_id = track
	var stream := _load_stream(MUSIC_DIR + track) if not track.is_empty() else null
	var old := _music[_active_music]
	_fade(old, -80.0, true)
	if stream == null:
		return
	_active_music = 1 - _active_music
	var player := _music[_active_music]
	_set_loop(stream)
	player.stream = stream
	player.volume_db = -40.0
	player.play()
	_fade(player, 0.0, false)


func current_music() -> String:
	return _music_id


func has_cue(cue: String) -> bool:
	return not _streams_for(cue).is_empty()


func _streams_for(cue: String) -> Array:
	if cue.is_empty():
		return []
	if _streams.has(cue):
		return _streams[cue]
	var found: Array = []
	var single := _load_stream(SFX_DIR + cue)
	if single != null:
		found.append(single)
	for i: int in range(1, MAX_VARIATIONS + 1):
		var variation := _load_stream("%s%s_%d" % [SFX_DIR, cue, i])
		if variation != null:
			found.append(variation)
	_streams[cue] = found
	return found


## `base` is a path without extension.
func _load_stream(base: String) -> AudioStream:
	for ext: String in EXTS:
		var path := "%s.%s" % [base, ext]
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null


func _set_loop(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD


func _fade(player: AudioStreamPlayer, to_db: float, stop_after: bool) -> void:
	if not player.playing:
		return
	var tween := create_tween()
	tween.tween_property(player, "volume_db", to_db, MUSIC_FADE)
	if stop_after:
		tween.tween_callback(player.stop)


## Every button in the game clicks; tab bars make a tab sound. Hover is very quiet by design
## (and only plays if assets/sfx/hover.ogg exists).
func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		var button := node as BaseButton
		button.pressed.connect(func() -> void: play("click"))
		button.mouse_entered.connect(func() -> void:
			if not button.disabled:
				play("hover"))
	elif node is TabContainer:
		(node as TabContainer).tab_changed.connect(func(_i: int) -> void: play("tab"))
