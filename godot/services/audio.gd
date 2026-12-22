extends Node
## Sound effects and per-world music. The web build synthesizes every sound live with WebAudio; here they
## are pre-rendered from that same code (audio/sfx/<name>.wav, audio/music/world-<n>.mp3; tools/render_audio.mjs).
## Merge sounds rise with tier through pitch_scale, as the web version raises the oscillator frequency.

const POOL := 12
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _music: AudioStreamPlayer
var _cache := {}
var _music_world := -1

func _ready() -> void:
	for i in POOL:
		var p := AudioStreamPlayer.new(); p.bus = "Master"; add_child(p); _players.append(p)
	_music = AudioStreamPlayer.new(); _music.volume_db = -8.0; add_child(_music)

func _stream(path: String) -> AudioStream:
	if not _cache.has(path): _cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]

## sfx("tile", type, tier) plays sfx/tile-<type>.wav pitched up by tier; sfx("hit", dmg, combo, element) picks a hit sound
func play(name: String, a: Variant = null, b: Variant = null, c: Variant = null) -> void:
	if not App.profile.audio.get("sfx", true): return
	var file := name
	var pitch := 1.0
	var vol := 0.0
	match name:
		"tile":
			file = "tile-%s" % a
			pitch = 1.0 + (int(b) - 1) * 0.09
		"hit":
			var dmg := float(a)
			file = "hit-%s" % c if c != null and _stream("res://audio/sfx/hit-%s.wav" % c) else "hit-big" if dmg >= 12 else "hit"
			pitch = clampf(1.15 - dmg * 0.01, 0.7, 1.15) * (1.0 + minf(int(b), 6) * 0.04)
			vol = clampf(-6.0 + dmg * 0.4, -6.0, 3.0)
	var s := _stream("res://audio/sfx/%s.wav" % file)
	if s == null: return
	var p := _players[_next]; _next = (_next + 1) % POOL
	p.stream = s; p.pitch_scale = pitch; p.volume_db = vol
	p.play()

func music(world: int) -> void:
	if world == _music_world and _music.playing: return
	_music_world = world
	_music.stop()
	if world < 0 or not App.profile.audio.get("music", true): return
	var s := _stream("res://audio/music/world-%d.mp3" % world)
	if s == null: return
	if "loop" in s: s.loop = true
	_music.stream = s
	_music.play()

func refresh() -> void:
	if not App.profile.audio.get("music", true): _music.stop()
	elif _music_world >= 0 and not _music.playing:
		var w := _music_world; _music_world = -1; music(w)
