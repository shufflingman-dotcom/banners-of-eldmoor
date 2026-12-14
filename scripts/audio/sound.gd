extends Node
## Autoload "Sound": music, sound effects and the player's volume settings.
##
## Music is picked automatically from whatever screen is showing (realm theme on
## the title, setup and map; battle theme while a BattleScreen is open), and every
## button gets a click, so most of the game never has to mention sound at all.
## Call Sound.play("name") for an event sound; names are the files in
## res://assets/audio/sfx/ without ".ogg".

const MUSIC_DIR := "res://assets/audio/music/"
const SFX_DIR := "res://assets/audio/sfx/"
const SETTINGS_PATH := "user://settings.cfg"
const FADE_TIME := 1.2

## Per-effect loudness trim in dB so every sound sits at a similar level.
const SFX_TRIM := {
	"click": -8.0, "select": -6.0, "coins": -5.0, "hire": -4.0, "build": 2.0,
	"march": 1.0, "clash": -2.0, "victory": -1.0, "defeat": -1.0, "turn": -5.0, "error": -5.0,
}
const VOICES := 8

var music_volume := 0.6
var sfx_volume := 0.8
var muted := false

var _music_bus := -1
var _sfx_bus := -1
var _players: Array[AudioStreamPlayer] = []  # two, for cross-fades
var _active := 0
var _current_track := ""
var _resume_at := {}  # track -> seconds, so the realm theme picks up where it left off
var _voices: Array[AudioStreamPlayer] = []
var _cache := {}
var _last_sfx_frame := -1
var _battles_open := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music_bus = _ensure_bus("Music")
	_sfx_bus = _ensure_bus("SFX")
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		p.volume_db = -80.0
		add_child(p)
		_players.append(p)
	for i in VOICES:
		var v := AudioStreamPlayer.new()
		v.bus = "SFX"
		add_child(v)
		_voices.append(v)
	load_settings()
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	# Stop and drop every stream so nothing is left playing when the game quits.
	for p in _players + _voices:
		p.stop()
		p.stream = null
	_cache.clear()


# ------------------------------------------------------------ settings

func set_music_volume(v: float) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	_apply_volumes()


func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	_apply_volumes()


func set_muted(m: bool) -> void:
	muted = m
	_apply_volumes()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		music_volume = clampf(float(cfg.get_value("audio", "music", music_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
		muted = bool(cfg.get_value("audio", "muted", muted))
	_apply_volumes()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)  # keep any other sections
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "muted", muted)
	cfg.save(SETTINGS_PATH)


func _apply_volumes() -> void:
	_set_bus(_music_bus, 0.0 if muted else music_volume)
	_set_bus(_sfx_bus, 0.0 if muted else sfx_volume)


func _set_bus(idx: int, linear: float) -> void:
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	# Square the slider value so the low end of the slider is usable.
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear * linear, 0.0001)))


func _ensure_bus(bus_name: String) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")
	return idx


# ------------------------------------------------------------ effects

## Plays a one-shot effect. pitch_jitter adds a little variety to repeated sounds.
func play(sfx_name: String, pitch_jitter := 0.0) -> void:
	var stream := _load(SFX_DIR + sfx_name + ".ogg")
	if stream == null:
		return
	_last_sfx_frame = Engine.get_process_frames()
	var v := _free_voice()
	v.stream = stream
	v.volume_db = SFX_TRIM.get(sfx_name, 0.0)
	v.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	v.play()


func _free_voice() -> AudioStreamPlayer:
	var oldest := _voices[0]
	for v in _voices:
		if not v.playing:
			return v
		if v.get_playback_position() > oldest.get_playback_position():
			oldest = v
	return oldest


func _load(path: String) -> AudioStream:
	if _cache.has(path):
		return _cache[path]
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	_cache[path] = s
	return s


# ------------------------------------------------------------ music

## Cross-fades to a looping track ("realm_theme", "battle_theme"); "" fades out.
func play_music(track: String, from_start := false) -> void:
	if track == _current_track:
		return
	var old := _players[_active]
	if _current_track != "" and old.playing:
		_resume_at[_current_track] = old.get_playback_position()
	_current_track = track
	_fade(old, -80.0, true)
	if track == "":
		return
	var stream := _load(MUSIC_DIR + track + ".ogg")
	if stream == null:
		return
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	_active = 1 - _active
	var p := _players[_active]
	p.stream = stream
	p.volume_db = -40.0
	var at: float = 0.0 if from_start else _resume_at.get(track, 0.0)
	p.play(at)
	_fade(p, 0.0, false)


## Briefly lowers the music so a stinger (victory, defeat) can be heard.
func duck_music(seconds := 3.0) -> void:
	var p := _players[_active]
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -14.0, 0.2)
	tw.tween_interval(seconds)
	tw.tween_property(p, "volume_db", 0.0, 1.5)


func _fade(p: AudioStreamPlayer, to_db: float, stop_after: bool) -> void:
	if p.has_meta("tween"):
		var old_tw: Tween = p.get_meta("tween")
		if old_tw and old_tw.is_valid():
			old_tw.kill()
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_SINE)
	tw.tween_property(p, "volume_db", to_db, FADE_TIME)
	if stop_after:
		tw.tween_callback(p.stop)
	p.set_meta("tween", tw)


# ------------------------------------------------------------ automatic hooks

func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		var b := node as BaseButton
		if not b.has_meta("silent") and not b.pressed.is_connected(_on_button_pressed):
			b.pressed.connect(_on_button_pressed)
	elif node is BattleScreen:
		_battles_open += 1
		play_music("battle_theme", true)
		node.tree_exiting.connect(_on_battle_closed)
	elif node is TitleScreen or node is SetupScreen or node is GameScreen:
		if _battles_open == 0:
			play_music("realm_theme")


func _on_button_pressed() -> void:
	# The button's own handler runs first; if it already made a sound, skip the click.
	if Engine.get_process_frames() == _last_sfx_frame:
		return
	play("click", 0.04)


func _on_battle_closed() -> void:
	_battles_open = maxi(0, _battles_open - 1)
	if _battles_open == 0:
		play_music("realm_theme")
