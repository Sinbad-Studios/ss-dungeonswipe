extends Control
## The whole game screen: battle layout (stage, HUD, board, items) and the view Game calls (see NullView).
## Menus and overlays are built by Screens (ui/screens.gd). Layout follows the web build's portrait column.

const MAX_W := 440.0

var game: Game
var clock: Clock
var screens: Screens

# layout
var app: Control                 ## centred column (shaken by big hits)
var col: VBoxContainer
var map_box: HBoxContainer
var gems_lbl: Label
var mute_btn: Button
var menu_btn: Button
var stage: Panel
var arena: TextureRect
var ename: Label
var ebar: Bar
var etraits: RichTextLabel
var monster_holder: Control
var monster: TextureRect
var intent: Panel
var cd_lbl: Label
var atk_lbl: Label
var intent_lbl: Label
var combo_box: VBoxContainer
var combo_hits: Label
var combo_mult_lbl: Label
var relic_bar: VBoxContainer
var relic_tip: Label
var banner_box: VBoxContainer
var banner_lbl: Label
var banner_sub: Label
var hbar: Bar
var chips: Label
var skill_btn: Button
var undo_btn: Button
var next_tile: TileView
var board_box: Control           ## container slot, sized to the board
var board_frame: Panel
var board_inner: Control         ## cells + tiles; shaken / bumped
var floor_tex: TextureRect
var cells: Array[Control] = []
var tiles: Dictionary = {}       ## tile id -> TileView
var item_btns: Dictionary = {}
var hint_lbl: RichTextLabel
var fx: Control
var flash: ColorRect
var overlays: Control

var _bw := 380.0
var _touch_start: Variant = null
var _danger_tw: Tween
var _bob_tw: Tween

func _ready() -> void:
	clock = Clock.new(false)
	game = Game.new(App.profile, clock)
	game.view = self
	_build()
	screens = Screens.new(self)
	get_viewport().size_changed.connect(_layout)
	App.profile.gems_changed.connect(func(g): gems_lbl.text = "💎 %d" % g)
	App.cloud.conflict.connect(func(remote): screens.cloud_conflict(remote))
	_layout()
	screens.show_title()
	if "--autotest" in OS.get_cmdline_user_args(): _autotest()
	if "--clicktest" in OS.get_cmdline_user_args(): _clicktest()

## debug: clicks through the menus with real mouse events (not signal emits) and reports what each click hit
func _clicktest() -> void:
	var click := func(label: String, pos: Vector2) -> void:
		await get_tree().create_timer(0.6).timeout
		var hit := get_viewport().gui_get_hovered_control()
		for pressed in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT; e.pressed = pressed
			e.position = pos; e.global_position = pos
			Input.parse_input_event(e)
			await get_tree().process_frame
		var mm := InputEventMouseMotion.new(); mm.position = pos; mm.global_position = pos
		Input.parse_input_event(mm); await get_tree().process_frame
		hit = get_viewport().gui_get_hovered_control()
		print("[click] %s @%s -> hovered=%s open=%s" % [label, pos, hit.get_path() if hit else "none", screens.layers.keys()])
	var center_of := func(text: String) -> Vector2:
		for b in find_children("*", "Button", true, false):
			if (b as Button).text.strip_edges() == text and b.is_visible_in_tree():
				return (b as Control).get_global_rect().get_center()
		print("[click] no button '%s'" % text); return Vector2(-1, -1)
	await get_tree().create_timer(1.0).timeout
	print("[click] start open=", screens.layers.keys())
	var vs := get_viewport().get_visible_rect().size
	for i in 5:
		await click.call("nav tab %d" % i, Vector2(vs.x * (i + 0.5) / 5.0, vs.y - 30))
	await click.call("nav fight", Vector2(vs.x * 0.5, vs.y - 30))
	await click.call("ENTER DUNGEON", center_of.call("ENTER DUNGEON"))
	await get_tree().create_timer(1.0).timeout
	print("[click] in battle? title_open=", screens.title_visible(), " F=", game.F != null)
	await get_tree().create_timer(1.5).timeout
	var n0: int = game.F.grid.filter(func(t): return t != null).size()
	await click.call("Smash button", (item_btns.smash as Control).get_global_rect().get_center())
	print("[click] smash_mode after button = ", game.smash_mode)
	var target := -1
	for i in game.F.grid.size():
		if game.F.grid[i] != null: target = i; break
	await click.call("tile %d" % target, board_inner.global_position + cell_pos(target) + Vector2.ONE * cell_size() / 2)
	await get_tree().create_timer(0.5).timeout
	print("[click] tiles before=%d after=%d smash_mode=%s" % [n0, game.F.grid.filter(func(t): return t != null).size(), game.smash_mode])
	await get_tree().create_timer(0.6).timeout
	var sw0: int = game.F.swipes
	for d in ["left", "up", "right", "down"]:
		var c := board_inner.global_position + board_inner.size / 2
		var off: Vector2 = { "left": Vector2(-80, 0), "right": Vector2(80, 0), "up": Vector2(0, -80), "down": Vector2(0, 80) }[d]
		for st in [[true, c], [false, c + off]]:
			var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = st[0]
			e.position = st[1]; e.global_position = st[1]; Input.parse_input_event(e)
			await get_tree().create_timer(0.05).timeout
		await get_tree().create_timer(0.7).timeout
	print("[click] mouse swipes registered: %d of 4 tried (some may not move)" % (game.F.swipes - sw0))
	get_tree().quit()

## debug automation: `godot --path godot -- --autotest --shots=DIR` plays a scripted session and saves screenshots
func _autotest() -> void:
	var dir := "user://shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): dir = a.substr(8)
	DirAccess.make_dir_recursive_absolute(dir)
	var shot := func(name: String) -> void:
		await get_tree().create_timer(0.9).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])
		print("[autotest] shot ", name)
	App.profile.reset(); App.profile.gems = 5000
	App.profile.bag = ["sword1", "sword1", "fire1", "ice1", "mana1", "mana1", "wild1", "bomb1", "potion1", "aegis1"]
	App.profile.tiles_owned.merge({ "fire1": 1, "ice1": 1, "mana1": 2, "wild1": 1, "bomb1": 1, "aegis1": 1 }, true)
	screens.show_title()
	await shot.call("01-title")
	screens.start_run("autotest", 1)
	await get_tree().create_timer(1.2).timeout
	for d in ["left", "up", "right", "down", "left", "up", "left", "down", "right", "up", "left", "down"]:
		game.do_swipe(d)
		await get_tree().create_timer(0.18).timeout
		if d == "right": await shot.call("02-battle-mid")
		while game.busy: await get_tree().process_frame
		if game.F == null or game.F.over: break
	await shot.call("03-battle")
	screens.show_title(); screens.open_tab("market")
	await shot.call("04-market")
	screens.open_tab("tiles")
	await shot.call("05-bag")
	screens.bag_filter = "defense"; screens.open_bag()
	await shot.call("05b-bag-defense")
	screens.bag_filter = "all"
	screens.m_tab = "skins"; screens.open_tab("market"); screens.open_market("skins")
	await shot.call("06-skins")
	if "--autoplay" in OS.get_cmdline_user_args(): await _autoplay(shot)
	get_tree().quit()

