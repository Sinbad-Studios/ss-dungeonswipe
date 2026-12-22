class_name Profile
extends RefCounted
## Everything the player keeps between runs (the web build's localStorage keys), plus the rules that
## spend it: tile bag, gear, market purchases. Saved as one JSON file; `path == ""` keeps it in memory (tests).

signal changed            ## any saved value changed (UI refresh)
signal gems_changed(gems: int)

var path := ""
var gems := 0
var prog := {}            ## unlocked: int, cleared: [bool], best: [int]
var inv := {}             ## smash, blades, potions, undo, revive
var boost := {}           ## next-run boosts: ration, elixir, map, whet
var meta := {}            ## starter (bought), adDay, ads (watched today)
var upg := {}             ## sharp, vigor, brew, tempo, toolkit
var cos := {}             ## owned skins, weapon, tile: family -> skin
var tiles_owned := {}
var bag: Array = []
var gear := {}            ## owned: [id], equip: {rings: [id|null, id|null], armor: id|null}, drops: {"w-r": id|"gems"}
var audio := {}           ## sfx, music
var haptics := true
var updated_at := 0       ## unix seconds of the last save (cloud-save conflict check)

static func D() -> Dictionary: return Defs.d()

func _init(save_path := "") -> void:
	path = save_path
	reset()
	if path != "": load_file()

func reset() -> void:
	gems = D().GEM_START
	prog = { "unlocked": 0, "cleared": [], "best": [] }
	inv = { "smash": 0, "blades": 0, "potions": 0, "undo": 0, "revive": 0 }
	boost = {}
	meta = { "starter": false, "adDay": "", "ads": 0 }
	upg = { "sharp": 0, "vigor": 0, "brew": 0, "tempo": 0, "toolkit": 0 }
	cos = { "owned": ["sword"], "weapon": "sword", "tile": {} }
	tiles_owned = { "sword2": 1, "sword3": 0, "potion2": 0, "potion3": 0, "mana1": 0, "mana2": 0 }
	bag = D().DEFAULT_BAG.duplicate()
	gear = { "owned": [], "equip": { "rings": [null, null], "armor": null }, "drops": {} }
	audio = { "sfx": true, "music": true }
	haptics = true
	updated_at = 0

# ---------------- persistence ----------------
func to_dict() -> Dictionary:
	return { "v": 1, "gems": gems, "prog": prog, "inv": inv, "boost": boost, "meta": meta, "upg": upg, "cos": cos,
		"tiles": tiles_owned, "bag": bag, "gear": gear, "audio": audio, "haptics": haptics, "updated_at": updated_at }

func from_dict(s: Dictionary) -> void:
	s = Defs.norm(s)
	reset()
	gems = int(s.get("gems", gems))
	for k in ["prog", "inv", "meta", "upg", "audio"]:
		var cur: Dictionary = get(k)
		var src = s.get(k, {})
		if src is Dictionary: cur.merge(src, true)
	if s.get("boost") is Dictionary: boost = s.boost
	if s.get("cos") is Dictionary: cos.merge(s.cos, true)
	if not (cos.get("tile") is Dictionary): cos.tile = {}
	if s.get("tiles") is Dictionary: tiles_owned.merge(s.tiles, true)
	var b = s.get("bag")
	if b is Array and b.all(func(k): return D().TILE_KINDS.has(k)): bag = b.slice(0, D().BAG_SIZE)
	var g = s.get("gear")
	if g is Dictionary:
		if g.get("owned") is Array: gear.owned = g.owned
		if g.get("equip") is Dictionary and g.equip.get("rings") is Array: gear.equip = g.equip
		if g.get("drops") is Dictionary: gear.drops = g.drops
	haptics = bool(s.get("haptics", true))
	updated_at = int(s.get("updated_at", 0))

func save() -> void:
	updated_at = int(Time.get_unix_time_from_system())
	changed.emit()
	if path == "": return
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify(to_dict()))
	f.close()
	DirAccess.rename_absolute(tmp, path)          # atomic replace: a crash mid-write never corrupts the save

func load_file() -> void:
	if not FileAccess.file_exists(path): return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary: from_dict(data)

func set_gems(v: int) -> void:
	gems = maxi(0, v)
	gems_changed.emit(gems)
	save()

