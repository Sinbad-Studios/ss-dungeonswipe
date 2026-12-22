extends Node
## Vibration feedback on Android/iOS (Input.vibrate_handheld; Android needs the VIBRATE permission in the
## export preset). Off when the player turns haptics off in Settings.

const KINDS := {
	"tap": [8, 0.25], "merge": [14, 0.35], "hit": [22, 0.55], "big_hit": [45, 0.9], "hurt": [70, 0.85],
	"block": [18, 0.4], "coin": [10, 0.3], "victory": [60, 0.7], "defeat": [180, 1.0], "bump": [6, 0.2],
}

var _last := 0

func play(kind: String, scale := 1.0) -> void:
	if not App.profile.haptics or not KINDS.has(kind): return
	if not (Plugins.is_android() or Plugins.is_ios()): return
	var now := Time.get_ticks_msec()
	if now - _last < 30 and kind in ["tap", "merge", "coin", "bump"]: return     # don't buzz on every tile of a combo
	_last = now
	var k: Array = KINDS[kind]
	Input.vibrate_handheld(int(k[0] * scale), clampf(k[1] * scale, 0.05, 1.0))
