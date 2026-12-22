class_name Screens
extends RefCounted
## Menus and overlays, rebuilt from data each time they open (like the web build's innerHTML renders):
## title + world select, bottom nav, market, tile bag, gear, settings, pause, end of run, relic pick, loot.

var m: Node                       ## ui/main.gd
var game: Game
var P: Profile
var bag_filter := "all"           ## Tile Bag list filter: all / attack / defense / other
var layers := {}                  ## name -> Control
var sel_world := 0
var initial_seed := ""
var m_tab := "tiles"
var skin_fam := "sword"
var gear_sel: Variant = null
var gear_pick := ""
var nav: Control

const TABS := ["tiles", "gear", "fight", "market", "settings"]

func _init(main: Node) -> void:
	m = main; game = main.game; P = App.profile
	sel_world = mini(P.prog.unlocked, Defs.worlds().size() - 1)
	initial_seed = "daily-" + Time.get_date_string_from_system(true)

static func D() -> Dictionary: return Defs.d()

# ---------------- layer plumbing ----------------
func _layer(name: String, z := 0) -> Control:
	close(name)
	var root := UIKit.overlay_bg()
	root.z_index = z
	if name in ["title", "bag", "gear", "market", "settings"]: root.add_child(UIKit.menu_bg())
	m.overlays.add_child(root)
	layers[name] = root
	_restack()
	return root

## Godot routes clicks by node order, not z_index: keep sibling order = z order so the nav (z 20)
## stays clickable above tab screens and stays under pause/end/loot (z 25+)
func _restack() -> void:
	var kids: Array[Node] = m.overlays.get_children()
	var order: Array = range(kids.size())
	order.sort_custom(func(a, b): return kids[a].z_index < kids[b].z_index or (kids[a].z_index == kids[b].z_index and a < b))
	for i in order.size(): m.overlays.move_child(kids[order[i]], i)

func close(name: String) -> void:
	if layers.has(name):
		if is_instance_valid(layers[name]): layers[name].queue_free()
		layers.erase(name)
	if name in ["bag", "gear", "market", "settings"] and nav: _sync_nav()

func is_open(name: String) -> bool: return layers.has(name)
func title_visible() -> bool: return layers.has("title")

func hide_all() -> void:
	for k in layers.keys(): close(k)
	if nav: nav.queue_free(); nav = null

func _head(col: VBoxContainer, title: String, on_back: Callable, right := "") -> void:
	var h := UIKit.hbox(10)
	var back := UIKit.small_button("←", "plain", 17); back.custom_minimum_size = Vector2(46, 42)
	back.pressed.connect(on_back)
	h.add_child(back)
	var t := UIKit.label(title, 30, UIKit.BONE, "title"); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	if right != "": h.add_child(UIKit.label(right, 14, UIKit.GEM, "body", 900))
	col.add_child(h)

func _note(col: Control, bb: String) -> void:
	var r := UIKit.rich(bb, 12, UIKit.DIM)
	col.add_child(r)

## market/bag row: [preview] [name, desc, sub] [button]
func _offer(col: Control, preview: Control, name: String, desc: String, sub: String, btn: Control, featured := false, tag := "") -> void:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UIKit.panel(featured))
	var h := UIKit.hbox(10)
	pc.add_child(h)
	if preview: preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(preview)
	var tx := UIKit.vbox(1); tx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if tag != "":
		var tg := UIKit.label(tag, 10, UIKit.GOLD, "body", 900); tg.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; tx.add_child(tg)
	var nl := UIKit.label(name, 15, UIKit.BONE, "body", 800); nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tx.add_child(nl)
	if desc != "":
		var dl := UIKit.rich("", 12, UIKit.DIM); dl.text = desc; tx.add_child(dl)
	if sub != "":
		var sl := UIKit.label(sub, 11, Color("#cfc3dc"), "body", 600); sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; tx.add_child(sl)
	h.add_child(tx)
	if btn: btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER; btn.custom_minimum_size.x = maxf(btn.custom_minimum_size.x, 84); h.add_child(btn)
	col.add_child(pc)

func _mini_tile(k: String, s := 46.0) -> Control:
	var K := Defs.kind(k)
	var tv := TileView.new({ "t": K.t, "l": K.l })
	tv.custom_minimum_size = Vector2(s, s)
	return tv

func _icon_box(name: String, s := 44.0) -> Control:
	return UIKit.texrect(UIKit.icon(name), Vector2(s, s))

func _emoji(e: String, s := 30) -> Control:
	var l := UIKit.label(e, s); l.custom_minimum_size = Vector2(46, 46); return l

func _purchased(btn: Control, label: String) -> void:
	App.sfx("coin"); App.haptic("coin")
	var r := btn.get_global_rect()
	m.sparks_at({ "rect": r }, 14, "#9be7ff", 60)
	m.float_at(Vector2(r.get_center().x, r.position.y - 6), label, "gem")