## plays world 1 to the end with a greedy policy, through loot, relic and end screens
func _autoplay(shot: Callable) -> void:
	App.profile.bag = Defs.d().DEFAULT_BAG.duplicate()
	screens.start_run("autoplay", 0)
	var shots := { "relic": false, "loot": false }
	for turn in 4000:
		await get_tree().create_timer(0.03).timeout
		for k in ["loot", "relic"]:
			if screens.is_open(k) and not shots[k]:
				shots[k] = true; await shot.call("07-" + k)
		if screens.is_open("loot"):
			var ok := _find_button(screens.layers.loot, "CONTINUE")
			if ok: ok.pressed.emit()
			continue
		if screens.is_open("relic"):
			var b: Button = _first_button(screens.layers.relic)
			if b: b.pressed.emit()
			continue
		if screens.is_open("end"):
			await shot.call("08-end")
			print("[autotest] run over: world %d room %d, won=%s" % [game.RUN.world + 1, game.RUN.room + 1, game.F.enemy.hp <= 0])
			return
		if turn % 100 == 0:
			print("[autotest] t=%d busy=%s room=%d hp=%s ehp=%s over=%s open=%s" % [turn, game.busy, game.RUN.room, game.RUN.hp, game.F.enemy.hp if game.F else -1, game.F.over if game.F else null, screens.layers.keys()])
		if game.busy or game.F == null or game.F.over: continue
		if game.F.mana >= Defs.d().MANA_MAX: game.cast_bolt(); continue
		var best := ""; var best_score := -1.0
		for d in ["left", "up", "right", "down"]:
			var r := game.compute_move(game.F.grid, d)
			if not r.moved: continue
			var sc := 0.0
			for mg in r.merges: sc += (3.0 if Defs.is_atk(mg.tile.t) else 1.0) * mg.tile.l
			sc += randf() * 0.5
			if sc > best_score: best_score = sc; best = d
		if best != "": game.do_swipe(best)
	print("[autotest] autoplay hit the turn limit")

func _find_button(root: Node, text: String) -> Button:
	for c in root.find_children("*", "Button", true, false):
		if (c as Button).text == text: return c
	return null

func _first_button(root: Node) -> Button:
	var all := root.find_children("*", "Button", true, false)
	return all[0] if not all.is_empty() else null

# ======================= build =======================
func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var wall := TextureRect.new()
	wall.texture = UIKit.px("wall", 2); wall.stretch_mode = TextureRect.STRETCH_TILE
	wall.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	wall.set_anchors_preset(Control.PRESET_FULL_RECT); wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wall)
	var tint := ColorRect.new(); tint.color = Color(0.043, 0.031, 0.063, 0.6)
	tint.set_anchors_preset(Control.PRESET_FULL_RECT); tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tint)

	app = Control.new(); app.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(app)
	col = UIKit.vbox(6)
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	app.add_child(col)

	_build_top()
	_build_stage()
	_build_hud()
	_build_board()
	_build_items()
	hint_lbl = UIKit.rich("", 13)
	hint_lbl.custom_minimum_size = Vector2(0, 34)
	col.add_child(hint_lbl)

	# effects and menus sit on their own canvas layers so stage z-indices never draw over them
	var fx_layer := CanvasLayer.new(); fx_layer.layer = 1; add_child(fx_layer)
	fx = Control.new(); fx.set_anchors_preset(Control.PRESET_FULL_RECT); fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.add_child(fx)
	flash = ColorRect.new(); flash.color = Color(0.8, 0.05, 0.05, 0.0)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT); flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.add_child(flash)
	var ov_layer := CanvasLayer.new(); ov_layer.layer = 2; add_child(ov_layer)
	overlays = Control.new(); overlays.set_anchors_preset(Control.PRESET_FULL_RECT); overlays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov_layer.add_child(overlays)

func _build_top() -> void:
	var top := UIKit.hbox(8)
	top.custom_minimum_size = Vector2(0, 44)
	col.add_child(top)
	var pad := Control.new(); pad.custom_minimum_size.x = 4; top.add_child(pad)
	map_box = UIKit.hbox(4); map_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	top.add_child(map_box)
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(sp)
	gems_lbl = UIKit.label("💎 0", 14, UIKit.GEM, "body", 800)
	var gp := PanelContainer.new()
	var gsb := UIKit.flat(Color(0, 0, 0, 0.45), 10, Color(UIKit.GEM, 0.35), 1); gsb.content_margin_left = 10; gsb.content_margin_right = 10
	gp.add_theme_stylebox_override("panel", gsb); gp.add_child(gems_lbl)
	top.add_child(gp)
	mute_btn = UIKit.small_button("🔊", "plain", 13); mute_btn.custom_minimum_size = Vector2(40, 38)
	mute_btn.pressed.connect(func():
		var on: bool = not (App.profile.audio.sfx or App.profile.audio.music)
		App.profile.audio.sfx = on; App.profile.audio.music = on; App.profile.save(); App.audio.refresh(); _sync_mute())
	top.add_child(mute_btn)
	menu_btn = UIKit.small_button("☰", "plain", 15); menu_btn.custom_minimum_size = Vector2(40, 38)
	menu_btn.pressed.connect(func():
		if game.paused: screens.close_pause()
		elif in_run(): screens.open_pause()
		else: screens.show_title())
	top.add_child(menu_btn)
	var pad2 := Control.new(); pad2.custom_minimum_size.x = 4; top.add_child(pad2)
	_sync_mute()

func _sync_mute() -> void:
	mute_btn.text = "🔊" if App.profile.audio.sfx or App.profile.audio.music else "🔇"

