class_name Sfx
extends Node
## Plays sound effects from GameData.SOUNDS. A few players are shared, so many
## sounds can overlap, and each play varies its pitch a little so repeats
## don't sound identical. Use: main.sfx.play("dagger_hit").

const VOICES := 16

var _players: Array[AudioStreamPlayer] = []
var _streams := {}
var _next := 0
var started := {}  # sound id -> how many times it has started (for testing)
var _last := {}    # sound id -> when it last started (msec)
var _loops := {}   # looping sound id -> its own AudioStreamPlayer
var _variants := {}  # sound id -> all its takes, for sounds with "variants"


func _ready() -> void:
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for id in GameData.SOUNDS:
		var path: String = GameData.SOUNDS[id]["file"]
		if GameData.SOUNDS[id].has("variants"):
			var takes := []
			for k in int(GameData.SOUNDS[id]["variants"]):
				var vp := path % (k + 1)
				if ResourceLoader.exists(vp):
					takes.append(load(vp))
			if takes.is_empty():
				push_warning("Sound files missing: " + path)
			else:
				_variants[id] = takes
				_streams[id] = takes[0]
			continue
		if ResourceLoader.exists(path):
			_streams[id] = load(path)
			if GameData.SOUNDS[id].get("loop", false):
				_make_loop(id)
		else:
			push_warning("Sound file missing: " + path)


## Plays a sound. If its entry has "copies" above 1, it plays that many times,
## each starting a random "gap" apart, so they overlap (a flurry of knives).
## "copy_chance" (0-1) makes each extra copy play only some of the time.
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
			if pl.playing and pl.get_meta("id", "") == id:
				n += 1
		if n >= int(def["max_voices"]) and not def.get("steal_own", false):
			return
	_last[id] = now
	var copies: int = def.get("copies", 1)
	_play_one(id)
	var at := 0.0
	var gap: Array = def.get("gap", [0.04, 0.07])
	for i in copies - 1:
		at += randf_range(gap[0], gap[1])
		if randf() >= float(def.get("copy_chance", 1.0)):
			continue  # "copy_chance": each extra copy only plays this often
		get_tree().create_timer(at, false).timeout.connect(_play_one.bind(id))


## Stop the looping sounds when the run ends, so nothing is left playing.
func _exit_tree() -> void:
	for id in _loops:
		_loops[id].stop()
		_loops[id].stream = null


## Looping sounds (like the campfire crackle) get their own player that is
## always running; set_loop_level turns them up and down.
func _make_loop(id: String) -> void:
	var st = _streams[id]
	if st is AudioStreamWAV:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = 0
		st.loop_end = int(st.get_length() * st.mix_rate)
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.volume_db = -80.0
	add_child(p)
	_loops[id] = p


## 0 = silent, 1 = full volume. Starts the loop the first time it's heard.
func set_loop_level(id: String, level: float) -> void:
	if not _loops.has(id):
		return
	var p: AudioStreamPlayer = _loops[id]
	if level <= 0.01:
		p.volume_db = -80.0
		return
	p.volume_db = float(GameData.SOUNDS[id].get("volume_db", 0.0)) + GameData.SFX_VOLUME_DB + linear_to_db(level)
	if not p.playing:
		p.play(randf() * p.stream.get_length())