# ---------------- title ----------------
func show_title() -> void:
	game.quit_run()
	hide_all()
	var root := _layer("title", 0)
	var col := UIKit.vbox(10)
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 10)
	root.add_child(col)
	var sp := Control.new(); sp.custom_minimum_size.y = 30; col.add_child(sp)
	var t := UIKit.label("Dungeon\nSwipe", 58, UIKit.TORCH, "title")
	t.add_theme_constant_override("line_spacing", -16)
	t.add_theme_color_override("font_shadow_color", Color("#5a2200")); t.add_theme_constant_override("shadow_offset_y", 4)
	t.add_theme_constant_override("shadow_offset_x", 0)
	col.add_child(t)
	var ws := UIKit.hbox(4); ws.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(ws)
	var prev := _chev("chev-l", func(): _step_world(-1)); ws.add_child(prev)
	var card := UIKit.vbox(2)
	var w: Dictionary = Defs.worlds()[sel_world]
	var locked: bool = sel_world > P.prog.unlocked
	var cleared: bool = sel_world < P.prog.cleared.size() and P.prog.cleared[sel_world]
	var boss: Dictionary = w.rooms.filter(func(r): return r.enemy.get("boss", false)).front().enemy if w.rooms.any(func(r): return r.enemy.get("boss", false)) else w.rooms.back().enemy
	var bimg := UIKit.texrect(UIKit.enemy_tex(boss.sprite), Vector2(192, 192))
	if locked: bimg.modulate = Color(0, 0, 0, 1)
	else:
		bimg.pivot_offset = Vector2(96, 172)
		var bt := bimg.create_tween().set_loops()
		bt.tween_property(bimg, "scale", Vector2(1.03, 0.97), 0.8).set_trans(Tween.TRANS_SINE); bt.tween_property(bimg, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_SINE)
	var bholder := Control.new(); bholder.custom_minimum_size = Vector2(192, 192); bholder.add_child(bimg)
	if locked:
		var lk := UIKit.texrect(UIKit.px("ic-lock", 4), Vector2(48, 48)); lk.position = Vector2(72, 80); lk.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		bholder.add_child(lk)
	elif cleared:
		var md := UIKit.texrect(UIKit.icon("medal-cleared"), Vector2(44, 44)); md.position = Vector2(148, 140); bholder.add_child(md)
	card.add_child(bholder)
	card.add_child(UIKit.label(w.name, 30, UIKit.DIM if locked else Color("#ffe27a") if cleared else UIKit.BONE, "title"))
	ws.add_child(card)
	var nxt := _chev("chev-r", func(): _step_world(1)); ws.add_child(nxt)
	prev.disabled = sel_world == 0; nxt.disabled = sel_world == Defs.worlds().size() - 1
	var start := UIKit.button("LOCKED" if locked else "ENTER DUNGEON", "hi", 17)
	start.disabled = locked
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start.pressed.connect(_start)
	col.add_child(start)
	col.add_child(UIKit.label("💎 %d" % P.gems, 14, UIKit.GEM, "body", 800))
	# the web title hides the seed / bag / inventory / gear lines (ui.css #titleSeed…{display:none})
	var bottom := Control.new(); bottom.custom_minimum_size.y = 90; col.add_child(bottom)
	_build_nav()
	App.audio.music(-1)

func _chev(name: String, cb: Callable) -> Button:
	var b := Button.new(); b.focus_mode = Control.FOCUS_NONE; b.flat = true
	b.icon = UIKit.px(name, 3); b.custom_minimum_size = Vector2(44, 64)
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new()); b.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", StyleBoxEmpty.new()); b.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	b.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.18))
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	return b

func _step_world(d: int) -> void:
	sel_world = clampi(sel_world + d, 0, Defs.worlds().size() - 1)
	App.sfx("click"); show_title()

func _start() -> void:
	if sel_world > P.prog.unlocked: return
	if not P.bag_valid(): open_tab("tiles"); return
	start_run(initial_seed, sel_world)

func start_run(seed: String, world: int) -> void:
	hide_all()
	game.start_run(seed, world)

func _bag_summary() -> String:
	var c := {}
	for k in P.bag: c[k] = c.get(k, 0) + 1
	var parts: Array = []
	for k in D().TILE_KINDS:
		if c.has(k): parts.append("%s%s" % [D().TILE_KINDS[k].name, " ×%d" % c[k] if c[k] > 1 else ""])
	return "👝 " + " · ".join(parts)

func _inv_summary() -> String:
	var parts: Array = []
	for k in P.inv:
		if P.inv[k] > 0: parts.append("%s×%d" % [D().ITEM_INFO[k].ic, P.inv[k]])
	var b: Array = D().MARKET.boosts.filter(func(o): return P.boost.get(o.id, false)).map(func(o): return o.ic)
	var s := ("📦 " + "  ".join(parts)) if not parts.is_empty() else ""
	if not b.is_empty(): s += ("   ·   " if s != "" else "") + "Next run: " + " ".join(b)
	return s

func _gear_summary() -> String:
	var worn := P.equipped_gear()
	return "🎒 " + " · ".join(worn.map(func(id): return "%s %s" % [D().GEAR[id].ic, D().GEAR[id].name])) if not worn.is_empty() else ""

# ---------------- bottom nav ----------------
func _build_nav() -> void:
	if nav: nav.queue_free()
	nav = Control.new()
	nav.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	nav.offset_top = -76
	nav.z_index = 20
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# web: border-image navbar.png 5 0 0 0 fill / 10px → top 5 rows are the gold edge, the rest repeats as the body
	var bg := Panel.new(); bg.add_theme_stylebox_override("panel", UIKit.frame("navbar", 0, 5, 0, 0))
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	nav.add_child(bg)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 0)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	nav.add_child(row)
	nav.set_meta("row", row)
	m.overlays.add_child(nav)
	_restack()
	for k in TABS:
		var b := Button.new(); b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio = 1.25 if k == "fight" else 1.0
		b.custom_minimum_size.y = 76
		for s in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
		var ic := UIKit.texrect(UIKit.icon("nav-" + k), Vector2(40, 40))
		ic.set_anchors_preset(Control.PRESET_CENTER); ic.position -= Vector2(20, 20); ic.pivot_offset = Vector2(20, 20)
		b.add_child(ic)
		b.set_meta("tab", k); b.set_meta("ic", ic)
		b.pressed.connect(func(): open_tab(k))
		row.add_child(b)
	_sync_nav()

func _cur_tab() -> String:
	for k in ["bag", "gear", "market", "settings"]:
		if layers.has(k): return { "bag": "tiles", "gear": "gear", "market": "market", "settings": "settings" }[k]
	return "fight"

func _sync_nav() -> void:
	if nav == null or not is_instance_valid(nav): return
	var cur := _cur_tab()
	for b in (nav.get_meta("row") as Control).get_children():
		if not b.has_meta("tab"): continue
		var on: bool = b.get_meta("tab") == cur
		b.size_flags_stretch_ratio = (1.8 if on else 1.25 if b.get_meta("tab") == "fight" else 1.0)
		var ic: Control = b.get_meta("ic")
		ic.scale = Vector2(1.5, 1.5) if on else Vector2.ONE
		ic.modulate = Color.WHITE if on else Color(1, 1, 1, 0.8)
		if on: b.add_theme_stylebox_override("normal", UIKit.frame("tab-on", 4, 4, 4, 0))
		else: b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())