func _build_stage() -> void:
	var wrap := MarginContainer.new()
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.custom_minimum_size = Vector2(0, 170)
	wrap.add_theme_constant_override("margin_left", 10); wrap.add_theme_constant_override("margin_right", 10)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(wrap)
	stage = Panel.new()
	stage.clip_contents = true
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	wrap.add_child(stage)
	arena = TextureRect.new()
	arena.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; arena.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	arena.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	arena.set_anchors_preset(Control.PRESET_FULL_RECT); arena.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(arena)
	var shade := TextureRect.new()
	var g := Gradient.new(); g.set_color(0, Color(0, 0, 0, 0.65)); g.set_color(1, Color(0, 0, 0, 0.35))
	g.add_point(0.34, Color(0, 0, 0, 0)); g.add_point(0.72, Color(0, 0, 0, 0))
	var gt := GradientTexture2D.new(); gt.gradient = g; gt.fill_from = Vector2(0, 0); gt.fill_to = Vector2(0, 1)
	shade.texture = gt; shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT); shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(shade)
	var frame := Panel.new(); frame.set_anchors_preset(Control.PRESET_FULL_RECT); frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", UIKit.frame("frame", 4, 4, 4, 4, false))
	frame.z_index = 3
	stage.add_child(frame)

	monster_holder = Control.new(); monster_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(monster_holder)
	monster = UIKit.texrect(null, Vector2(180, 180))
	monster_holder.add_child(monster)

	var head := UIKit.vbox(2)
	head.set_anchors_preset(Control.PRESET_CENTER_TOP)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.z_index = 2
	stage.add_child(head)
	ename = UIKit.label("—", 24, UIKit.BONE, "title")
	head.add_child(ename)
	ebar = Bar.new(); ebar.extra_color = Color("#9be7ff")
	head.add_child(ebar)
	etraits = UIKit.rich("", 11, Color("#cfc3dc"))
	head.add_child(etraits)
	head.set_meta("is_head", true)

	intent = Panel.new(); intent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intent.custom_minimum_size = Vector2(56, 56); intent.size = Vector2(56, 56); intent.pivot_offset = Vector2(28, 28)
	intent.z_index = 2
	stage.add_child(intent)
	cd_lbl = UIKit.label("3", 24, UIKit.BONE, "body", 900); cd_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	intent.add_child(cd_lbl)
	atk_lbl = UIKit.label("⚔ 3", 10, Color.WHITE, "body", 900)
	var atk_bg := PanelContainer.new(); atk_bg.add_theme_stylebox_override("panel", UIKit.flat(UIKit.BLOOD, 8))
	atk_bg.add_child(atk_lbl); atk_bg.position = Vector2(8, 46); atk_bg.custom_minimum_size = Vector2(40, 0)
	intent.add_child(atk_bg)
	intent_lbl = UIKit.label("ATTACKS IN", 9, UIKit.DIM, "body", 700)
	intent_lbl.position = Vector2(-12, 68); intent_lbl.size = Vector2(80, 12)
	intent.add_child(intent_lbl)

	combo_box = UIKit.vbox(0); combo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; combo_box.modulate.a = 0.0
	combo_box.z_index = 2; combo_box.rotation_degrees = -3
	stage.add_child(combo_box)
	combo_hits = UIKit.label("", 46, UIKit.GOLD, "title"); combo_box.add_child(combo_hits)
	combo_mult_lbl = UIKit.label("", 15, UIKit.BONE, "body", 800); combo_box.add_child(combo_mult_lbl)

	relic_bar = UIKit.vbox(6); relic_bar.position = Vector2(8, 58); relic_bar.z_index = 2
	stage.add_child(relic_bar)
	relic_tip = UIKit.label("", 12, UIKit.DIM, "body", 600)
	relic_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; relic_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var tsb := UIKit.flat(Color("#120d18f2"), 10, Color(UIKit.GOLD, 0.5), 1); tsb.set_content_margin_all(8)
	relic_tip.add_theme_stylebox_override("normal", tsb); relic_tip.visible = false; relic_tip.z_index = 5
	relic_tip.custom_minimum_size = Vector2(220, 0)
	stage.add_child(relic_tip)

	banner_box = UIKit.vbox(0); banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; banner_box.modulate.a = 0.0
	banner_box.set_anchors_preset(Control.PRESET_FULL_RECT); banner_box.alignment = BoxContainer.ALIGNMENT_CENTER; banner_box.z_index = 4
	stage.add_child(banner_box)
	banner_lbl = UIKit.label("", 44, UIKit.GOLD, "title"); banner_box.add_child(banner_lbl)
	banner_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9)); banner_lbl.add_theme_constant_override("outline_size", 8)
	banner_sub = UIKit.label("", 14, UIKit.BONE, "body", 700); banner_box.add_child(banner_sub)
	stage.resized.connect(_layout_stage)

func _build_hud() -> void:
	var row := UIKit.hbox(8)
	row.custom_minimum_size = Vector2(0, 62)
	var m := MarginContainer.new(); m.add_theme_constant_override("margin_left", 12); m.add_theme_constant_override("margin_right", 12)
	m.add_child(row); col.add_child(m)
	var portrait := PanelContainer.new()
	portrait.add_theme_stylebox_override("panel", UIKit.flat(UIKit.STONE2, 10, UIKit.LINE, 2))
	portrait.add_child(UIKit.texrect(UIKit.icon("nav-gear"), Vector2(36, 36)))
	portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(portrait)
	var bars := UIKit.vbox(3); bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL; bars.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(bars)
	hbar = Bar.new(); hbar.fill_top = Color("#6ee08f"); hbar.fill_bot = Color("#21924a"); hbar.extra_color = Color("#ffe08a")
	hbar.custom_minimum_size = Vector2(0, 16)
	bars.add_child(hbar)
	chips = UIKit.label("", 10, Color("#ffe08a"), "body", 800); chips.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	bars.add_child(chips)
	skill_btn = UIKit.small_button("BOLT\n0/6", "plain", 10)
	skill_btn.custom_minimum_size = Vector2(52, 52)
	var round_sb := UIKit.flat(Color("#2b1d44"), 26, Color("#b07cff"), 3)
	for k in ["normal", "hover", "pressed", "disabled"]: skill_btn.add_theme_stylebox_override(k, round_sb)
	skill_btn.pressed.connect(func(): game.cast_bolt())
	skill_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(skill_btn)
	undo_btn = UIKit.small_button("↶\nfree", "plain", 11)
	undo_btn.custom_minimum_size = Vector2(46, 52)
	undo_btn.pressed.connect(func(): game.undo())
	undo_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(undo_btn)
	var nx := UIKit.vbox(2); nx.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nx.add_child(UIKit.label("NEXT", 9, UIKit.DIM, "body", 800))
	next_tile = TileView.new(); next_tile.custom_minimum_size = Vector2(40, 40)
	nx.add_child(next_tile)
	row.add_child(nx)

func _build_board() -> void:
	board_box = Control.new(); board_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(board_box)
	board_frame = Panel.new(); board_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	board_box.add_child(board_frame)
	floor_tex = TextureRect.new(); floor_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	floor_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; floor_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	floor_tex.set_anchors_preset(Control.PRESET_FULL_RECT); floor_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	floor_tex.modulate = Color(0.55, 0.55, 0.55)
	board_frame.add_child(floor_tex)
	board_inner = Control.new(); board_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_frame.add_child(board_inner)
	var fr := Panel.new(); fr.set_anchors_preset(Control.PRESET_FULL_RECT); fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fr.add_theme_stylebox_override("panel", UIKit.frame("frame", 4, 4, 4, 4, false))
	board_frame.add_child(fr)

func _build_items() -> void:
	var row := UIKit.hbox(8); row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	for spec in [["smash", "Smash", ["skin-hammer"]], ["blades", "Blades", ["tile-sword", "tile-sword"]], ["potions", "Potions", ["tile-potion", "tile-potion"]]]:
		var b := UIKit.small_button("", "plain", 12)
		b.custom_minimum_size = Vector2(120, 48)
		var h := UIKit.hbox(2); h.set_anchors_preset(Control.PRESET_FULL_RECT); h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ics := Control.new(); ics.custom_minimum_size = Vector2(34 + 10 * (spec[2].size() - 1), 30); ics.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for k in spec[2].size():
			var t := UIKit.texrect(UIKit.icon(spec[2][k]), Vector2(28, 28)); t.position = Vector2(k * 10, 1); ics.add_child(t)
		h.add_child(ics)
		var tx := UIKit.vbox(0); tx.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tx.add_child(UIKit.label(spec[1], 12, UIKit.BONE, "body", 800))
		var price := UIKit.label("", 10, UIKit.GEM, "body", 800); price.name = "Price"
		tx.add_child(price)
		h.add_child(tx)
		b.add_child(h)
		row.add_child(b)
		item_btns[spec[0]] = b
	item_btns.smash.pressed.connect(func(): game.set_smash(not game.smash_mode))
	item_btns.blades.pressed.connect(func(): game.buy_pair("sword"))
	item_btns.potions.pressed.connect(func(): game.buy_pair("potion"))

