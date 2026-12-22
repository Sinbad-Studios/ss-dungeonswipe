class_name UIKit
## Shared look: palette, fonts, the pixel-art 9-slice frames from assets/ui (drawn at 2x like the web build),
## and small factories for labels and buttons. Everything is built in code so screens stay data-driven.

const BG := Color("#120e17")
const STONE := Color("#211a29")
const STONE2 := Color("#2c2336")
const LINE := Color("#4b3e5b")
const BONE := Color("#f1e6d0")
const DIM := Color("#a596b5")
const TORCH := Color("#ff9a3c")
const BLOOD := Color("#e2403f")
const GOLD := Color("#ffd35a")
const GEM := Color("#9be7ff")
const CASH := Color("#8dffae")
const RARITY := { "common": Color("#b9c2d0"), "rare": Color("#5aa9ff"), "epic": Color("#c77dff") }
const FLOAT := { "oh": "#ffe08a", "gem": "#9be7ff", "heal": "#7cf0a2", "hurt": "#ff6b5e", "poison": "#b4f06a", "mana": "#c9a2ff",
	"curse": "#d08cff", "junk": "#cfc3dc" }
const DMG := { "": ["#ffffff", "#3a0c0c"], "crit": ["#ffd35a", "#6a2b00"], "blocked": ["#b9c2d0", "#222222"], "weak": ["#ffe066", "#6a2b00"],
	"resist": ["#a9b3c2", "#222222"], "eheal": ["#7cf0a2", "#0b3a1a"], "rage": ["#ff7a6e", "#3a0c0c"], "warded": ["#9be7ff", "#0b2a3a"] }

static var _tex := {}
static var _fonts := {}