func open_tab(k: String) -> void:
	if k == _cur_tab(): return
	for n in ["bag", "gear", "market", "settings"]: close(n)
	App.sfx("click")
	match k:
		"tiles": open_bag()
		"gear": open_gear()
		"market": open_market("tiles")
		"settings": open_settings()
		"fight": show_title()
	_sync_nav()

func _subscreen(name: String) -> VBoxContainer:
	# a screen rebuilding itself (filter, +, remove) keeps its scroll position
	var keep := 0
	if layers.has(name) and is_instance_valid(layers[name]):
		var old_sc := (layers[name] as Node).find_children("*", "ScrollContainer", true, false)
		if not old_sc.is_empty(): keep = (old_sc[0] as ScrollContainer).scroll_vertical
	var root := _layer(name, 10)
	var col := UIKit.scroll_column(root, 404)
	if keep > 0:
		var sc := root.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
		(func(): sc.scroll_vertical = keep).call_deferred()
	var top := Control.new(); top.custom_minimum_size.y = 10; col.add_child(top)
	root.set_meta("col", col)
	return col

func _end_pad(col: Control) -> void:
	var pad := Control.new(); pad.custom_minimum_size.y = 96; col.add_child(pad)

func _back_to_title() -> void:
	for n in ["bag", "gear", "market", "settings"]: close(n)
	show_title()

# ---------------- market ----------------
func open_market(tab := "") -> void:
	if tab != "": m_tab = tab
	var col := _subscreen("market")
	_head(col, "Marketplace", _back_to_title, "💎 %d" % P.gems)
	var tabs := GridContainer.new(); tabs.columns = 4
	tabs.add_theme_constant_override("h_separation", 4); tabs.add_theme_constant_override("v_separation", 4)
	for spec in [["tiles", "Tiles"], ["chests", "Chests"], ["items", "Items"], ["boosts", "Boosts"], ["upgrades", "Upgrades"], ["skins", "Skins"], ["gems", "Gems"]]:
		var b := UIKit.small_button(spec[1], "on" if m_tab == spec[0] else "plain", 13)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): m_tab = spec[0]; open_market())
		tabs.add_child(b)
	col.add_child(tabs)
	match m_tab:
		"tiles": _market_tiles(col)
		"chests": _market_chests(col)
		"items": _market_items(col)
		"boosts": _market_boosts(col)
		"upgrades": _market_upgrades(col)
		"skins": _market_skins(col)
		"gems": _market_gems(col)
	_end_pad(col)
	_sync_nav()

func _buy_btn(cost: int, cb: Callable) -> Button:
	var b := UIKit.small_button("💎 %d" % cost)
	b.disabled = P.gems < cost
	b.pressed.connect(func(): cb.call(b))
	return b

func _market_tiles(col: Control) -> void:
	for k in D().TILE_KINDS:
		var K: Dictionary = D().TILE_KINDS[k]
		if K.get("free", false) or K.get("dropOnly", false): continue
		_offer(col, _mini_tile(k), K.name, K.desc, "Owned %d · in bag %d" % [P.tiles_owned.get(k, 0), P.in_bag(k)],
			_buy_btn(K.cost, func(b): if P.buy_tile(k): _purchased(b, "+1 %s" % K.name); open_market()))
	_note(col, "Stronger tiles are your main progression. Put them in your 👝 Tile Bag; spawns are drawn from the bag.\nElement tiles also merge with a plain Attack tile of the same tier, making a [b]½ element[/b] tile at half elemental strength. Weakness hits deal ×3; the opposite element (🔥↔❄️, ⚡↔🐍) deals ×0.5.")

func _market_chests(col: Control) -> void:
	for c in D().CHESTS:
		var gr := P.gear_rars(c.col, c.get("strict", false))
		var tot := 0
		for r in gr.rars: tot += D().RARITY[r].w[c.col]
		var odds: Array = gr.rars.map(func(r): return "[color=%s]%s %d%%[/color]" % [UIKit.RARITY[r].to_html(false), D().RARITY[r].name, roundi(D().RARITY[r].w[c.col] * 100.0 / maxi(tot, 1))])
		var btn: Button
		if gr.rars.is_empty():
			btn = UIKit.small_button("EMPTY", "owned"); btn.disabled = true
		else:
			btn = _buy_btn(c.cost, func(b):
				var id = P.buy_chest(c.id)
				if id == null: open_market(); return
				_purchased(b, c.name)
				await loot(id, P.equipped_gear().has(id), "You open the %s" % c.name)
				open_market())
		_offer(col, _emoji("🧰" if c.id == "common" else "💰"), c.name, c.desc + "\n" + ("  ".join(odds) if not odds.is_empty() else "Nothing left to find"), "", btn)
	_note(col, "Chests never give gear you already own. Gear goes to 🎒 Gear; tiles go to your 👝 Tile Bag inventory.")

func _market_items(col: Control) -> void:
	for o in D().MARKET.items:
		var I: Dictionary = D().ITEM_INFO[o.item]
		var unit := roundf(o.cost * 10.0 / o.qty) / 10.0
		var save := ""
		if D().COST.has(o.item) and D().COST[o.item] > unit: save = " · save %d%% vs in-run" % roundi((1 - unit / D().COST[o.item]) * 100)
		_offer(col, _icon_box(I.pic) if I.has("pic") else _emoji(I.ic), "%s ×%d" % [I.name, o.qty], o.desc, "Owned %d%s" % [P.inv.get(o.item, 0), save],
			_buy_btn(o.cost, func(b): if P.buy_item(o.id): _purchased(b, "+%d %s" % [o.qty, I.name]); open_market()))
	_note(col, "Items go into your supplies 📦. In a run, free charges are used first, then supplies, then gems.")

func _market_boosts(col: Control) -> void:
	for o in D().MARKET.boosts:
		var btn: Button
		if P.boost.get(o.id, false):
			btn = UIKit.small_button("READY", "owned"); btn.disabled = true
		else:
			btn = _buy_btn(o.cost, func(b): if P.buy_boost(o.id): _purchased(b, o.name); open_market())
		_offer(col, _emoji(o.ic), o.name, o.desc, "Ready for next run" if P.boost.get(o.id, false) else "", btn)
	_note(col, "Boosts apply to your next run only and are used up when it starts.")