# ======================= layout =======================
func _layout() -> void:
	var vs := get_viewport_rect().size
	var safe := _safe_rect(vs)
	var w := minf(MAX_W, safe.size.x)
	app.position = Vector2(safe.position.x + (safe.size.x - w) / 2.0, safe.position.y)
	app.size = Vector2(w, safe.size.y)
	_bw = floorf(minf(minf(w - 24, 404), safe.size.y - 424))
	_bw = maxf(_bw, 220)
	board_box.custom_minimum_size = Vector2(_bw, _bw)
	board_frame.size = Vector2(_bw, _bw)
	board_inner.size = Vector2(_bw, _bw)
	_place_cells()
	_layout_stage.call_deferred()

## safe area (notch, home indicator) in viewport coordinates
func _safe_rect(vs: Vector2) -> Rect2:
	var full := Rect2(Vector2.ZERO, vs)
	if not (Plugins.is_android() or Plugins.is_ios()): return full
	var win := Vector2(DisplayServer.window_get_size())
	var sa := Rect2(DisplayServer.get_display_safe_area())
	if win.x <= 0 or sa.size.x <= 0: return full
	var k := vs / win
	return Rect2(sa.position * k, sa.size * k).intersection(full)

func _layout_stage() -> void:
	var s := stage.size
	var head: Control = null
	for c in stage.get_children():
		if c.has_meta("is_head"): head = c
	if head:
		head.size = Vector2(s.x * 0.7, 0); head.position = Vector2(s.x * 0.15, 12)
	var ms := minf(minf(s.x * 0.48, 190), s.y * 0.62)
	monster_holder.size = Vector2(ms, ms)
	monster_holder.pivot_offset = Vector2(ms / 2, ms)
	monster_holder.position = Vector2((s.x - ms) / 2.0, s.y * 0.92 - ms)
	monster.size = Vector2(ms, ms); monster.pivot_offset = Vector2(ms / 2, ms * 0.9)
	intent.position = Vector2(s.x - 74, s.y * 0.86 - 80)
	combo_box.position = Vector2(14, s.y * 0.84 - 70)
	relic_bar.position = Vector2(10, 62)

func _cell_geom() -> Array:
	var n := game.N
	var gap := 9.0 if n == 4 else 5.0 if n == 6 else 7.0
	var cs := (_bw - (n + 1) * gap) / n
	return [gap, cs]

func cell_pos(i: int) -> Vector2:
	var g := _cell_geom(); var n := game.N
	return Vector2(g[0] + (i % n) * (g[1] + g[0]), g[0] + (i / n) * (g[1] + g[0]))

func cell_size() -> float: return _cell_geom()[1]

func _place_cells() -> void:
	var cs := cell_size()
	for i in cells.size():
		cells[i].position = cell_pos(i); cells[i].size = Vector2(cs, cs)
	for id in tiles:
		var tv: TileView = tiles[id]
		var at := _grid_index(id)
		if at >= 0: tv.position = cell_pos(at)
		tv.size = Vector2(cs, cs); tv.pivot_offset = tv.size / 2

func _grid_index(id: int) -> int:
	if game.F == null: return -1
	for i in game.F.grid.size():
		var t = game.F.grid[i]
		if t != null and t.id == id: return i
	return -1

## global rect of an anchor: {cell: i} | {anchor: "hero"|"skill"|"monster"|"gems"}
func anchor_rect(a: Dictionary) -> Rect2:
	if a.has("cell"):
		return Rect2(board_inner.global_position + cell_pos(a.cell), Vector2.ONE * cell_size())
	match a.get("anchor", "monster"):
		"hero": return hbar.get_global_rect()
		"skill": return skill_btn.get_global_rect()
		"gems": return gems_lbl.get_global_rect()
	return monster.get_global_rect()

func monster_center() -> Vector2:
	var r := monster.get_global_rect()
	return r.position + Vector2(r.size.x / 2, r.size.y * 0.5)

func in_run() -> bool: return game.F != null and not screens.title_visible()

# ======================= view: board =======================
func fight_started(_r: int) -> void:
	var w: int = game.RUN.world
	arena.texture = UIKit.tex("res://assets/bg/arena-%d.png" % w)
	floor_tex.texture = UIKit.tex("res://assets/bg/board-%d.png" % w)
	for c in cells: c.queue_free()
	cells.clear()
	for id in tiles: tiles[id].queue_free()
	tiles.clear()
	for i in game.N * game.N:
		var c := Panel.new(); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if game.WALL[i]:
			var sb := UIKit.flat(Color("#4a4254"), 10, Color(0, 0, 0, 0.6), 1)
			sb.border_width_bottom = 5; sb.border_color = Color(0, 0, 0, 0.55); sb.shadow_size = 3; sb.shadow_color = Color(0, 0, 0, 0.6)
			c.add_theme_stylebox_override("panel", sb)
		else:
			var sb2 := UIKit.flat(Color(0, 0, 0, 0.3), 12)
			sb2.border_width_top = 2; sb2.border_color = Color(0, 0, 0, 0.5)
			c.add_theme_stylebox_override("panel", sb2)
		board_inner.add_child(c); cells.append(c)
	_place_cells()
	App.audio.music(w)
	screens.hide_all()

func render_board(o := {}) -> void:
	if game.F == null: return
	if o.get("reset", false):
		for id in tiles: tiles[id].queue_free()
		tiles.clear()
	var cs := cell_size()
	var live := {}
	for i in game.F.grid.size():
		var t = game.F.grid[i]
		if t == null: continue
		live[t.id] = true
		var tv: TileView = tiles.get(t.id)
		if tv == null:
			tv = TileView.new(t); tv.size = Vector2(cs, cs); tv.pivot_offset = tv.size / 2; tv.position = cell_pos(i)
			board_inner.add_child(tv); tiles[t.id] = tv
			if o.get("instant", false): pass
			elif o.get("pop", []).has(t.id): _anim_pop(tv)
			elif o.get("cursed", []).has(t.id): _anim_cursed(tv)
			elif o.get("drop", []).has(t.id) or t.t == "junk": _anim_drop(tv)
			else: _anim_spawn(tv)
			if game.smash_mode: _wiggle(tv, true)
		else:
			tv.position = cell_pos(i)
	for id in tiles.keys():
		if not live.has(id):
			var tv: TileView = tiles[id]; tiles.erase(id)
			if o.get("crumble", []).has(id): _crumble(tv)
			else: tv.queue_free()

func slide(moves: Array) -> void:
	for m in moves:
		var tv: TileView = tiles.get(m.id)
		if tv == null: continue
		tv.z_index = 1
		var tw := tv.create_tween()
		tw.tween_property(tv, "position", cell_pos(m.to), 0.095).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)