## Plays a sound with a long tail so that it ends after exactly `total`
## seconds: the first "head" seconds play as normal, then the tail jumps ahead
## (crossfading) so its natural fade-out lands at the end. If `total` is
## longer than the whole sound, the tail is slowed down to stretch it instead.
func play_fitted(id: String, total: float) -> void:
	if not _streams.has(id):
		return
	var def: Dictionary = GameData.SOUNDS[id]
	started[id] = int(started.get(id, 0)) + 1
	var vol := float(def.get("volume_db", 0.0)) + GameData.SFX_VOLUME_DB
	var length: float = _streams[id].get_length()
	var head: float = minf(float(def.get("head", 0.5)), total)
	var a := _fitted_player(id, vol)
	a.pitch_scale = 1.0 + randf_range(-1.0, 1.0) * float(def.get("pitch_vary", 0.0))
	a.play()
	var left := total - head  # time the tail has to fill
	var tail := length - head
	var tw := a.create_tween()
	tw.tween_interval(head)
	if left <= 0.0:
		pass
	elif left < tail:
		# Crossfade into a later part of the tail so it ends with the smoke
		var b := _fitted_player(id, -80.0)
		tw.tween_callback(func(): b.play(length - left))
		var fade := minf(0.3, left * 0.5)
		tw.parallel().tween_property(b, "volume_db", vol, fade).set_delay(head)
		tw.parallel().tween_property(a, "volume_db", -80.0, fade).set_delay(head)
		var tb := b.create_tween()
		tb.tween_interval(total)
		tb.tween_callback(b.queue_free)
	else:
		# Smoke lasts longer than the sound: stretch the tail
		tw.tween_callback(func(): a.pitch_scale = maxf(0.5, tail / left))
	var end := a.create_tween()
	end.tween_interval(maxf(0.0, total - 0.25))
	end.tween_property(a, "volume_db", -80.0, 0.25)
	end.tween_callback(a.queue_free)


## Plays a sound from "start" seconds into its file for `total` seconds,
## fading out over the last "fade" seconds. Returns its player, so the caller
## can cut it short with stop_span (or null if the file is missing).
func play_span(id: String, total: float) -> AudioStreamPlayer:
	if not _streams.has(id):
		return null
	var def: Dictionary = GameData.SOUNDS[id]
	started[id] = int(started.get(id, 0)) + 1
	var vol := float(def.get("volume_db", 0.0)) + GameData.SFX_VOLUME_DB
	var a := _fitted_player(id, vol)
	a.pitch_scale = 1.0 + randf_range(-1.0, 1.0) * float(def.get("pitch_vary", 0.0))
	a.play(float(def.get("start", 0.0)))
	var fade := minf(float(def.get("fade", 0.5)), total)
	var tw := a.create_tween()
	tw.tween_interval(total - fade)
	tw.tween_property(a, "volume_db", -80.0, fade)
	tw.tween_callback(a.queue_free)
	return a


## Fades a play_span sound out quickly (the thing making it has gone).
func stop_span(a: AudioStreamPlayer) -> void:
	if not is_instance_valid(a) or a.is_queued_for_deletion():
		return
	var tw := a.create_tween()  # replaces nothing: the quicker fade wins
	tw.tween_property(a, "volume_db", -80.0, 0.15)
	tw.tween_callback(a.queue_free)


func _fitted_player(id: String, vol: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _streams[id]
	p.volume_db = vol
	add_child(p)
	return p


func _play_one(id: String) -> void:
	var def: Dictionary = GameData.SOUNDS[id]
	started[id] = int(started.get(id, 0)) + 1
	# Use a free voice; if all are busy, cut the oldest one
	var p: AudioStreamPlayer = null
	# "steal_own": once it has max_voices going, restart its own oldest one
	if def.get("steal_own", false):
		var mine := []
		for pl in _players:
			if pl.playing and pl.get_meta("id", "") == id:
				mine.append(pl)
		if mine.size() >= int(def.get("max_voices", VOICES)):
			mine.sort_custom(func(x, y): return int(x.get_meta("t", 0)) < int(y.get_meta("t", 0)))
			p = mine[0]
	for i in VOICES:
		if p != null:
			break
		var cand := _players[(_next + i) % VOICES]
		if not cand.playing:
			p = cand
	if p == null:
		if def.has("max_voices"):
			return  # a frequent sound never cuts off another one
		p = _players[_next]
	_next = (_players.find(p) + 1) % VOICES
	p.stream = _variants[id].pick_random() if _variants.has(id) else _streams[id]
	p.set_meta("t", Time.get_ticks_msec())
	p.set_meta("id", id)
	p.volume_db = float(def.get("volume_db", 0.0)) + GameData.SFX_VOLUME_DB
	var vary: float = def.get("pitch_vary", 0.0)
	p.pitch_scale = randf_range(1.0 - vary, 1.0 + vary)
	p.play()