func _market_upgrades(col: Control) -> void:
	for u in D().UPGRADES:
		var lv: int = P.upg.get(u.id, 0); var mx: int = u.cost.size(); var done := lv >= mx
		var desc: String = (u.desc[lv - 1].split("→")[1].strip_edges() + " (max)" if mx > 1 else u.desc[lv] + " ✔") if done else u.desc[lv]
		var pips := "".join(range(mx).map(func(i): return "●" if i < lv else "○"))
		var btn: Button
		if done: btn = UIKit.small_button("MAX", "owned"); btn.disabled = true
		else: btn = _buy_btn(u.cost[lv], func(b): if P.buy_upgrade(u.id): _purchased(b, "%s Lv %d" % [u.name, P.upg[u.id]]); open_market())
		_offer(col, _emoji(u.ic), u.name, desc, pips, btn)
	_note(col, "Upgrades are permanent and apply to every run in every world.")

func _market_skins(col: Control) -> void:
	var fams := GridContainer.new(); fams.columns = 5
	fams.add_theme_constant_override("h_separation", 3); fams.add_theme_constant_override("v_separation", 3)
	var list: Array = [["sword", "Attack"]]
	for k in D().TILE_SKINS: list.append([k, D().TILE_SKINS[k].label])
	for f in list:
		var b := UIKit.small_button(f[1], "on" if skin_fam == f[0] else "plain", 11)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): skin_fam = f[0]; open_market())
		fams.add_child(b)
	col.add_child(fams)
	var grid := GridContainer.new(); grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8); grid.add_theme_constant_override("v_separation", 8)
	col.add_child(grid)
	var cards: Array = []
	if skin_fam == "sword":
		for k in D().SKINS: cards.append([k, D().SKINS[k].name, D().SKINS[k].cost, D().SKINS[k].art])
	else:
		cards.append(["default", D().TILE_SKINS[skin_fam].def, 0, "tile-" + skin_fam])
		for e in D().TILE_SKINS[skin_fam].list: cards.append([e[0], e[1], e[2], "skin-%s-%s" % [skin_fam, e[0]]])
	for c in cards:
		var fam := skin_fam; var id: String = c[0]
		var pc := PanelContainer.new(); pc.add_theme_stylebox_override("panel", UIKit.panel(P.skin_on(fam, id)))
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := UIKit.vbox(4)
		pc.add_child(v)
		var tv := TileView.new()
		tv.custom_minimum_size = Vector2(56, 56); tv.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(tv)
		tv.set_tile({ "t": fam, "l": 3 })
		tv.art = UIKit.icon(c[3]); tv.flame = fam == "sword" and D().SKINS[id].get("flame", false); tv.set_process(tv.flame)
		var nl := UIKit.label(c[1], 11, UIKit.BONE, "body", 800); nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; nl.custom_minimum_size.x = 90
		v.add_child(nl)
		var btn: Button
		if P.skin_on(fam, id): btn = UIKit.small_button("ON", "owned", 11); btn.disabled = true
		elif P.skin_owned(fam, id):
			btn = UIKit.small_button("EQUIP", "equip", 11)
			btn.pressed.connect(func(): P.set_skin(fam, id); App.sfx("coin"); open_market())
		else:
			btn = _buy_btn(c[2], func(b): if P.buy_skin(fam, id): _purchased(b, "Skin equipped"); open_market())
		v.add_child(btn)
		grid.add_child(pc)
	_note(col, "Skins are cosmetic only. They never change damage.")

func _market_gems(col: Control) -> void:
	var cash_ok: bool = App.billing.is_available()
	if not P.meta.get("starter", false) and cash_ok:
		var items: Array = []
		for k in D().STARTER.items: items.append("%s×%d" % [D().ITEM_INFO[k].ic, D().STARTER.items[k]])
		var b := UIKit.small_button(App.billing.price_label("starter", D().STARTER.price), "cash")
		b.pressed.connect(func():
			b.disabled = true
			if await App.billing.purchase("starter"): _purchased(b, "Starter Pack")
			open_market())
		_offer(col, _emoji("🎁"), "Starter Pack", "💎 %d + %s" % [D().STARTER.gems, " ".join(items)], "", b, true, "ONE-TIME")
	if App.ads.is_available():
		var left := P.ads_left_today()
		var ab := UIKit.small_button("FREE", "cash"); ab.disabled = left <= 0
		ab.pressed.connect(func():
			ab.disabled = true
			if await App.ads.show_rewarded("gems") and P.grant_ad_gems(): _purchased(ab, "+%d 💎" % D().AD_GEMS)
			open_market())
		_offer(col, _emoji("📺"), "Watch an ad", "+%d 💎 · %d left today" % [D().AD_GEMS, left], "", ab)
	if cash_ok:
		for o in D().MARKET.gems:
			var b := UIKit.small_button(App.billing.price_label(o.id, o.price), "cash")
			b.pressed.connect(func():
				b.disabled = true
				if await App.billing.purchase(o.id): _purchased(b, "+%d 💎" % o.gems)
				open_market())
			_offer(col, _emoji("💎"), "%d Gems" % o.gems, o.name, "", b, false, o.get("tag", ""))
	if App.billing.backend == "debug": _note(col, "Debug build: purchases and ads are simulated and charge nothing.")
	elif not cash_ok: _note(col, "The store is not available on this device.")