func bump(dir: String) -> void:
	var d: Vector2 = { "left": Vector2(-6, 0), "right": Vector2(6, 0), "up": Vector2(0, -6), "down": Vector2(0, 6) }[dir]
	var tw := board_inner.create_tween()
	tw.tween_property(board_inner, "position", d, 0.05); tw.tween_property(board_inner, "position", Vector2.ZERO, 0.07)
	App.haptic("bump")

func _anim_pop(tv: Control) -> void:
	tv.z_index = 2; tv.scale = Vector2(0.7, 0.7)
	var tw := tv.create_tween()
	tw.tween_property(tv, "scale", Vector2(1.2, 1.2), 0.1).set_ease(Tween.EASE_OUT)
	tw.tween_property(tv, "scale", Vector2.ONE, 0.08)
	tw.tween_callback(func(): tv.z_index = 0)
	App.haptic("merge")

func _anim_spawn(tv: Control) -> void:
	tv.scale = Vector2.ZERO
	tv.create_tween().tween_property(tv, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

func _anim_drop(tv: Control) -> void:
	var p := tv.position
	tv.position = p + Vector2(0, -70); tv.rotation_degrees = -20; tv.modulate.a = 0
	var tw := tv.create_tween().set_parallel()
	tw.tween_property(tv, "position", p, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)
	tw.tween_property(tv, "rotation_degrees", 0.0, 0.3); tw.tween_property(tv, "modulate:a", 1.0, 0.15)

func _anim_cursed(tv: Control) -> void:
	tv.modulate = Color(2.5, 1.2, 3.0); tv.scale = Vector2(1.25, 1.25)
	var tw := tv.create_tween().set_parallel()
	tw.tween_property(tv, "modulate", Color.WHITE, 0.45); tw.tween_property(tv, "scale", Vector2.ONE, 0.45)

func _crumble(tv: Control) -> void:
	sparks_at({ "rect": tv.get_global_rect() }, 8, "#8d8496", 50)
	var tw := tv.create_tween().set_parallel()
	tw.tween_property(tv, "scale", Vector2(0.2, 0.2), 0.26).set_ease(Tween.EASE_IN)
	tw.tween_property(tv, "rotation_degrees", 40.0, 0.26); tw.tween_property(tv, "modulate:a", 0.0, 0.26)
	tw.chain().tween_callback(tv.queue_free)

func _wiggle(tv: Control, on: bool) -> void:
	if tv.has_meta("wig"):
		(tv.get_meta("wig") as Tween).kill(); tv.remove_meta("wig"); tv.rotation_degrees = 0
	if on:
		var tw := tv.create_tween().set_loops()
		tw.tween_property(tv, "rotation_degrees", 2.0, 0.17); tw.tween_property(tv, "rotation_degrees", -2.0, 0.17)
		tv.set_meta("wig", tw)

func sink(at: int, tile: Dictionary, spent: bool, target: String) -> void:
	if spent:
		var tv: TileView = tiles.get(tile.id)
		if tv: tiles.erase(tile.id); tv.queue_free()
	fly({ "cell": at }, tile, 230, target)

## projectile from an anchor to the monster (or to a HUD target); awaited for hits
func fly(from: Dictionary, tile: Dictionary, dur := 175.0, to := "") -> void:
	var r := anchor_rect(from)
	var p := TileView.new(tile)
	var w := r.size.x if from.has("cell") else 44.0
	p.size = Vector2(w, w); p.pivot_offset = p.size / 2
	p.position = r.get_center() - p.size / 2
	fx.add_child(p)
	var dest := monster_center() + Vector2(randf_range(-20, 20), 0)
	if to != "": dest = anchor_rect({ "anchor": to }).get_center()
	var start := p.position
	var end := dest - p.size / 2
	var spin := -1.0 if randf() < 0.5 else 1.0
	var tw := p.create_tween()
	tw.tween_property(p, "position", start + Vector2((end.x - start.x) * 0.08, 16), dur * 0.22 / 1000.0)
	tw.parallel().tween_property(p, "scale", Vector2(1.3, 1.3), dur * 0.22 / 1000.0)
	tw.parallel().tween_property(p, "rotation_degrees", -15.0 * spin, dur * 0.22 / 1000.0)
	tw.tween_property(p, "position", end, dur * 0.78 / 1000.0).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(p, "scale", Vector2(0.75, 0.75), dur * 0.78 / 1000.0)
	tw.parallel().tween_property(p, "rotation_degrees", 40.0 * spin, dur * 0.78 / 1000.0)
	await tw.finished
	p.queue_free()

# ======================= view: hits & fx =======================
func hit_blocked() -> void:
	App.sfx("clang"); dmg_number("CLANG", "blocked", 22)
	sparks_at({ "anchor": "monster" }, 10, "#dfe6f0", 70); shake("monster", 4, 150)
	App.haptic("block")

func hit_dodged() -> void:
	App.sfx("whoosh"); dmg_number("MISS", "resist", 26)
	var tw := monster.create_tween()
	tw.tween_property(monster, "position:x", -monster.size.x * 0.22, 0.12).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(monster, "rotation_degrees", -8.0, 0.12)
	tw.tween_property(monster, "position:x", 0.0, 0.18); tw.parallel().tween_property(monster, "rotation_degrees", 0.0, 0.18)

func hit_freeze(h: Dictionary, on: bool) -> void:
	if on:
		App.sfx("hit", h.dmg, game.F.combo if game.F else 0, h.get("el"))
		var e: Dictionary = game.F.enemy
		ebar.set_value(e.hp, e.maxHp, "%d / %d" % [ceili(e.hp), e.maxHp], e.get("ward", 0))
		monster.modulate = Color(3, 3, 3)
		App.haptic("big_hit" if h.dmg >= 15 else "hit", clampf(0.6 + h.dmg / 30.0, 0.6, 1.2))
	else:
		monster.modulate = Color.WHITE

func hit_landed(h: Dictionary, warded: int) -> void:
	var size := clampf(24 + h.dmg * 1.6, 24, 72)
	var em: float = h.get("em", 1.0)
	var cls := "warded" if warded else "weak" if em > 1 else "resist" if em < 1 else "crit" if h.get("crit", false) else ""
	dmg_number(str(h.dmg), cls, size, h.get("mult", 0.0))
	if em > 1: dmg_number("WEAK ×%s" % str(snappedf(em, 0.01)), "weak", 18)
	elif em < 1: dmg_number("resisted", "resist", 16)
	sparks_at({ "anchor": "monster" }, 8 + mini(20, h.dmg), h.get("color", "#ffcf6a"), 60 + h.dmg * 3)
	shake("app", clampf(3 + h.dmg * 0.7, 3, 18))
	knockback(clampf(6 + h.dmg, 6, 26))

func knockback(mag: float) -> void:
	var tw := monster_holder.create_tween()
	tw.tween_property(monster_holder, "scale", Vector2(1 + mag / 120.0, 1 - mag / 150.0), 0.08)
	tw.parallel().tween_property(monster, "position:y", -mag, 0.08)
	tw.tween_property(monster_holder, "scale", Vector2.ONE, 0.14).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(monster, "position:y", 0.0, 0.14)

func dmg_number(text: String, cls: String, size: float, mult := 0.0) -> void:
	var c: Array = UIKit.DMG.get(cls, UIKit.DMG[""])
	var l := UIKit.label(text + (" ×%.1f" % mult if mult > 1.001 else ""), int(size), Color(c[0]), "body", 900)
	l.add_theme_color_override("font_outline_color", Color(c[1])); l.add_theme_constant_override("outline_size", 6)
	fx.add_child(l)
	l.reset_size()
	var mc := monster_center()
	l.pivot_offset = l.size / 2
	l.position = mc - l.size / 2 + Vector2(randf_range(-45, 45), -monster.size.y * 0.2 + randf_range(-15, 15))
	l.scale = Vector2(0.3, 0.3); l.modulate.a = 0
	var y0 := l.position.y
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2(1.35, 1.35), 0.126); tw.parallel().tween_property(l, "modulate:a", 1.0, 0.126)
	tw.parallel().tween_property(l, "position:y", y0 - l.size.y * 0.25, 0.126)
	tw.tween_property(l, "scale", Vector2.ONE, 0.37); tw.parallel().tween_property(l, "position:y", y0 - l.size.y * 0.45, 0.37)
	tw.tween_property(l, "position:y", y0 - l.size.y, 0.4); tw.parallel().tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)

