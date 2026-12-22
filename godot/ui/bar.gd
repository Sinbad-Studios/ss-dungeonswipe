class_name Bar
extends Control
## HP bar: fill snaps, a white ghost trails behind it (the damage you just did), plus an overlay segment
## (enemy ward or hero overheal) and centred text.

var fill_top := Color("#ff6b5e")
var fill_bot := Color("#c0262a")
var extra_color := Color("#9be7ff")      ## ward / overheal
var poisoned := false

var _p := 1.0
var _ghost := 1.0
var _extra := 0.0
var _text := ""
var _tw: Tween

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, 14)

func set_value(v: float, max_v: float, text: String, extra := 0.0) -> void:
	var p := clampf(v / maxf(max_v, 1.0), 0.0, 1.0)
	_extra = clampf(extra / maxf(max_v, 1.0), 0.0, 1.0)
	_text = text
	if p < _p:
		if _tw: _tw.kill()
		_tw = create_tween()
		_tw.tween_interval(0.25)
		_tw.tween_property(self, "_ghost", p, 0.45).set_ease(Tween.EASE_OUT)
		_tw.tween_callback(queue_redraw)
		_tw.parallel().tween_method(func(_x): queue_redraw(), 0.0, 1.0, 0.45)
	else:
		_ghost = p
	_p = p
	queue_redraw()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var rad := int(size.y / 2)
	draw_style_box(UIKit.flat(Color(0, 0, 0, 0.6), rad, Color(1, 1, 1, 0.13), 1), r)
	var inner := r.grow(-1)
	if _ghost > _p: draw_style_box(UIKit.flat(Color(1, 1, 1, 0.75), rad), Rect2(inner.position, Vector2(inner.size.x * _ghost, inner.size.y)))
	if _p > 0:
		var fr := Rect2(inner.position, Vector2(maxf(inner.size.x * _p, rad * 2), inner.size.y))
		draw_style_box(UIKit.flat(fill_bot, rad), fr)
		draw_style_box(UIKit.flat(fill_top, rad), Rect2(fr.position, Vector2(fr.size.x, fr.size.y * 0.55)))
	if _extra > 0:
		draw_style_box(UIKit.flat(Color(extra_color, 0.85), rad), Rect2(inner.position, Vector2(inner.size.x * _extra, inner.size.y)))
	if poisoned:
		draw_style_box(UIKit.flat(Color(0, 0, 0, 0), rad, Color("#b4f06a"), 2), r)
	var f := UIKit.font("body", 800)
	var fs := int(clampf(size.y * 0.72, 9, 13))
	var w := f.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pos := Vector2((size.x - w) / 2.0, size.y / 2.0 + fs * 0.36)
	draw_string_outline(f, pos, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, 0.8))
	draw_string(f, pos, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