# ---------------- tile bag ----------------
func open_bag() -> void:
	var col := _subscreen("bag")
	_head(col, "Tile Bag", _back_to_title, "%d/%d" % [P.bag.size(), D().BAG_SIZE])
	_note(col, "Spawns are drawn from these %d tiles, reshuffled when the bag runs out." % D().BAG_SIZE)
	var slots := GridContainer.new(); slots.columns = 5
	slots.add_theme_constant_override("h_separation", 8); slots.add_theme_constant_override("v_separation", 8)
	slots.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for i in D().BAG_SIZE:
		if i < P.bag.size():
			var b := Button.new(); b.focus_mode = Control.FOCUS_NONE; b.flat = true; b.custom_minimum_size = Vector2(60, 60)
			for s in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
			var tv := _mini_tile(P.bag[i], 56); tv.position = Vector2(2, 2); b.add_child(tv)
			# web .slot .x: 18px red disc with a white ×, top-left corner, overhanging by 6px
			var x := Panel.new(); x.mouse_filter = Control.MOUSE_FILTER_IGNORE
			x.position = Vector2(-6, -6); x.size = Vector2(18, 18)
			var xs := UIKit.flat(UIKit.BLOOD, 9, Color(0, 0, 0, 0.55), 1)
			xs.shadow_color = Color(0, 0, 0, 0.45); xs.shadow_size = 2; xs.shadow_offset = Vector2(0, 1)
			x.add_theme_stylebox_override("panel", xs)
			var xl := UIKit.label("×", 13, Color.WHITE, "body", 900)
			xl.set_anchors_preset(Control.PRESET_FULL_RECT)
			xl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; xl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			xl.position.y = -1
			x.add_child(xl); b.add_child(x)
			var idx: int = i
			b.pressed.connect(func(): P.bag_remove(idx); App.sfx("click"); open_bag())
			slots.add_child(b)
		else:
			var e := Panel.new(); e.custom_minimum_size = Vector2(60, 60)
			e.add_theme_stylebox_override("panel", UIKit.flat(Color(0, 0, 0, 0.2), 10, UIKit.LINE, 2))
			slots.add_child(e)
	col.add_child(slots)
	var counts := { "attack": 0, "potion": 0, "mana": 0, "wild": 0, "bomb": 0 }
	for k in P.bag: counts[Defs.type(Defs.kind(k).t).cat] = counts.get(Defs.type(Defs.kind(k).t).cat, 0) + 1
	_note(col, "⚔️ [b]%d[/b] · 🧪 [b]%d[/b] · 💠 [b]%d[/b] · 🃏 [b]%d[/b] · 💣 [b]%d[/b]    Tap a slot to remove it" % [counts.attack, counts.potion, counts.mana, counts.wild, counts.bomb])
	var warn := "Fill all %d slots to start a run." % D().BAG_SIZE if P.bag.size() < D().BAG_SIZE else "Needs at least 2 attack tiles." if P.bag_swords() < 2 else ""
	if warn != "": col.add_child(UIKit.label(warn, 12, Color("#ff8b7d"), "body", 800))
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 6); tabs.add_theme_constant_override("v_separation", 6)
	for spec in [["all", "All"], ["attack", "⚔️ Attack"], ["defense", "🛡️ Defense"], ["other", "✨ Other"]]:
		var tb := UIKit.small_button(spec[1], "on" if bag_filter == spec[0] else "plain", 13)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var f: String = spec[0]
		tb.pressed.connect(func(): bag_filter = f; open_bag())
		tabs.add_child(tb)
	col.add_child(tabs)
	for k in D().TILE_KINDS:
		var K: Dictionary = D().TILE_KINDS[k]
		if K.get("dropOnly", false) and not P.tiles_owned.get(k, 0) > 0: continue
		if bag_filter != "all" and _bag_group(K.t) != bag_filter: continue
		var free: bool = K.get("free", false)
		var owned: Variant = "∞" if free else P.tiles_owned.get(k, 0)
		var spare: String = "" if free else " · spare %d" % (int(P.tiles_owned.get(k, 0)) - P.in_bag(k))
		var btn: Button
		if not free and not P.tiles_owned.get(k, 0) > 0:
			btn = UIKit.small_button("SHOP", "plain")
			btn.pressed.connect(func(): close("bag"); open_market("tiles"))
		else:
			btn = UIKit.small_button("+", "plain", 20); btn.disabled = not P.can_add(k)
			btn.pressed.connect(func(): if P.bag_add(k): App.sfx("click"); open_bag())
		_offer(col, _mini_tile(k), K.name, K.desc, "In bag %d · owned %s%s" % [P.in_bag(k), str(owned), spare], btn)
	var row := UIKit.hbox(8); row.alignment = BoxContainer.ALIGNMENT_CENTER
	var fill := UIKit.small_button("Fill with Attack I", "plain"); fill.pressed.connect(func(): P.bag_fill(); open_bag())
	var reset := UIKit.small_button("Reset to starter", "plain"); reset.pressed.connect(func(): P.bag_reset(); open_bag())
	row.add_child(fill); row.add_child(reset)
	col.add_child(row)
	_end_pad(col)
	_sync_nav()

## attack = sword, elements, vamp · defense = potion, aegis, thorn, herb, stone · other = mana, wild, bomb
func _bag_group(t: String) -> String:
	match Defs.type(t).get("cat", ""):
		"attack": return "attack"
		"potion": return "defense"
		_: return "other"

# ---------------- gear ----------------
func _gear_icon(id: String, s := 44.0) -> Control:
	var G: Dictionary = D().GEAR[id]
	return _mini_tile(G.tile, s) if G.slot == "tile" else _icon_box("gear-" + id, s)