func _float_text(at: Vector2, text: String, cls: String) -> void:
	var l := UIKit.label(text, 16, Color(UIKit.FLOAT.get(cls, "#ffffff")), "body", 900)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85)); l.add_theme_constant_override("outline_size", 5)
	fx.add_child(l); l.reset_size()
	l.pivot_offset = l.size / 2
	l.position = at - l.size / 2
	l.scale = Vector2(0.5, 0.5); l.modulate.a = 0
	var y0 := l.position.y
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2(1.15, 1.15), 0.17); tw.parallel().tween_property(l, "modulate:a", 1.0, 0.17)
	tw.parallel().tween_property(l, "position:y", y0 - l.size.y * 0.4, 0.17)
	tw.tween_property(l, "scale", Vector2.ONE, 0.68); tw.parallel().tween_property(l, "position:y", y0 - l.size.y * 1.3, 0.68)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.68).set_ease(Tween.EASE_IN)
	tw.tween_callback(l.queue_free)

func float_at_cell(i: int, text: String, cls: String) -> void:
	var r := anchor_rect({ "cell": i })
	_float_text(r.position + Vector2(r.size.x / 2, r.size.y / 3), text, cls)

func float_at_hero(text: String, cls: String, dx := 0.0) -> void:
	var r := hbar.get_global_rect()
	_float_text(Vector2(r.get_center().x + dx, r.position.y - 4), text, cls)

func gem_float(n: int) -> void:
	var r := gems_lbl.get_global_rect()
	_float_text(Vector2(r.get_center().x, r.end.y + 10), "%s%d 💎" % ["+" if n > 0 else "", n], "gem")

func float_at(pos: Vector2, text: String, cls: String) -> void: _float_text(pos, text, cls)

