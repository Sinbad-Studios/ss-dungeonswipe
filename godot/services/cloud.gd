extends Node
## Cloud save + leaderboard.
## Android: Godot Play Game Services plugin (sign-in, Saved Games snapshot "dswipe", leaderboards).
## iOS: godot-ios-plugins GameCenter (sign-in, leaderboards) + iCloud key-value store (save).
## The save is the whole profile JSON. On launch the cloud copy is fetched; if it is newer than the local one
## `conflict` asks the player which to keep. Local saves upload at most once a minute.

signal signed_in(ok: bool)
signal conflict(remote: Dictionary)

const SNAPSHOT := "dswipe"
const ICLOUD_KEY := "dswipe_save"

var backend := "none"           ## "play" | "apple" | "none"
var is_signed_in := false
var _pgs: Node                  ## GodotPlayGameServices autoload
var _gc: Object                 ## GameCenter singleton
var _icloud: Object             ## ICloud singleton
var _dirty := false
var _snap_client: Node
var _board_client: Node

func _ready() -> void:
	if Plugins.is_android() and Plugins.autoload("GodotPlayGameServices") != null:
		backend = "play"
		_pgs = Plugins.autoload("GodotPlayGameServices")
		_pgs.initialize()
		var sign: Node = Plugins.script_class("PlayGamesSignInClient").new(); add_child(sign)
		_snap_client = Plugins.script_class("PlayGamesSnapshotsClient").new(); add_child(_snap_client)
		_board_client = Plugins.script_class("PlayGamesLeaderboardsClient").new(); add_child(_board_client)
		sign.user_authenticated.connect(_on_auth)
		_snap_client.game_loaded.connect(func(snapshot): _on_remote(snapshot.content.get_string_from_utf8() if snapshot else ""))
		sign.is_authenticated()
	elif Plugins.is_ios() and Plugins.singleton("GameCenter") != null:
		backend = "apple"
		_gc = Plugins.singleton("GameCenter")
		_icloud = Plugins.singleton("ICloud")
		_gc.authenticate()
		var t := Timer.new(); t.wait_time = 0.5; t.autostart = true; add_child(t)
		t.timeout.connect(_poll_apple)
	var up := Timer.new(); up.wait_time = 60.0; up.autostart = true; add_child(up)
	up.timeout.connect(func(): if _dirty: upload())
	App.profile.changed.connect(func(): _dirty = true)

func is_available() -> bool: return backend != "none"

func _on_auth(ok: bool) -> void:
	is_signed_in = ok
	signed_in.emit(ok)
	if ok: fetch()

func _poll_apple() -> void:
	while _gc.get_pending_event_count() > 0:
		var ev: Dictionary = _gc.pop_pending_event()
		if ev.get("type") == "authentication":
			_on_auth(ev.get("result") == "ok")

## read the cloud copy (result arrives in _on_remote)
func fetch() -> void:
	match backend:
		"play": _snap_client.load_game(SNAPSHOT, false)
		"apple":
			if _icloud:
				_icloud.synchronize_key_values()
				_on_remote(str(_icloud.get_key_value(ICLOUD_KEY)) if _icloud.get_key_value(ICLOUD_KEY) != null else "")

func _on_remote(json: String) -> void:
	if json == "": return
	var remote = JSON.parse_string(json)
	if not (remote is Dictionary): return
	if int(remote.get("updated_at", 0)) > App.profile.updated_at + 5:
		conflict.emit(remote)

## replace the local profile with a cloud copy (after the player chose it)
func use_remote(remote: Dictionary) -> void:
	App.profile.from_dict(remote)
	App.profile.save()

func upload() -> void:
	_dirty = false
	if not is_signed_in: return
	var json := JSON.stringify(App.profile.to_dict())
	match backend:
		"play": _snap_client.save_game(SNAPSHOT, "Dungeon Swipe progress", json.to_utf8_buffer())
		"apple":
			if _icloud:
				_icloud.set_key_values({ ICLOUD_KEY: json })
				_icloud.synchronize_key_values()

## leaderboard: deepest room reached across all worlds (world * 5 + room)
func submit_progress() -> void:
	if not is_signed_in: return
	var best: Array = App.profile.prog.best
	var score := 0
	for w in best.size():
		if best[w] != null and int(best[w]) > 0: score = maxi(score, w * 5 + int(best[w]))
	var board: String = Plugins.setting("cloud/leaderboard_android" if backend == "play" else "cloud/leaderboard_ios", "")
	if board == "": return
	match backend:
		"play": _board_client.submit_score(board, score)
		"apple": _gc.post_score({ "score": score, "category_id": board })

func show_leaderboard() -> void:
	var board: String = Plugins.setting("cloud/leaderboard_android" if backend == "play" else "cloud/leaderboard_ios", "")
	match backend:
		"play": _board_client.show_leaderboard(board) if board != "" else _board_client.show_all_leaderboards()
		"apple": _gc.show_game_center({ "view": "leaderboards", "leaderboard_name": board })