func open_gear() -> void:
	var col := _subscreen("gear")
	_head(col, "Gear", _back_to_title)
	_note(col, "Wear 2 rings and 1 armor. Changes apply from your next run.")
	var E: Dictionary = P.gear.equip
	var slots := UIKit.hbox(8); slots.alignment = BoxContainer.ALIGNMENT_CENTER
	for spec in [["r0", E.rings[0], "Ring 1"], ["a", E.armor, "Armor"], ["r1", E.rings[1], "Ring 2"]]:
		var b := UIKit.small_button("", "plain"); b.custom_minimum_size = Vector2(120, 96)
		var v := UIKit.vbox(2); v.set_anchors_preset(Control.PRESET_FULL_RECT); v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var id = spec[1]
		if id != null and D().GEAR.has(id):
			var ic := _gear_icon(id, 40); ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; v.add_child(ic)
			var nl := UIKit.label(D().GEAR[id].name, 10, UIKit.RARITY[D().GEAR[id].rar], "body", 800); nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(nl)
			v.add_child(UIKit.label("%s · tap to remove" % spec[2], 9, UIKit.DIM, "body", 600))
			b.pressed.connect(func(): P.unequip_gear(id); open_gear())
		else:
			v.add_child(UIKit.label("＋", 22, UIKit.DIM))
			v.add_child(UIKit.label(spec[2] + (" · pick below" if gear_pick == spec[0] else ""), 10, UIKit.GOLD if gear_pick == spec[0] else UIKit.DIM, "body", 700))
			var key: String = spec[0]
			b.pressed.connect(func(): gear_pick = "" if gear_pick == key else key; open_gear())
		b.add_child(v)
		slots.add_child(b)
	col.add_child(slots)
	if gear_sel != null and (not P.gear.owned.has(gear_sel) or D().GEAR[gear_sel].slot == "tile"): gear_sel = null
	var worn := P.equipped_gear()
	var any: bool = P.gear.owned.any(func(id): return D().GEAR.has(id) and D().GEAR[id].slot != "tile")
	if not any:
		_note(col, "No gear yet. Every enemy drops one item the first time you beat it. Look for the glowing dot on the room map.")
	else:
		if gear_sel == null: _note(col, "Tap an item to see what it does.")
		else:
			var G: Dictionary = D().GEAR[gear_sel]; var on: bool = worn.has(gear_sel)
			var btn := UIKit.small_button("REMOVE" if on else "EQUIP", "owned" if on else "equip")
			var sid: String = gear_sel
			btn.pressed.connect(func():
				if on: P.unequip_gear(sid)
				else: P.equip_gear(sid, gear_pick); gear_pick = ""
				App.sfx("coin"); open_gear())
			_offer(col, _gear_icon(gear_sel), G.name, G.desc, "%s %s" % [D().RARITY[G.rar].name, D().SLOTNAME[G.slot]], btn)
		for kind in ["ring", "armor"]:
			var ids: Array = P.gear.owned.filter(func(id): return D().GEAR.has(id) and D().GEAR[id].slot == kind)
			if ids.is_empty(): continue
			col.add_child(UIKit.label("%sS  %d" % [kind.to_upper(), ids.size()], 12, UIKit.GOLD, "body", 900))
			var grid := GridContainer.new(); grid.columns = 4
			grid.add_theme_constant_override("h_separation", 6); grid.add_theme_constant_override("v_separation", 6)
			for id in ids:
				var b := UIKit.small_button("", "on" if gear_sel == id else "plain"); b.custom_minimum_size = Vector2(92, 88)
				var v := UIKit.vbox(1); v.set_anchors_preset(Control.PRESET_FULL_RECT); v.alignment = BoxContainer.ALIGNMENT_CENTER; v.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var ic := _gear_icon(id, 36); ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; v.add_child(ic)
				var nl := UIKit.label(D().GEAR[id].name + (" ✓" if worn.has(id) else ""), 9, UIKit.RARITY[D().GEAR[id].rar], "body", 800)
				nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(nl)
				b.add_child(v)
				b.pressed.connect(func(): gear_sel = null if gear_sel == id else id; App.sfx("click"); open_gear())
				grid.add_child(b)
			col.add_child(grid)
	_end_pad(col)
	_sync_nav()

# ---------------- settings ----------------
func open_settings() -> void:
	var col := _subscreen("settings")
	_head(col, "Settings", _back_to_title)
	var a := P.audio
	_toggle(col, func(): return "🔊 SOUND ON" if a.sfx else "🔇 SOUND OFF", func(): a.sfx = not a.sfx; P.save())
	_toggle(col, func(): return "🎵 MUSIC ON" if a.music else "🎵 MUSIC OFF", func(): a.music = not a.music; P.save(); App.audio.refresh())
	_toggle(col, func(): return "📳 HAPTICS ON" if P.haptics else "📳 HAPTICS OFF", func(): P.haptics = not P.haptics; P.save(); App.haptic("hit"))
	if App.cloud.is_available():
		var lb := UIKit.button("🏆 LEADERBOARD", "alt"); lb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		lb.pressed.connect(func(): App.cloud.show_leaderboard()); col.add_child(lb)
		var up := UIKit.button("☁ SAVE TO CLOUD NOW", "alt"); up.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		up.pressed.connect(func(): App.cloud.upload(); up.text = "✓ SAVED"); col.add_child(up)
	if OS.is_debug_build():
		col.add_child(UIKit.label("Debug", 11, UIKit.DIM))
		var u := UIKit.button("🛠 UNLOCK ALL WORLDS", "alt"); u.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		u.pressed.connect(func(): P.prog.unlocked = Defs.worlds().size() - 1; P.save(); u.text = "✓ ALL WORLDS UNLOCKED"); col.add_child(u)
		var g := UIKit.button("🛠 +1000 GEMS", "alt"); g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		g.pressed.connect(func(): P.set_gems(P.gems + 1000); g.text = "✓ GEMS: %d" % P.gems); col.add_child(g)
		var seed_row := UIKit.hbox(6); seed_row.alignment = BoxContainer.ALIGNMENT_CENTER
		var le := LineEdit.new(); le.placeholder_text = "custom seed"; le.custom_minimum_size = Vector2(200, 40); le.text = initial_seed
		var ok := UIKit.small_button("USE", "plain")
		ok.pressed.connect(func(): initial_seed = le.text.strip_edges() if le.text.strip_edges() != "" else "daily-" + Time.get_date_string_from_system(true); ok.text = "✓")
		seed_row.add_child(le); seed_row.add_child(ok); col.add_child(seed_row)
	_note(col, "seed: %s" % initial_seed)
	_note(col, "Fonts: Pirata One, Rubik (SIL Open Font License).")
	_end_pad(col)
	_sync_nav()

func _toggle(col: Control, label: Callable, act: Callable) -> void:
	var b := UIKit.button(label.call(), "alt"); b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func(): act.call(); b.text = label.call(); m._sync_mute())
	col.add_child(b)