# ---------------- tile bag ----------------
func in_bag(k: String) -> int: return bag.count(k)
func can_add(k: String) -> bool:
	var K := Defs.kind(k)
	return bag.size() < D().BAG_SIZE and (K.get("free", false) or in_bag(k) < int(tiles_owned.get(k, 0)))
func bag_swords() -> int: return bag.filter(func(k): return Defs.is_atk(Defs.kind(k).t)).size()
func bag_valid() -> bool: return bag.size() == D().BAG_SIZE and bag_swords() >= 2
func bag_remove(i: int) -> void: bag.remove_at(i); save()
func bag_add(k: String) -> bool:
	if not can_add(k): return false
	bag.append(k); save(); return true
func bag_fill() -> void:
	while bag.size() < D().BAG_SIZE: bag.append("sword1")
	save()
func bag_reset() -> void:
	var out: Array = []
	var dflt: Array = D().DEFAULT_BAG
	for i in dflt.size():
		var k: String = dflt[i]
		if Defs.kind(k).get("free", false) or dflt.slice(0, i + 1).count(k) <= int(tiles_owned.get(k, 0)): out.append(k)
	bag = out
	bag_fill()

# ---------------- gear ----------------
func equipped_gear() -> Array:
	var out: Array = []
	for id in gear.equip.rings + [gear.equip.armor]:
		if id != null and D().GEAR.has(id) and gear.owned.has(id): out.append(id)
	return out

## combined effect of the equipped gear; fixed for the whole run
func gear_fx() -> Dictionary:
	var g := { "elem": {}, "venomPlus": 0, "cdPlus": 0, "potionMult": 1.0, "manaPlus": 0, "comboCap": 0, "burnT": 0, "burnDmg": 0,
		"chillX": 1, "armor": 0, "maxHp": 0, "startOh": 0, "burnImmune": false, "junkResist": 0, "leech": 0, "trueAim": false,
		"manaGuard": false, "spikeImmune": false }
	for id in equipped_gear():
		var fx: Dictionary = Defs.gear(id).get("fx", {})
		for k in fx:
			var v = fx[k]
			if k == "elem":
				for el in v: g.elem[el] = g.elem.get(el, 0) + v[el]
			elif k == "potionMult": g.potionMult *= v
			elif k == "chillX": g.chillX = maxf(g.chillX, v)
			elif v is bool: g[k] = g.get(k, false) or v
			else: g[k] = g.get(k, 0) + v
	return g

## rarities that can still roll from weight column col (0 enemy, 1 boss, 2/3 chests)
func gear_rars(col: int, strict: bool) -> Dictionary:
	var left: Array = D().GEAR.keys().filter(func(id): return not gear.owned.has(id))
	var has_r := func(r): return left.any(func(id): return D().GEAR[id].rar == r)
	var rars: Array = D().RARITY.keys().filter(func(r): return D().RARITY[r].w[col] > 0 and has_r.call(r))
	if rars.is_empty() and not strict: rars = D().RARITY.keys().filter(func(r): return has_r.call(r))
	return { "left": left, "rars": rars }

func roll_gear(col: int, strict := false) -> Variant:
	var gr := gear_rars(col, strict)
	var rars: Array = gr.rars
	if rars.is_empty(): return null
	var wsum := 0.0
	for r in rars: wsum += (D().RARITY[r].w[col] if D().RARITY[r].w[col] else 1)
	var roll := randf() * wsum
	var rar: String = rars[0]
	for r in rars:
		roll -= (D().RARITY[r].w[col] if D().RARITY[r].w[col] else 1)
		if roll < 0: rar = r; break
	var pool: Array = gr.left.filter(func(id): return D().GEAR[id].rar == rar)
	return pool[randi() % pool.size()]

## returns true if it went straight into a free slot
func grant_gear(id: String) -> bool:
	var G := Defs.gear(id)
	gear.owned.append(id)
	var worn := false
	if G.slot == "tile":
		tiles_owned[G.tile] = int(tiles_owned.get(G.tile, 0)) + 1
	elif G.slot == "ring":
		var i: int = gear.equip.rings.find(null)
		if i >= 0: gear.equip.rings[i] = id; worn = true
	elif gear.equip.armor == null:
		gear.equip.armor = id; worn = true
	save()
	return worn

func equip_gear(id: String, pick: String = "") -> void:
	var E: Dictionary = gear.equip
	if Defs.gear(id).slot == "armor": E.armor = id
	else:
		var i: int = 0 if pick == "r0" else 1 if pick == "r1" else E.rings.find(null)
		if i < 0: i = 1
		E.rings[i] = id
	save()

