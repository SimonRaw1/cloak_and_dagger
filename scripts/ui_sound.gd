class_name UiSound
extends Node
## Plays a click for every button in the game: the menus, the Camp, level-up
## and chest cards, pause and game over. It's an autoload (project.godot), so
## it keeps going across screens and while the game is paused, and it finds
## new buttons by itself. Keys that do what a button does call
## UiSound.click(). The sound is "ui_click" in GameData.SOUNDS.

const GAP_MSEC := 60  # a button and the key for it never click twice

static var clicks := 0  # how many have played (for testing)
static var _me: UiSound

var _player: AudioStreamPlayer
var _last := -1000


func _enter_tree() -> void:
	_me = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)


func _ready() -> void:
	var path: String = GameData.SOUNDS["ui_click"]["file"]
	if ResourceLoader.exists(path):
		_player = AudioStreamPlayer.new()
		_player.stream = load(path)
		_player.volume_db = float(GameData.SOUNDS["ui_click"]["volume_db"]) + GameData.SFX_VOLUME_DB
		add_child(_player)


func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.pressed.is_connected(click):
		n.pressed.connect(click)


static func click() -> void:
	if not is_instance_valid(_me) or _me._player == null:
		return
	var now := Time.get_ticks_msec()
	if now - _me._last < GAP_MSEC:
		return
	_me._last = now
	clicks += 1
	_me._player.play()