# ---------------- pause ----------------
func open_pause() -> void:
	if not m.in_run() or game.paused: return
	while game.busy: await m.get_tree().create_timer(0.12).timeout      # let the current move finish first
	if game.smash_mode: game.set_smash(false)
	game.paused = true
	var root := _layer("pause", 30)
	var col := UIKit.vbox(12); col.set_anchors_preset(Control.PRESET_FULL_RECT); col.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(col)
	var W: Dictionary = Defs.worlds()[game.RUN.world]
	col.add_child(UIKit.label("Paused", 40, UIKit.BONE, "title"))
	col.add_child(UIKit.label("%s World %d · %s\nRoom %d of %d · %s" % [W.ic, game.RUN.world + 1, W.name, game.RUN.room + 1, game.ROOMS.size(), game.F.enemy.name], 13, UIKit.DIM, "body", 500))
	var res := UIKit.button("RESUME"); res.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; res.pressed.connect(close_pause); col.add_child(res)
	_confirm(col, "RESTART WORLD", "TAP AGAIN TO RESTART", func(): close_pause(); start_run(game.RUN.seed, game.RUN.world))
	_confirm(col, "QUIT TO MAIN MENU", "TAP AGAIN TO QUIT", func(): close_pause(); show_title())
	var a := P.audio
	_toggle(col, func(): return "🔊 SOUND ON" if a.sfx else "🔇 SOUND OFF", func(): a.sfx = not a.sfx; P.save())
	_toggle(col, func(): return "🎵 MUSIC ON" if a.music else "🎵 MUSIC OFF", func(): a.music = not a.music; P.save(); App.audio.refresh())
	_note(col, "Quitting or restarting ends this run. Gems you already earned are kept.")

func _confirm(col: Control, label: String, armed: String, act: Callable) -> void:
	var b := UIKit.button(label, "alt"); b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func():
		if b.has_meta("armed"): act.call(); return
		b.set_meta("armed", true); b.text = armed; b.add_theme_color_override("font_color", Color("#ffe27a")))
	col.add_child(b)

func close_pause() -> void:
	game.paused = false
	close("pause")

# ---------------- end of run ----------------
func end_screen(won: bool, reason: String) -> void:
	var R: Dictionary = game.RUN; var F: Dictionary = game.F; var s: Dictionary = R.stats
	var secs := int(round((Time.get_ticks_msec() - s.t0) / 1000.0))
	var can_undo: bool = not won and F.snap != null
	var can_revive: bool = not won and not R.revived
	var can_smash: bool = not won and reason == "locked"
	var W: Dictionary = Defs.worlds()[R.world]
	var next_w: Variant = Defs.worlds()[R.world + 1] if R.world + 1 < Defs.worlds().size() else null
	App.cloud.submit_progress()
	var root := _layer("end", 25)
	var col := UIKit.scroll_column(root, 380)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	var sp := Control.new(); sp.custom_minimum_size.y = 40; col.add_child(sp)
	col.add_child(UIKit.label("World\nCleared" if won else "Board\nLocked" if reason == "locked" else "You Fell", 50, UIKit.GOLD if won else UIKit.BONE, "title"))
	var sub := ("%s %s: the %s falls.%s" % [W.ic, W.name, F.enemy.name, " First clear +%d 💎" % D().FIRST_CLEAR_BONUS if R.firstClear else ""]) if won else "%s World %d · Room %d · %s" % [W.ic, R.world + 1, R.room + 1, F.enemy.name]
	var sl := UIKit.label(sub, 13, UIKit.DIM, "body", 600); sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(sl)
	if won and next_w != null and R.firstClear: col.add_child(UIKit.label("🔓 World %d unlocked: %s %s" % [R.world + 2, next_w.ic, next_w.name], 13, UIKit.GOLD, "body", 800))
	if won and next_w == null: col.add_child(UIKit.label("👑 Every world conquered!", 14, UIKit.GOLD, "body", 800))
	var stats := GridContainer.new(); stats.columns = 4; stats.add_theme_constant_override("h_separation", 6)
	for st in [[s.swipes, "swipes"], [s.maxCombo, "best combo"], [s.biggest, "biggest hit"], ["%d:%02d" % [secs / 60, secs % 60], "run time"]]:
		var pc := PanelContainer.new(); pc.add_theme_stylebox_override("panel", UIKit.panel()); pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := UIKit.vbox(0); v.add_child(UIKit.label(str(st[0]), 18, UIKit.BONE, "body", 900)); v.add_child(UIKit.label(st[1], 9, UIKit.DIM, "body", 600))
		pc.add_child(v); stats.add_child(pc)
	col.add_child(stats)
	var tag := func(free: int, item: String) -> String:
		return "free" if free > 0 else "📦 ×%d" % P.inv[item] if P.inv.get(item, 0) > 0 else "💎 %d" % D().COST[item]
	if can_smash: _btn(col, "🔨 SMASH A TILE (%s)" % tag.call(F.smashes, "smash"), "hi", func(): F.over = false; close("end"); game.set_smash(true); m.hud())
	if can_undo: _btn(col, "↶ UNDO LAST SWIPE (%s)" % tag.call(F.undos, "undo"), "alt", func(): game.undo())
	if can_revive:
		if App.ads.is_available():
			_btn(col, "▶ REVIVE (watch an ad)", "ad", func():
				if await App.ads.show_rewarded("revive"): game.revive())
		_btn(col, "📦 REVIVE (×%d)" % P.inv.revive if P.inv.revive > 0 else "💎 %d REVIVE" % D().COST.revive, "alt", func(): if game.spend("revive"): game.revive())
	if won and next_w != null: _btn(col, "ENTER WORLD %d ▶" % (R.world + 2), "hi", func(): sel_world = R.world + 1; start_run(R.seed, sel_world))
	_btn(col, "REPLAY SEED", "alt" if won and next_w != null else "hi", func(): start_run(R.seed, R.world))
	_btn(col, "NEW RUN", "alt", func(): start_run(_random_seed(), R.world))
	_btn(col, "MAIN MENU", "alt", func(): close("end"); show_title())
	var rel: Array = R.relics.map(func(k): return D().RELICS[k].ic)
	_note(col, "seed %s · relics %s" % [R.seed, " ".join(rel) if not rel.is_empty() else "—"])

