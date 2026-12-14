class_name Sfx
extends Node
## Plays sound effects from GameData.SOUNDS. A few players are shared, so many
## sounds can overlap, and each play varies its pitch a little so repeats
## don't sound identical. Use: main.sfx.play("dagger_hit").

const VOICES := 8

var _players: Array[AudioStreamPlayer] = []
var _streams := {}
var _next := 0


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


func play(id: String) -> void:
	if not _streams.has(id):
		return
	var def: Dictionary = GameData.SOUNDS[id]
	# Use a free voice; if all are busy, cut the oldest one
	var p: AudioStreamPlayer = null
	for i in VOICES:
		var cand := _players[(_next + i) % VOICES]
		if not cand.playing:
			p = cand
			break
	if p == null:
		p = _players[_next]
	_next = (_players.find(p) + 1) % VOICES
	p.stream = _streams[id]
	p.volume_db = float(def.get("volume_db", 0.0)) + GameData.SFX_VOLUME_DB
	var vary: float = def.get("pitch_vary", 0.0)
	p.pitch_scale = randf_range(1.0 - vary, 1.0 + vary)
	p.play()