func sparks_at(anchor: Dictionary, n: int, color: String, spread := 90.0) -> void:
	var c: Vector2
	if anchor.has("rect"): c = (anchor.rect as Rect2).get_center()
	elif anchor.get("anchor") == "monster": c = monster_center()
	else: c = anchor_rect(anchor).get_center()
	var col_ := Color(color)
	for i in n:
		var s := ColorRect.new(); s.color = col_; s.size = Vector2(6, 6); s.pivot_offset = Vector2(3, 3)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sz := 0.6 + randf()
		s.scale = Vector2(sz, sz); s.position = c - Vector2(3, 3)
		fx.add_child(s)
		var a := randf() * TAU; var d := spread * (0.4 + randf() * 0.8)
		var dur := 0.38 + randf() * 0.25
		var tw := s.create_tween().set_parallel()
		tw.tween_property(s, "position", s.position + Vector2(cos(a) * d, sin(a) * d + 20), dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
		tw.tween_property(s, "scale", Vector2.ZERO, dur); tw.tween_property(s, "modulate:a", 0.0, dur)
		tw.chain().tween_callback(s.queue_free)

func shake(target: String, mag: float, dur := 260.0) -> void:
	if mag <= 0: return
	var node: Control = { "app": app, "board": board_inner, "monster": monster_holder, "gems": gems_lbl }.get(target, app)
	var base: Vector2 = node.get_meta("base_pos", node.position)
	node.set_meta("base_pos", base)
	if node.has_meta("shake_tw"): (node.get_meta("shake_tw") as Tween).kill()
	var tw := node.create_tween()
	node.set_meta("shake_tw", tw)
	var step := dur / 8.0 / 1000.0
	for i in 7:
		var m := mag * (1.0 - i / 7.0)
		tw.tween_property(node, "position", base + Vector2(randf_range(-m, m), randf_range(-m, m)), step)
	tw.tween_property(node, "position", base, step)
	tw.tween_callback(func(): node.remove_meta("base_pos"); node.remove_meta("shake_tw"))

func red_flash(strength := 1.0) -> void:
	flash.color.a = 0.55 * strength
	flash.create_tween().tween_property(flash, "color:a", 0.0, 0.38)

func show_combo(c: int) -> void:
	if c < 2:
		combo_box.create_tween().tween_property(combo_box, "modulate:a", 0.0, 0.2)
		return
	combo_hits.text = "%d HIT" % c
	combo_mult_lbl.text = "COMBO ×%.1f" % game.combo_mult(c)
	combo_hits.add_theme_color_override("font_color", UIKit.hsl(clampf(50 - c * 8, 0, 50), 1.0, 0.62))
	combo_box.pivot_offset = combo_box.size / 2
	combo_box.modulate.a = 1.0; combo_box.scale = Vector2(1.6, 1.6); combo_box.rotation_degrees = -6
	var tw := combo_box.create_tween().set_parallel()
	tw.tween_property(combo_box, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(combo_box, "rotation_degrees", -3.0, 0.22)

func banner(text: String, sub := "", hold := 700.0) -> void:
	banner_lbl.text = text; banner_sub.text = sub; banner_sub.visible = sub != ""
	banner_box.pivot_offset = banner_box.size / 2
	banner_box.modulate.a = 0; banner_box.scale = Vector2(1.6, 1.6)
	var total := (hold + 400.0) / 1000.0
	var tw := banner_box.create_tween()
	tw.tween_property(banner_box, "modulate:a", 1.0, total * 0.2); tw.parallel().tween_property(banner_box, "scale", Vector2.ONE, total * 0.2)
	tw.tween_interval(total * 0.6)
	tw.tween_property(banner_box, "modulate:a", 0.0, total * 0.2); tw.parallel().tween_property(banner_box, "scale", Vector2(0.9, 0.9), total * 0.2)
	await tw.finished

func enemy_attack_anim() -> void:
	var tw := monster_holder.create_tween()
	tw.tween_property(monster_holder, "position:y", monster_holder.position.y - 12, 0.13)
	tw.parallel().tween_property(monster_holder, "scale", Vector2(0.94, 0.94), 0.13)
	var y0 := monster_holder.position.y
	tw.tween_property(monster_holder, "position:y", y0 + 46, 0.11)
	tw.parallel().tween_property(monster_holder, "scale", Vector2(1.25, 1.25), 0.11)
	tw.tween_property(monster_holder, "position:y", y0, 0.14)
	tw.parallel().tween_property(monster_holder, "scale", Vector2.ONE, 0.14)
	App.haptic("hurt", 0.6)

func curse_anim(on: bool) -> void:
	monster.self_modulate = Color(1.6, 0.8, 2.0) if on else Color.WHITE

func mount_monster() -> void:
	monster.texture = UIKit.enemy_tex(game.F.enemy.sprite)
	monster.modulate = Color.WHITE; monster.self_modulate = Color.WHITE
	monster_holder.modulate.a = 1.0; monster_holder.rotation_degrees = 0
	_layout_stage()
	var y0 := monster_holder.position.y
	monster_holder.position.y = y0 - monster_holder.size.y * 1.4; monster_holder.scale = Vector2(0.7, 0.7); monster_holder.modulate.a = 0
	var tw := monster_holder.create_tween()
	tw.tween_property(monster_holder, "position:y", y0 + monster_holder.size.y * 0.04, 0.39).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(monster_holder, "scale", Vector2(1.05, 0.92), 0.39); tw.parallel().tween_property(monster_holder, "modulate:a", 1.0, 0.3)
	tw.tween_property(monster_holder, "position:y", y0, 0.13); tw.parallel().tween_property(monster_holder, "scale", Vector2.ONE, 0.13)
	_start_bob()

func _start_bob() -> void:
	if _bob_tw: _bob_tw.kill()
	monster.scale = Vector2.ONE
	_bob_tw = monster.create_tween().set_loops()
	_bob_tw.tween_property(monster, "scale", Vector2(1.03, 0.97), 0.8).set_trans(Tween.TRANS_SINE)
	_bob_tw.tween_property(monster, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_SINE)

func monster_die() -> void:
	App.sfx("die"); App.haptic("victory")
	sparks_at({ "anchor": "monster" }, 40, game.F.enemy.get("color", "#ffffff"), 160); shake("app", 16, 400)
	if _bob_tw: _bob_tw.kill()
	var tw := monster_holder.create_tween()
	tw.tween_property(monster_holder, "scale", Vector2(1.15, 0.85), 0.18); tw.parallel().tween_property(monster, "modulate", Color(3, 3, 3), 0.18)
	tw.tween_property(monster_holder, "scale", Vector2(0.2, 0.2), 0.42).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(monster_holder, "rotation_degrees", 20.0, 0.42)
	tw.parallel().tween_property(monster_holder, "modulate:a", 0.0, 0.42)
	await tw.finished

func pulse_relic(k: String) -> void:
	for c in relic_bar.get_children():
		if c.get_meta("relic", "") == k:
			c.pivot_offset = c.size / 2
			var tw := c.create_tween()
			tw.tween_property(c, "scale", Vector2(1.35, 1.35), 0.15); tw.tween_property(c, "scale", Vector2.ONE, 0.27)

func hint(text: String) -> void:
	hint_lbl.text = "[center]%s[/center]" % text

func sfx(name: String, a: Variant = null, b: Variant = null, c: Variant = null) -> void:
	App.sfx(name, a, b, c)
	match name:
		"hurt": App.haptic("hurt")
		"block": App.haptic("block")
		"coin": App.haptic("coin")
		"lose": App.haptic("defeat")

func set_smash_ui(on: bool) -> void:
	for id in tiles: _wiggle(tiles[id], on)

func no_gems() -> void:
	shake("gems", 4, 200)
	hint("Not enough 💎. Clear rooms to earn more.")
	App.sfx("nope")

func loot_screen(id: String, worn: bool, from: String) -> void:
	await screens.loot(id, worn, from)

func show_relic_pick(opts: Array, healed: int) -> void: screens.relic_pick(opts, healed)
func show_end(won: bool, reason: String) -> void: screens.end_screen(won, reason)
func hide_end() -> void: screens.close("end")
func show_title() -> void: screens.show_title()

# ======================= view: HUD =======================
func hud() -> void:
	if game.F == null: return
	var F: Dictionary = game.F; var R: Dictionary = game.RUN; var e: Dictionary = F.enemy
	ename.text = e.name
	ebar.set_value(e.hp, e.maxHp, "%d / %d%s" % [ceili(e.hp), e.maxHp, " · ward %d" % e.ward if e.get("ward", 0) else ""], e.get("ward", 0))
	var tr: Array = []
	if e.get("boss", false): tr.append("[b][color=#ffd35a]BOSS[/color][/b]")
	if e.get("armored", 0): tr.append("[b][color=#ffd35a]ARMORED[/color][/b] tier %d+" % e.armored)
	var AB := { "poison": "poisons", "curse": "weakens your best attack", "drain": "drains HP", "enrage": "enrages", "burn": "burns",
		"regen": "regen %s/swipe" % e.get("regen", 0), "ward": "wards +%s" % e.get("wardAmt", 0), "spikes": "spiked",
		"summon": "summons a boulder every 3rd attack", "dodge": "dodges 20%", "manaburn": "burns mana" }
	for k in e.abilities: tr.append(AB.get(k, k))
	if e.get("weak"): tr.append("weak %s" % Defs.d().EL[e.weak].ic)
	if e.get("resist"): tr.append("resists %s" % Defs.d().EL[e.resist].ic)
	if e.get("burnT", 0) > 0: tr.append("[b][color=#ffd35a]🔥 %d×%d[/color][/b]" % [e.burnDmg, e.burnT])
	if e.get("venom", 0) > 0: tr.append("[b][color=#ffd35a]🐍 %d[/color][/b]" % e.venom)
	etraits.text = "[center]%s[/center]" % " · ".join(tr)
	var danger := false
	var ring := UIKit.flat(Color(0, 0, 0, 0.6), 28, UIKit.LINE, 3)
	if game.is_inf(e.cdMax):
		cd_lbl.text = "zzz"; cd_lbl.add_theme_font_size_override("font_size", 16); atk_lbl.text = "harmless"; intent_lbl.text = "TRAINING"
	else:
		cd_lbl.text = str(int(e.cd)); cd_lbl.add_theme_font_size_override("font_size", 24); atk_lbl.text = "⚔ %d" % e.atk; intent_lbl.text = "ATTACKS IN"
		danger = e.cd <= 1
		ring.border_color = UIKit.BLOOD if danger else UIKit.GOLD
	intent.add_theme_stylebox_override("panel", ring)
	if danger and _danger_tw == null:
		_danger_tw = intent.create_tween().set_loops()
		_danger_tw.tween_property(intent, "scale", Vector2(1.08, 1.08), 0.25); _danger_tw.tween_property(intent, "scale", Vector2.ONE, 0.25)
	elif not danger and _danger_tw != null:
		_danger_tw.kill(); _danger_tw = null; intent.scale = Vector2.ONE

	hbar.set_value(R.hp, R.maxHp, "%d / %d%s" % [maxi(0, R.hp), R.maxHp, " +%d" % F.oh if F.oh else ""], F.oh)
	hbar.poisoned = F.poison or F.burn > 0
	var ch: Array = []
	if F.oh: ch.append("✚ %d overheal" % F.oh)
	if F.poison: ch.append("☠ POISON")
	if F.burn > 0: ch.append("🔥 BURN %d" % F.burn)
	if F.get("thorns", 0) > 0: ch.append("🌵 %d" % F.thorns)
	if F.get("stone") != null: ch.append("🪨 −%d ×%d" % [F.stone.amt, F.stone.left])
	if F.get("cleanse", 0) > 0: ch.append("🌿 ×%d" % F.cleanse)
	chips.text = "  ".join(ch)
	skill_btn.visible = game.mana_on()
	var ready: bool = F.mana >= Defs.d().MANA_MAX
	skill_btn.text = "BOLT\n%d/%d" % [F.mana, Defs.d().MANA_MAX]
	skill_btn.modulate = Color(1.3, 1.1, 1.6) if ready else Color.WHITE
	undo_btn.disabled = F.snap == null
	var inv := App.profile.inv
	undo_btn.text = "↶\n%s" % ("free" if F.undos > 0 else "📦%d" % inv.undo if inv.undo > 0 else "💎%d" % Defs.d().COST.undo)
	_price(item_btns.smash, F.smashes, "smash"); _price(item_btns.blades, 0, "blades"); _price(item_btns.potions, 0, "potions")
	item_btns.smash.modulate = Color(1.4, 0.8, 0.8) if game.smash_mode else Color.WHITE
	item_btns.smash.disabled = F.over
	var no_pair: bool = F.over or game.adj_pair() == null
	item_btns.blades.disabled = no_pair; item_btns.potions.disabled = no_pair
	item_btns.potions.visible = game.room_types().has("potion")
	gems_lbl.text = "💎 %d" % App.profile.gems
	next_tile.set_tile(F.next)
	_render_relics()
	_render_map()

func _price(b: Button, free_left: int, item: String) -> void:
	var l: Label = b.find_child("Price", true, false)
	var inv: int = App.profile.inv.get(item, 0)
	l.text = "FREE ×%d" % free_left if free_left > 0 else "📦 ×%d" % inv if inv > 0 else "💎 %d" % Defs.d().COST[item]
	l.add_theme_color_override("font_color", UIKit.CASH if free_left > 0 or inv > 0 else UIKit.GEM)

func _render_relics() -> void:
	var have: String = ",".join(game.RUN.relics) + "|" + ",".join(game.RUN.gearIds)
	if relic_bar.get_meta("have", "") == have: return
	relic_bar.set_meta("have", have)
	UIKit.clear(relic_bar)
	for spec in game.RUN.gearIds.map(func(k): return ["gear", k]) + game.RUN.relics.map(func(k): return ["relic", k]):
		var D: Dictionary = Defs.d().GEAR[spec[1]] if spec[0] == "gear" else Defs.d().RELICS[spec[1]]
		var b := Button.new(); b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(36, 36)
		var sb := UIKit.flat(Color("#2a2034"), 18, Color(UIKit.RARITY.get(D.get("rar", ""), UIKit.GOLD), 0.7), 2)
		for k in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(k, sb)
		b.icon = UIKit.icon("%s-%s" % spec); b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 26)
		b.set_meta("relic", spec[1] if spec[0] == "relic" else "")
		b.pressed.connect(func(): _relic_tip(b, D))
		relic_bar.add_child(b)

func _relic_tip(b: Control, D: Dictionary) -> void:
	if relic_tip.visible and relic_tip.get_meta("k", "") == D.name:
		relic_tip.visible = false; return
	relic_tip.set_meta("k", D.name)
	relic_tip.text = "%s\n%s" % [D.name, D.desc]
	relic_tip.position = Vector2(52, minf(b.position.y + relic_bar.position.y, stage.size.y - 90))
	relic_tip.visible = true
	var my: String = relic_tip.get_meta("k", "")
	get_tree().create_timer(3.0).timeout.connect(func(): if relic_tip.get_meta("k", "") == my: relic_tip.visible = false)

func _render_map() -> void:
	UIKit.clear(map_box)
	var W: Dictionary = Defs.worlds()[game.RUN.world]
	map_box.add_child(UIKit.label(W.ic, 14))
	for i in game.ROOMS.size():
		if i > 0:
			var ln := ColorRect.new(); ln.color = UIKit.LINE; ln.custom_minimum_size = Vector2(8, 2)
			ln.size_flags_vertical = Control.SIZE_SHRINK_CENTER; map_box.add_child(ln)
		var done: bool = i < game.RUN.room; var cur: bool = i == game.RUN.room
		var gift: bool = not App.profile.gear.drops.has("%d-%d" % [game.RUN.world, i])
		var sb := UIKit.flat(UIKit.TORCH if cur else Color("#5b4a2a") if done else UIKit.STONE2, 11, Color.WHITE if cur else UIKit.GOLD if done else UIKit.LINE, 2)
		var holder := Control.new(); holder.custom_minimum_size = Vector2(22, 22); holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var p := Panel.new(); p.add_theme_stylebox_override("panel", sb); p.size = Vector2(22, 22)
		holder.add_child(p)
		var l := UIKit.label("☠" if game.ROOMS[i].enemy.get("boss", false) else str(i + 1), 10, Color("#1b1520") if cur else UIKit.GOLD if done else UIKit.BONE, "body", 800)
		l.size = Vector2(22, 22); holder.add_child(l)
		if gift:      # gear drop still waiting in this room
			var dot := Panel.new(); dot.add_theme_stylebox_override("panel", UIKit.flat(Color("#c77dff"), 4)); dot.size = Vector2(7, 7); dot.position = Vector2(17, -2)
			holder.add_child(dot)
		map_box.add_child(holder)

# ======================= input =======================
## board input: taps and swipes reach the root Control when no button or menu is on top.
## Phones deliver touches as emulated mouse events (input_devices/pointing/emulate_mouse_from_touch),
## so one path serves both desktop mouse and touch.
func _gui_input(ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT): return
	var p: Vector2 = ev.global_position
	if ev.pressed:
		if game.smash_mode and game.F != null:
			var i := _cell_at(p)
			if i >= 0 and game.F.grid[i] != null: game.smash_at(i)
			_touch_start = null
			return
		_touch_start = p
	elif _touch_start != null:
		var d: Vector2 = p - _touch_start
		_touch_start = null
		if maxf(absf(d.x), absf(d.y)) < 22: return
		game.do_swipe(("right" if d.x > 0 else "left") if absf(d.x) > absf(d.y) else ("down" if d.y > 0 else "up"))

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		screens.key(ev)

func _cell_at(p: Vector2) -> int:
	var local := p - board_inner.global_position
	for i in game.N * game.N:
		if Rect2(cell_pos(i), Vector2.ONE * cell_size()).has_point(local): return i
	return -1

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and screens:      # Android back button
		screens.back()
	elif what == NOTIFICATION_APPLICATION_PAUSED and screens and in_run() and not game.paused:
		screens.open_pause()