func _btn(col: Control, text: String, style: String, cb: Callable) -> void:
	var b := UIKit.button(text, style, 15); b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; b.custom_minimum_size.x = 300
	b.pressed.connect(cb)
	col.add_child(b)

func _random_seed() -> String:
	var chars := "abcdefghijklmnopqrstuvwxyz0123456789"
	var s := ""
	for i in 6: s += chars[randi() % chars.length()]
	return s

# ---------------- relic pick / loot ----------------
func relic_pick(opts: Array, healed: int) -> void:
	var root := _layer("relic", 25)
	var col := UIKit.scroll_column(root, 380)
	var sp := Control.new(); sp.custom_minimum_size.y = 60; col.add_child(sp)
	col.add_child(UIKit.label("Choose a relic", 36, UIKit.BONE, "title"))
	var R: Dictionary = game.RUN
	_note(col, "🔥 Campfire: healed %d HP (%d/%d).\nNext: [b]%s[/b]" % [healed, R.hp, R.maxHp, game.ROOMS[R.room + 1].enemy.name])
	for k in opts:
		var b := Button.new(); b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("normal", UIKit.panel()); b.add_theme_stylebox_override("hover", UIKit.panel(true)); b.add_theme_stylebox_override("pressed", UIKit.panel(true))
		b.custom_minimum_size = Vector2(0, 84)
		var h := UIKit.hbox(10); h.set_anchors_preset(Control.PRESET_FULL_RECT); h.offset_left = 16; h.offset_right = -16
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(_icon_box("relic-" + k, 48))
		var v := UIKit.vbox(2); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; v.alignment = BoxContainer.ALIGNMENT_CENTER
		var n := UIKit.label(D().RELICS[k].name, 15, UIKit.BONE, "body", 800); n.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; v.add_child(n)
		var d := UIKit.label(D().RELICS[k].desc, 12, UIKit.DIM, "body", 500); d.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(d)
		h.add_child(v); b.add_child(h)
		b.pressed.connect(func(): App.sfx("coin"); App.haptic("coin"); close("relic"); game.pick_relic(k))
		col.add_child(b)

func loot(id: String, worn: bool, from: String) -> void:
	var G: Dictionary = D().GEAR[id]
	var root := _layer("loot", 40)
	var col := UIKit.vbox(12); col.set_anchors_preset(Control.PRESET_FULL_RECT); col.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(col)
	col.add_child(UIKit.label("Loot!", 44, UIKit.GOLD, "title"))
	col.add_child(UIKit.label(from, 13, UIKit.DIM, "body", 600))
	var pc := PanelContainer.new(); pc.add_theme_stylebox_override("panel", UIKit.panel(true)); pc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pc.custom_minimum_size.x = 340
	var h := UIKit.hbox(10); pc.add_child(h)
	h.add_child(_gear_icon(id, 56))
	var v := UIKit.vbox(2); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var r := UIKit.label("%s %s" % [D().RARITY[G.rar].name, D().SLOTNAME[G.slot]], 11, UIKit.RARITY[G.rar], "body", 900); r.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; v.add_child(r)
	var n := UIKit.label(G.name, 16, UIKit.BONE, "body", 800); n.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; v.add_child(n)
	var d := UIKit.label(G.desc, 12, UIKit.DIM, "body", 500); d.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(d)
	h.add_child(v)
	col.add_child(pc)
	var note := "Added to your Tile Bag inventory. Put it in your bag from 👝 Tile Bag." if G.slot == "tile" else "Equipped. It takes effect from your next run." if worn else "Your slots are full. Swap it in from 🎒 Gear on the title screen."
	var nl := UIKit.label(note, 12, UIKit.DIM, "body", 600); nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; nl.custom_minimum_size.x = 320; nl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(nl)
	var ok := UIKit.button("CONTINUE"); ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(ok)
	App.sfx("loot"); App.haptic("victory")
	await ok.pressed
	close("loot")

# ---------------- cloud ----------------
func cloud_conflict(remote: Dictionary) -> void:
	var root := _layer("cloud", 50)
	var col := UIKit.vbox(12); col.set_anchors_preset(Control.PRESET_FULL_RECT); col.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(col)
	col.add_child(UIKit.label("Cloud save found", 34, UIKit.BONE, "title"))
	var when := Time.get_datetime_string_from_unix_time(int(remote.get("updated_at", 0)), true)
	_note(col, "A newer save from another device (%s UTC): 💎 %d, %d world(s) unlocked.\nThis device: 💎 %d." % [when, int(remote.get("gems", 0)), int(remote.get("prog", {}).get("unlocked", 0)) + 1, P.gems])
	_btn(col, "USE CLOUD SAVE", "hi", func(): App.cloud.use_remote(remote); close("cloud"); show_title())
	_btn(col, "KEEP THIS DEVICE", "alt", func(): close("cloud"); App.cloud.upload())

# ---------------- keys / back ----------------
func key(ev: InputEventKey) -> void:
	var k := ev.keycode
	var dirs := { KEY_LEFT: "left", KEY_RIGHT: "right", KEY_UP: "up", KEY_DOWN: "down", KEY_A: "left", KEY_D: "right", KEY_W: "up", KEY_S: "down" }
	var on_title := title_visible() and not (is_open("market") or is_open("bag") or is_open("gear") or is_open("settings"))
	if on_title and k in [KEY_LEFT, KEY_RIGHT]: _step_world(-1 if k == KEY_LEFT else 1)
	elif on_title and k == KEY_ENTER: _start()
	elif dirs.has(k) and m.in_run(): game.do_swipe(dirs[k])
	elif k in [KEY_Z, KEY_U]: game.undo()
	elif k == KEY_X: game.set_smash(not game.smash_mode)
	elif k == KEY_SPACE: game.cast_bolt()
	elif k == KEY_ESCAPE: back()

func back() -> void:
	if is_open("loot") or is_open("cloud") or is_open("relic"): return
	if is_open("gear") or is_open("bag") or is_open("market") or is_open("settings"): _back_to_title()
	elif game.smash_mode: game.set_smash(false)
	elif game.paused: close_pause()
	elif m.in_run() and not is_open("end"): open_pause()
	elif title_visible(): m.get_tree().quit()