func unequip_gear(id: String) -> void:
	var E: Dictionary = gear.equip
	if E.armor == id: E.armor = null
	E.rings = E.rings.map(func(x): return null if x == id else x)
	save()

# ---------------- market ----------------
func _today() -> String: return Time.get_date_string_from_system(true)

func ads_left_today() -> int:
	if meta.adDay != _today(): meta.adDay = _today(); meta.ads = 0
	return D().AD_PER_DAY - int(meta.ads)

func buy_item(offer_id: String) -> bool:
	var o: Dictionary = D().MARKET.items.filter(func(x): return x.id == offer_id)[0]
	if gems < o.cost: return false
	inv[o.item] = int(inv.get(o.item, 0)) + o.qty
	set_gems(gems - o.cost); return true

func buy_boost(id: String) -> bool:
	var o: Dictionary = D().MARKET.boosts.filter(func(x): return x.id == id)[0]
	if gems < o.cost or boost.get(id, false): return false
	boost[id] = true
	set_gems(gems - o.cost); return true

func buy_tile(k: String) -> bool:
	var K := Defs.kind(k)
	if gems < K.cost: return false
	tiles_owned[k] = int(tiles_owned.get(k, 0)) + 1
	if can_add(k): bag.append(k)
	set_gems(gems - K.cost); return true

## returns the gear id won, or null
func buy_chest(chest_id: String) -> Variant:
	var c: Dictionary = D().CHESTS.filter(func(x): return x.id == chest_id)[0]
	if gems < c.cost: return null
	var id = roll_gear(c.col, c.get("strict", false))
	if id == null: return null
	gems -= c.cost
	grant_gear(id)
	set_gems(gems)
	return id

func upgrade_cost(id: String) -> Variant:
	var u: Dictionary = D().UPGRADES.filter(func(x): return x.id == id)[0]
	var lv := int(upg.get(id, 0))
	return u.cost[lv] if lv < u.cost.size() else null

func buy_upgrade(id: String) -> bool:
	var c = upgrade_cost(id)
	if c == null or gems < c: return false
	upg[id] = int(upg.get(id, 0)) + 1
	set_gems(gems - c); return true

func skin_cost(fam: String, id: String) -> int:
	if fam == "sword": return D().SKINS[id].cost
	if id == "default": return 0
	for e in D().TILE_SKINS[fam].list:
		if e[0] == id: return e[2]
	return 0

func skin_key(fam: String, id: String) -> String: return id if fam == "sword" else "%s-%s" % [fam, id]
func skin_owned(fam: String, id: String) -> bool: return skin_cost(fam, id) == 0 or cos.owned.has(skin_key(fam, id))
func skin_on(fam: String, id: String) -> bool:
	return cos.weapon == id if fam == "sword" else cos.tile.get(fam, "default") == id

func set_skin(fam: String, id: String) -> void:
	if fam == "sword": cos.weapon = id
	elif id == "default": cos.tile.erase(fam)
	else: cos.tile[fam] = id
	save()

func buy_skin(fam: String, id: String) -> bool:
	var c := skin_cost(fam, id)
	if gems < c: return false
	cos.owned.append(skin_key(fam, id))
	gems -= c
	set_skin(fam, id)
	set_gems(gems); return true

## real-money rewards: called only after the store confirms the purchase
func grant_gem_pack(pack_id: String) -> void:
	var o: Dictionary = D().MARKET.gems.filter(func(x): return x.id == pack_id)[0]
	set_gems(gems + o.gems)

func grant_starter() -> void:
	if meta.starter: return
	meta.starter = true
	for k in D().STARTER.items: inv[k] = int(inv.get(k, 0)) + D().STARTER.items[k]
	set_gems(gems + D().STARTER.gems)

## called only after the rewarded ad reports the reward
func grant_ad_gems() -> bool:
	if ads_left_today() <= 0: return false
	meta.ads = int(meta.ads) + 1
	set_gems(gems + D().AD_GEMS); return true

# ---------------- art lookups ----------------
func tile_art(t: String) -> String:
	if t == "sword": return D().SKINS.get(cos.weapon, D().SKINS.sword).art
	return "skin-%s-%s" % [t, cos.tile[t]] if cos.tile.has(t) else "tile-" + t
func sword_flame() -> bool: return D().SKINS.get(cos.weapon, {}).get("flame", false)
