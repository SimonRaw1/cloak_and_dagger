class_name Sfx
extends Node
## Plays sound effects from GameData.SOUNDS. A few players are shared, so many
## sounds can overlap, and each play varies its pitch a little so repeats
## don't sound identical. Use: main.sfx.play("dagger_hit").

const VOICES := 8

var _players: Array[AudioStreamPlayer] = []
var _streams := {}
var _next := 0
var started := {}  # sound id -> how many times it has started (for testing)
var _last := {}    # sound id -> when it last started (msec)


func _ready() -> void:
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for id in GameData.SOUNDS:
		var path: String = GameData.SOUNDS[id]["file"]
		if ResourceLoader.exists(path):
			_streams[id] = load(path)
		else:
			push_warning("Sound file missing: " + path)


## Plays a sound. If its entry has "copies" above 1, it plays that many times,
## each starting a random "gap" apart, so they overlap (a flurry of knives).
##
## Sounds that happen very often can set "min_gap" (seconds: skip a play that
## comes sooner than this after the last one) and "max_voices" (at most this
## many of it at once). They never cut off another sound to get a voice.
func play(id: String) -> void:
	if not _streams.has(id):
		return
	var def: Dictionary = GameData.SOUNDS[id]
	var now := Time.get_ticks_msec()
	if def.has("min_gap") and now - int(_last.get(id, -100000)) < int(float(def["min_gap"]) * 1000.0):
		return
	if def.has("max_voices"):
		var n := 0
		for pl in _players:
			if pl.playing and pl.stream == _streams[id]:
				n += 1
		if n >= int(def["max_voices"]):
			return
	_last[id] = now
	var copies: int = def.get("copies", 1)
	_play_one(id)
	var at := 0.0
	var gap: Array = def.get("gap", [0.04, 0.07])
	for i in copies - 1:
		at += randf_range(gap[0], gap[1])
		get_tree().create_timer(at, false).timeout.connect(_play_one.bind(id))


func _play_one(id: String) -> void:
	var def: Dictionary = GameData.SOUNDS[id]
	started[id] = int(started.get(id, 0)) + 1
	# Use a free voice; if all are busy, cut the oldest one
	var p: AudioStreamPlayer = null
	for i in VOICES:
		var cand := _players[(_next + i) % VOICES]
		if not cand.playing:
			p = cand
			break
	if p == null:
		if def.has("max_voices"):
			return  # a frequent sound never cuts off another one
		p = _players[_next]
	_next = (_players.find(p) + 1) % VOICES
	p.stream = _streams[id]
	p.volume_db = float(def.get("volume_db", 0.0)) + GameData.SFX_VOLUME_DB
	var vary: float = def.get("pitch_vary", 0.0)
	p.pitch_scale = randf_range(1.0 - vary, 1.0 + vary)
	p.play()