static func tex(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex[path]

static func icon(name: String) -> Texture2D: return tex("res://assets/icons/%s.webp" % name)
static func enemy_tex(sprite: String) -> Texture2D: return tex("res://assets/enemies/%s.webp" % sprite)

## pixel-art texture scaled up with nearest filtering (CSS image-rendering: pixelated at 2x)
static func px(name: String, scale := 2) -> Texture2D:
	var key := "px:%s:%d" % [name, scale]
	if not _tex.has(key):
		var t := tex("res://assets/ui/%s.png" % name)
		if t == null: return null
		var img := t.get_image()
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
		_tex[key] = ImageTexture.create_from_image(img)
	return _tex[key]

static func font(kind := "body", weight := 700) -> Font:
	var key := "%s:%d" % [kind, weight]
	if not _fonts.has(key):
		if kind == "title":
			_fonts[key] = load("res://fonts/PirataOne-Regular.ttf")
		else:
			var fv := FontVariation.new()
			fv.base_font = load("res://fonts/Rubik.ttf")
			fv.variation_opentype = { TextServerManager.get_primary_interface().name_to_tag("wght"): weight }
			_fonts[key] = fv
	return _fonts[key]

## 9-slice frame: margins in source pixels (left, top, right, bottom), drawn at 2x
static func frame(name: String, l: int, t: int, r: int, b: int, fill := true) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = px(name)
	sb.texture_margin_left = l * 2; sb.texture_margin_top = t * 2; sb.texture_margin_right = r * 2; sb.texture_margin_bottom = b * 2
	sb.draw_center = fill
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	return sb

static func flat(bg: Color, radius := 8, border := Color.TRANSPARENT, bw := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if bw > 0: sb.border_color = border; sb.set_border_width_all(bw)
	return sb

static func hsl(h: float, s: float, l: float, a := 1.0) -> Color:
	# CSS hsl(): h in degrees, s and l in 0..1
	var c := (1.0 - absf(2.0 * l - 1.0)) * s
	var hp := fposmod(h, 360.0) / 60.0
	var x := c * (1.0 - absf(fmod(hp, 2.0) - 1.0))
	var rgb := Vector3.ZERO
	if hp < 1: rgb = Vector3(c, x, 0)
	elif hp < 2: rgb = Vector3(x, c, 0)
	elif hp < 3: rgb = Vector3(0, c, x)
	elif hp < 4: rgb = Vector3(0, x, c)
	elif hp < 5: rgb = Vector3(x, 0, c)
	else: rgb = Vector3(c, 0, x)
	var m := l - c / 2.0
	return Color(rgb.x + m, rgb.y + m, rgb.z + m, a)

# ---------------- factories ----------------
static func label(text: String, size := 14, color := BONE, kind := "body", weight := 700) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(kind, weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_y", 2 if kind == "title" else 1)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

static func rich(bbcode: String, size := 13, color := DIM) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.add_theme_font_override("normal_font", font("body", 500))
	r.add_theme_font_override("bold_font", font("body", 800))
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_color_override("default_color", color)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.text = "[center]%s[/center]" % bbcode
	return r

## big slab button. style: "hi" (gold text), "alt", "ad" (green text)
static func button(text: String, style := "hi", size := 16) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	var up := frame("btn-hi" if style == "hi" else "btn", 6, 6, 6, 8)
	var dn := frame("btn-hi-down" if style == "hi" else "btn-down", 6, 8, 6, 6)
	for sb in [up, dn]: sb.content_margin_left = 18; sb.content_margin_right = 18; sb.content_margin_top = 10; sb.content_margin_bottom = 14
	b.add_theme_stylebox_override("normal", up); b.add_theme_stylebox_override("hover", up)
	b.add_theme_stylebox_override("pressed", dn); b.add_theme_stylebox_override("disabled", up)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var col: Color = Color("#ffe27a") if style == "hi" else CASH if style == "ad" else BONE
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(k, col)
	b.add_theme_color_override("font_disabled_color", DIM)
	b.add_theme_font_override("font", font("body", 900))
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	b.add_theme_constant_override("outline_size", 3)
	b.custom_minimum_size = Vector2(240, 56)
	b.pressed.connect(func(): App.sfx("click"); App.haptic("tap"))
	return b

## small square-ish button (shop buy, tabs, icon buttons). style: "", "on", "cash", "equip", "owned"
static func small_button(text: String, style := "", size := 13) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	# the active tab / selection is solid gold (same art as the active nav tab), not the dim btn-sm-on
	var up := frame("tab-on", 4, 4, 4, 4) if style == "on" else frame("btn-sm-down" if style == "owned" else "btn-sm", 4, 4, 4, 5)
	var dn := frame("btn-sm-down", 4, 5, 4, 4)
	for sb in [up, dn]: sb.content_margin_left = 10; sb.content_margin_right = 10; sb.content_margin_top = 6; sb.content_margin_bottom = 8
	b.add_theme_stylebox_override("normal", up); b.add_theme_stylebox_override("hover", up)
	b.add_theme_stylebox_override("pressed", dn); b.add_theme_stylebox_override("disabled", up)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var col: Color = { "": GEM, "on": Color("#2a1206"), "cash": CASH, "equip": Color("#ffe27a"), "owned": DIM, "plain": BONE }.get(style, GEM)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(k, col)
	b.add_theme_color_override("font_disabled_color", Color(DIM, 0.6))
	b.add_theme_font_override("font", font("body", 800))
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(func(): App.sfx("click"); App.haptic("tap"))
	return b

static func panel(hi := false) -> StyleBoxTexture:
	var sb := frame("panel-hi" if hi else "panel", 7, 7, 7, 7)
	sb.content_margin_left = 14; sb.content_margin_right = 14; sb.content_margin_top = 12; sb.content_margin_bottom = 12
	return sb

static func vbox(sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", sep); return v
static func hbox(sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", sep); return h

static func texrect(t: Texture2D, size: Vector2, smooth := true) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = size
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if smooth else CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## full-screen dim overlay with the dungeon wall texture behind it
static func overlay_bg() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var wall := TextureRect.new()
	wall.texture = px("wall", 2)
	wall.stretch_mode = TextureRect.STRETCH_TILE
	wall.set_anchors_preset(Control.PRESET_FULL_RECT)
	wall.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	root.add_child(wall)
	var dim := ColorRect.new()
	dim.color = Color(0.043, 0.031, 0.063, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	return root

static func scroll_column(parent: Control, width := 420) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER   # still scrolls (drag / wheel); no bar, like the web build on phones
	parent.add_child(sc)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(center)
	var col := vbox(10)
	col.custom_minimum_size.x = width
	center.add_child(col)
	return col

## detach then free: queue_free alone leaves the old children in the container until the
## end of the frame, so a rebuilt row briefly measures twice as wide and the layout jumps
static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c); c.queue_free()

## the web build's --menuBg: radial-gradient(ellipse at 50% 45%, #7a787f, #4a484e 38%, #232226 75%, #161518)
static var _menu_bg_tex: GradientTexture2D
static func menu_bg() -> TextureRect:
	if _menu_bg_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.38, 0.75, 1.0])
		g.colors = PackedColorArray([Color("#7a787f"), Color("#4a484e"), Color("#232226"), Color("#161518")])
		_menu_bg_tex = GradientTexture2D.new()
		_menu_bg_tex.gradient = g
		_menu_bg_tex.fill = GradientTexture2D.FILL_RADIAL
		_menu_bg_tex.fill_from = Vector2(0.5, 0.45)
		_menu_bg_tex.fill_to = Vector2(0.5 + 0.5 * 1.414, 0.45)   # radius reaches the far corners (ellipse once stretched)
		_menu_bg_tex.width = 128; _menu_bg_tex.height = 256
	var r := TextureRect.new()
	r.texture = _menu_bg_tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
