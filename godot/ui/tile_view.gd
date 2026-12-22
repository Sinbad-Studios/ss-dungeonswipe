class_name TileView
extends Control
## One board tile (also used for the NEXT preview, projectiles and shop previews).
## Colour comes from the tile family and brightens with tier, like the web build's .face gradient.

const HUE := { "sword": [358, 0.64], "potion": [145, 0.52], "mana": [268, 0.62], "fire": [20, 0.85], "ice": [195, 0.70],
	"storm": [50, 0.80], "venom": [88, 0.55], "bomb": [235, 0.10], "wild": [0, 0.0], "junk": [270, 0.07], "vamp": [340, 0.75],
	"aegis": [210, 0.38], "thorn": [95, 0.40], "herb": [140, 0.50], "stone": [30, 0.15] }
const WILD := [Color("#ff6b6b"), Color("#ffb14d"), Color("#ffe066"), Color("#7cf0a2"), Color("#6ad0ff"), Color("#b98cff"), Color("#ff6b6b")]

var tile: Dictionary = {}
var tile_id := -1
var art: Texture2D
var flame := false
var _t := 0.0

func _init(t: Dictionary = {}) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not t.is_empty(): set_tile(t)

func set_tile(t: Dictionary) -> void:
	tile = t
	tile_id = t.get("id", -1)
	art = UIKit.icon(App.profile.tile_art(t.t))
	if art == null: art = UIKit.icon("tile-" + t.t)
	flame = t.t == "sword" and App.profile.sword_flame()
	set_process(flame)
	queue_redraw()

func _process(dt: float) -> void:
	_t += dt
	queue_redraw()

func _draw() -> void:
	if tile.is_empty(): return
	var s := size.x
	var lv: int = 0 if tile.t == "junk" else tile.l
	var r := Rect2(Vector2.ZERO, size)
	var rad := int(s * 0.17)
	var hs: Array = HUE.get(tile.t, [0, 0.0])
	var top := UIKit.hsl(hs[0], hs[1], 0.40 + lv * 0.035)
	var bot := UIKit.hsl(hs[0], hs[1], 0.24 + lv * 0.02)
	# drop shadow + glow for high tiers
	var sh := UIKit.flat(Color(0, 0, 0, 0.5), rad)
	if lv >= 3:
		sh.shadow_color = UIKit.hsl(hs[0], 0.95, 0.6, 0.65); sh.shadow_size = lv * 2
	draw_style_box(sh, Rect2(Vector2(0, 3), size))
	# face: vertical gradient approximated with two stacked rounded boxes
	var face := UIKit.flat(bot, rad)
	draw_style_box(face, r)
	var upper := UIKit.flat(top, rad)
	upper.corner_radius_bottom_left = int(rad * 0.6); upper.corner_radius_bottom_right = int(rad * 0.6)
	draw_style_box(upper, Rect2(0, 0, s, size.y * 0.62))
	var mid := bot.lerp(top, 0.5)
	draw_rect(Rect2(0, size.y * 0.5, s, size.y * 0.16), mid)
	if tile.t == "wild":
		var step := s / float(WILD.size() - 1)
		for i in WILD.size() - 1:
			draw_rect(Rect2(i * step, rad * 0.3, step + 1, size.y - rad * 0.6), WILD[i].lerp(WILD[i + 1], 0.5))
	elif tile.t == "junk":
		for k in range(-int(s), int(s), int(maxf(6, s / 7))):
			draw_line(Vector2(k, size.y), Vector2(k + size.y, 0), Color(1, 1, 1, 0.05), maxf(2, s / 18))
	if tile.get("d"):
		var other := UIKit.hsl(358, 0.64, 0.38)
		draw_colored_polygon(PackedVector2Array([Vector2(0, size.y * 0.55), Vector2(0, size.y - rad), Vector2(rad, size.y), Vector2(s * 0.45, size.y)]), Color(other, 0.55))
	# bevel: light top edge, dark bottom lip
	draw_line(Vector2(rad, 1.5), Vector2(s - rad, 1.5), Color(1, 1, 1, 0.25 if lv < 3 else 0.35), 2.0)
	draw_line(Vector2(rad * 0.7, size.y - 2), Vector2(s - rad * 0.7, size.y - 2), Color(0, 0, 0, 0.35), 4.0)
	if flame:
		var a := 0.35 + 0.25 * sin(_t * 5.0)
		var fl := UIKit.flat(Color(0, 0, 0, 0), rad, Color(1.0, 0.55, 0.15, a), 3)
		draw_style_box(fl, r)
	if lv >= 5:
		draw_style_box(UIKit.flat(Color(0, 0, 0, 0), rad, UIKit.GOLD, 2), r.grow(-1))
	# icon
	if art != null:
		var w := s * minf(0.46 + lv * 0.05, 0.84) if tile.t != "junk" else s * 0.7
		var ir := Rect2((size - Vector2(w, w)) / 2.0 + Vector2(0, -s * 0.02), Vector2(w, w))
		draw_texture_rect(art, Rect2(ir.position + Vector2(0, 2), ir.size), false, Color(0, 0, 0, 0.45))
		draw_texture_rect(art, ir, false)
	if tile.t == "junk": return
	# tier number + pips
	var f := UIKit.font("body", 900)
	var fs := int(clampf(s * 0.22, 11, 18))
	var txt := str(tile.l)
	var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string_outline(f, Vector2(s - tw - s * 0.09, fs + s * 0.03), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.6))
	draw_string(f, Vector2(s - tw - s * 0.09, fs + s * 0.03), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	if tile.get("d"):
		draw_string_outline(f, Vector2(s * 0.09, fs + s * 0.03), "½", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.6))
		draw_string(f, Vector2(s * 0.09, fs + s * 0.03), "½", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#ffe08a"))
	var n := mini(tile.l, 6)
	var pr := maxf(2.0, s * 0.028)
	var gap := pr * 2.0 + 2.0
	var x0 := s / 2.0 - (n - 1) * gap / 2.0
	for i in n: draw_circle(Vector2(x0 + i * gap, size.y - s * 0.09), pr, Color(1, 1, 1, 0.85))
