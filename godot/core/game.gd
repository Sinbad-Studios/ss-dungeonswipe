class_name Game
extends RefCounted
## Dungeon Swipe rules: a function-by-function port of the web build's game script (index.html), kept close
## to it on purpose so behaviour (and seeded boards) match; tests/golden replays recorded web fights against it.
## State lives in plain Dictionaries like the JS objects: RUN (whole run) and F (current fight).
## Everything visible goes through `view` (see NullView); time goes through `clock`.

const DIRS := ["left", "right", "up", "down"]
const SINK := { "potion": "hero", "aegis": "hero", "thorn": "hero", "herb": "hero", "stone": "hero", "mana": "skill" }

var view: Variant = NullView.new()
var clock: Clock
var profile: Profile

var RUN: Variant = null        ## Dictionary while a run is active
var F: Variant = null          ## Dictionary while a fight is active
var N := 5
var WALL: Array = []           ## true = fixed wall cell
var ROOMS: Array = []
var busy := false
var queued: Variant = null
var next_id := 1
var smash_mode := false
var paused := false

func _init(p: Profile, c: Clock) -> void:
	profile = p
	clock = c
	ROOMS = Defs.worlds()[0].rooms

static func D() -> Dictionary: return Defs.d()

# ---------------- small helpers ----------------
func nid() -> int:
	next_id += 1
	return next_id - 1

func has(k: String) -> bool: return RUN != null and RUN.relics.has(k)
func ab(k: String) -> bool: return F != null and F.enemy.abilities.has(k)
func room_types() -> Array: return ROOMS[RUN.room].get("types", ["attack", "potion", "mana", "wild", "bomb"])

func rand() -> float:
	var r := Rng.next(RUN.rng)
	RUN.rng = r[0]
	return r[1]

func pick(arr: Array) -> Variant: return arr[int(floor(rand() * arr.size()))]

func shuffle(arr: Array) -> Array:
	for i in range(arr.size() - 1, 0, -1):
		var j := int(floor(rand() * (i + 1)))
		var t = arr[i]; arr[i] = arr[j]; arr[j] = t
	return arr

func elem_mult(el: Variant, e: Dictionary, pot := 1.0) -> float:
	if el == null: return 1.0
	var raw: float = D().WEAK_X if e.get("weak") == el else D().RESIST_X if e.get("resist") == el else 1.0
	return 1.0 + (raw - 1.0) * pot

func potion_heal(l: int) -> int:
	return Defs.jround((3 * pow(2.0, l - 2) + 1) * (1.5 if has("alchemist") else 1.0) * (1 + 0.15 * profile.upg.brew) * RUN.gear.potionMult)

func sword_dmg(l: int) -> int:
	return Defs.jround((3 * pow(2.0, l - 2) + (2 if has("whetstone") else 0)) * (1 + 0.1 * profile.upg.sharp))

func combo_mult(c: int) -> float:
	var step: float = (0.2 + 0.05 * profile.upg.tempo) * (2.0 if has("drum") else 1.0)
	var cap: float = (4.0 if has("drum") else 2.5) + (RUN.gear.comboCap if RUN != null else 0)
	return minf(cap, 1 + step * (c - 1))

func is_inf(v: Variant) -> bool: return v == null or (v is float and is_inf_f(v))
static func is_inf_f(v: float) -> bool: return not is_finite(v)

# ---------------- board logic ----------------
static func parse_layout(L: Variant) -> Dictionary:
	var rows: Array = L if L != null else ["ooooo", "ooooo", "ooooo", "ooooo", "ooooo"]
	var n := rows.size()
	var walls: Array = []; walls.resize(n * n); walls.fill(false)
	var boulders: Array = []
	for y in n:
		var row: String = rows[y]
		for x in row.length():
			if row[x] == "x": walls[y * n + x] = true
			elif row[x] == "b": boulders.append(y * n + x)
	return { "n": n, "walls": walls, "boulders": boulders }

func line_idx(dir: String, k: int) -> Array:
	var r: Array = []
	for j in N:
		if dir == "left": r.append(k * N + j)
		elif dir == "right": r.append(k * N + (N - 1 - j))
		elif dir == "up": r.append(j * N + k)
		else: r.append((N - 1 - j) * N + k)
	return r

func compute_move(grid: Array, dir: String) -> Dictionary:
	var ng: Array = []; ng.resize(N * N)
	var moves: Array = []; var merges: Array = []; var moved := false
	var segs: Array = []
	for k in N:                       # fixed walls split a line: tiles stack against a wall like a board edge
		var seg: Array = []
		for i in line_idx(dir, k):
			if WALL[i]:
				if not seg.is_empty(): segs.append(seg)
				seg = []
			else: seg.append(i)
		if not seg.is_empty(): segs.append(seg)
	for idx in segs:
		var out: Array = []
		for i in idx:
			var t = grid[i]
			if t == null: continue
			var last = out.back() if not out.is_empty() else null
			var same := false
			if last != null:
				var lt: String = last.tile.t
				var el_mix: bool = (lt == "sword" and Defs.el_of(t.t) != null) or (t.t == "sword" and Defs.el_of(lt) != null)
				var def_mix: bool = (lt == "potion" and Defs.is_def(t.t)) or (t.t == "potion" and Defs.is_def(lt))
				same = lt == t.t or lt == "wild" or t.t == "wild" or el_mix or def_mix
			if last != null and not last.merged and t.t != "junk" and last.tile.t != "junk" and same and last.tile.l == t.l and t.l < D().MAXL:
				last.merged = true; last.srcs.append({ "id": t.id, "from": i })
			else:
				out.append({ "tile": t, "merged": false, "srcs": [{ "id": t.id, "from": i }] })
		for p in out.size():
			var e: Dictionary = out[p]
			var dest: int = idx[p]
			for s in e.srcs:
				moves.append({ "id": s.id, "to": dest })
				if s.from != dest: moved = true
			if e.merged:
				var a: Dictionary = e.tile
				var partner: Dictionary = grid[e.srcs[1].from]
				var rt: String = partner.t if a.t == "wild" else a.t
				if rt == "sword" and Defs.el_of(partner.t) != null: rt = partner.t        # sword + element -> element
				if rt == "potion" and Defs.is_def(partner.t): rt = partner.t              # potion + defensive -> defensive
				var mixed: bool = (Defs.el_of(rt) != null and (a.t == "sword" or partner.t == "sword")) or (Defs.is_def(rt) and (a.t == "potion" or partner.t == "potion"))
				var nt := { "id": nid(), "t": rt, "l": a.l + 1 }
				if mixed or a.get("d") or partner.get("d"): nt.d = 1                       # diluted: half elemental potency
				ng[dest] = nt; merges.append({ "tile": nt, "at": dest }); moved = true
			else:
				ng[dest] = e.tile
	return { "grid": ng, "moves": moves, "merges": merges, "moved": moved }

func any_move(g: Array) -> bool:
	for d in ["left", "right", "up", "down"]:
		if compute_move(g, d).moved: return true
	return false

func neighbors(i: int) -> Array:
	var x := i % N; var y := i / N; var r: Array = []
	if x > 0: r.append(i - 1)
	if x < N - 1: r.append(i + 1)
	if y > 0: r.append(i - N)
	if y < N - 1: r.append(i + N)
	return r.filter(func(j): return not WALL[j])

func empties() -> Array:
	var out: Array = []
	for i in F.grid.size():
		if F.grid[i] == null and not WALL[i]: out.append(i)
	return out

func roll_tile() -> Dictionary:
	if F.pile == null or F.pile.is_empty():                 # reshuffle the bag when the draw pile runs out
		var types := room_types()
		var src: Array = RUN.bag.filter(func(k): return types.has(Defs.type(Defs.kind(k).t).cat))
		if src.is_empty(): src = ["sword1"]
		F.pile = shuffle(src.duplicate())
	var K := Defs.kind(F.pile.pop_back())
	var l: int = K.l
	if l == 1 and has("dice") and rand() < 0.25:
		l = 2; view.pulse_relic("dice")                     # Loaded Dice relic
	return { "t": K.t, "l": l }

func spawn_tile() -> Variant:
	var e := empties()
	if e.is_empty(): return null
	var tile: Dictionary = { "id": nid() }
	tile.merge(F.next)
	F.grid[pick(e)] = tile
	F.next = roll_tile()
	return tile.id

# ---------------- spending ----------------
## returns true if paid: free charge → inventory → gems
func spend(item: String, free_key := "") -> bool:
	if free_key != "" and F != null and F.get(free_key, 0) > 0:
		F[free_key] -= 1; return true
	if profile.inv.get(item, 0) > 0:
		profile.inv[item] -= 1; profile.save(); return true
	var cost: int = D().COST[item]
	if profile.gems >= cost:
		profile.set_gems(profile.gems - cost); view.gem_float(-cost); return true
	view.no_gems()
	return false

# ---------------- hits ----------------
func impact(h: Dictionary) -> void:
	var e: Dictionary = F.enemy
	if h.get("blocked", false):
		view.hit_blocked()
		return
	if ab("dodge") and not h.get("pierce", false) and not RUN.gear.trueAim and h.kind != "thorns" and rand() < 0.2:   # a dodger slips 1 in 5 hits
		view.hit_dodged()
		return
	var dmg: int = h.dmg
	var warded := 0
	if e.ward > 0 and not h.get("pierce", false):
		warded = mini(e.ward, dmg); e.ward -= warded; dmg -= warded
	e.hp = maxi(0, e.hp - dmg)
	RUN.stats.biggest = maxi(RUN.stats.biggest, h.dmg); RUN.stats.dmg += h.dmg
	var stop: float = 40 + minf(120, h.dmg * 4)                 # hit-stop scales with damage
	view.hit_freeze(h, true)
	await clock.wait(stop)
	view.hit_freeze(h, false)
	view.hit_landed(h, warded)
	if h.get("el") != null and h.em >= 1 and e.hp > 0: apply_element(h.el, h.tile.l, h.pot)
	if h.kind == "sword":
		view.pulse_relic("whetstone")
		if h.get("exec", false): view.pulse_relic("executioner")
	if h.kind == "sword" and h.tile.get("t") == "vamp":
		RUN.hp = mini(RUN.maxHp, RUN.hp + h.tile.l); view.float_at_hero("🩸 +%d" % h.tile.l, "heal", 10)
	if has("leech") and h.kind == "sword":
		view.pulse_relic("leech"); RUN.hp = mini(RUN.maxHp, RUN.hp + 1); view.float_at_hero("+1", "heal", 30)
	if RUN.gear.leech and h.kind == "sword":
		RUN.hp = mini(RUN.maxHp, RUN.hp + RUN.gear.leech); view.float_at_hero("+%d" % RUN.gear.leech, "heal", 40)
	if ab("spikes") and not RUN.gear.spikeImmune and h.kind != "thorns" and e.hp > 0:   # touching a spiked foe hurts (never lethal)
		if F.oh > 0: F.oh -= 1
		else: RUN.hp = maxi(1, RUN.hp - 1)
		view.float_at_hero("spiked −1", "hurt", -10); view.sfx("spiked")
	view.hud()

class _Join extends RefCounted:
	signal done
	var left := 0

func run_hits(hits: Array) -> void:
	if hits.is_empty(): return
	var j := _Join.new()
	j.left = hits.size()
	for k in hits.size(): _hit_task(hits[k], k, j)
	if j.left > 0: await j.done

func _hit_task(h: Dictionary, k: int, j: _Join) -> void:
	await clock.wait(k * 85)
	if h.get("from") != null and h.get("tile") != null:
		view.sfx("whoosh")
		await view.fly(h.from, h.tile)
	await impact(h)
	j.left -= 1
	if j.left == 0: j.done.emit()

# ---------------- turn ----------------
func snapshot() -> Dictionary:
	var f: Dictionary = F.duplicate(true)
	f.snap = null
	return { "F": f, "hp": RUN.hp, "rng": RUN.rng, "stats": RUN.stats.duplicate(true) }

func do_swipe(dir: String) -> void:
	if F == null or F.over or paused: return
	if busy:
		queued = dir; return
	if smash_mode: set_smash(false)
	var res := compute_move(F.grid, dir)
	if not res.moved:
		view.bump(dir); return
	busy = true
	F.snap = snapshot()
	view.sfx("swipe")
	view.slide(res.moves)
	await clock.wait(D().SLIDE)
	F.grid = res.grid
	F.swipes += 1; RUN.stats.swipes += 1
	view.render_board({ "pop": res.merges.map(func(m): return m.tile.id) })

	# support merges fly into the HUD. Spent types also leave the board; kept types stay and can merge again.
	for m in res.merges:
		if SINK.has(m.tile.t):
			var spent: bool = D().SPENT.get(m.tile.t, false)
			if spent: F.grid[m.at] = null
			view.sink(m.at, m.tile, spent, SINK[m.tile.t])

	# resolve merges
	var hits: Array = []; var bombs: Array = []
	var potion := false; var any_sword := false
	for m in res.merges:
		var t: String = m.tile.t; var l: int = m.tile.l
		view.sfx("tile", t, l)
		if Defs.is_atk(t):
			any_sword = true
			var el = Defs.el_of(t)
			var pot := 0.5 if m.tile.get("d") else 1.0
			var em := elem_mult(el, F.enemy, pot)
			var blocked: bool = F.enemy.get("armored", 0) and l < F.enemy.armored and el != "storm"       # Storm pierces armor
			if not blocked: F.combo += 1
			var exec := 1.5 if has("executioner") and F.enemy.hp < F.enemy.maxHp * 0.3 else 1.0
			if has("drum") and F.combo >= 2: view.pulse_relic("drum")
			var base: float = sword_dmg(l) * (0.5 if el == "venom" else 1.0) + (RUN.gear.elem.get(el, 0) if el != null else 0)   # gear rings add flat elemental damage
			var mult := combo_mult(F.combo) * exec * em
			var dmg := maxi(1, Defs.jround(base * mult))
			RUN.stats.maxCombo = maxi(RUN.stats.maxCombo, F.combo)
			hits.append({ "kind": "sword", "el": el, "em": em, "pot": pot, "pierce": el == "storm", "exec": exec > 1, "tile": m.tile,
				"from": { "cell": m.at }, "dmg": dmg, "mult": mult, "blocked": blocked, "crit": F.combo >= 3, "color": "#ffcf6a", "combo": F.combo })
		elif t == "bomb":
			bombs.append(m)
		elif t == "mana":
			var g: int = int(pow(2, l - 1)) + RUN.gear.manaPlus
			F.mana = mini(D().MANA_MAX, F.mana + g); view.float_at_cell(m.at, "+%d mana" % g, "mana")
		elif Defs.is_def(t):
			var pot := 0.5 if m.tile.get("d") else 1.0
			if t == "aegis": shield(Defs.jround(3 * l * pot), m.at)
			elif t == "thorn":
				var n := maxi(1, Defs.jround(2 * l * pot)); F.thorns = F.get("thorns", 0) + n
				view.float_at_cell(m.at, "🌵 thorns %d" % F.thorns, "oh")
			elif t == "herb":
				var n := 1 if pot < 1 else 3 if l >= 3 else 2
				F.cleanse = maxi(F.get("cleanse", 0), n); potion = true
				if F.poison or F.burn > 0: F.poison = false; F.burn = 0
				view.float_at_cell(m.at, "🌿 cleansed ×%d" % F.cleanse, "heal")
			elif t == "stone":
				F.stone = { "amt": maxi(1, Defs.jround(l * pot)), "left": 2 }
				view.float_at_cell(m.at, "🪨 −%d dmg ×2" % F.stone.amt, "oh")
			if m.tile.get("d"):                                        # potion mixed in: half a heal too
				potion = true; heal(Defs.jround(potion_heal(l) / 2.0))
		elif t == "potion":
			potion = true; heal(potion_heal(l), m.at)
	# bombs: clear the 8 surrounding tiles and the bomb, hit for each tile cleared
	for m in bombs:
		if F.grid[m.at] == null: continue
		var x0: int = m.at % N; var y0: int = m.at / N; var gone: Array = []
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var x: int = x0 + dx; var y: int = y0 + dy
				if x < 0 or y < 0 or x >= N or y >= N: continue
				var i := y * N + x
				if F.grid[i] != null: gone.append(F.grid[i].id); F.grid[i] = null
		var n := gone.size() - 1
		view.render_board({ "crumble": gone }); view.sparks_at({ "cell": m.at }, 30, "#ffb14d", 120)
		view.shake("board", 8, 260); view.sfx("die"); view.float_at_cell(m.at, "BOOM ×%d" % n, "hurt")
		hits.append({ "kind": "bomb", "tile": { "t": "bomb", "l": m.tile.l }, "from": { "cell": m.at }, "dmg": 3 * maxi(1, n) + 2 * m.tile.l, "color": "#ffb14d", "crit": true })
	# big swords are spent: the tile itself is the projectile, so it leaves the board
	if D().SPEND_TIER != null:
		for m in res.merges:
			if Defs.is_atk(m.tile.t) and m.tile.l >= D().SPEND_TIER:
				F.grid[m.at] = null; view.render_board({})
	if not any_sword: F.combo = 0
	# swords first so the combo reads in order (stable, like JS sort)
	hits = hits.filter(func(h): return h.kind == "sword") + hits.filter(func(h): return h.kind != "sword")
	view.hud()
	if not hits.is_empty():
		if any_sword: view.show_combo(F.combo)
		await run_hits(hits)
	else: view.show_combo(0)

	# elemental damage over time on the enemy
	var E: Dictionary = F.enemy
	if E.hp > 0 and E.get("burnT", 0) > 0: enemy_dot(E.burnDmg, "🔥"); E.burnT -= 1
	if E.hp > 0 and E.get("venom", 0) > 0: enemy_dot(E.venom, "🐍")

	if F.enemy.hp <= 0:
		await victory(); busy = false; return

	# poison tick
	if F.poison and not potion: RUN.hp -= 1; view.float_at_hero("-1 poison", "poison")
	if F.burn > 0 and not potion: RUN.hp -= 2; F.burn -= 1; view.float_at_hero("-2 burn", "hurt", -20)
	if ab("regen") and not (F.enemy.get("venom", 0) > 0): enemy_heal(F.enemy.regen)        # venom stops regeneration

	var spawn_id = spawn_tile()
	view.render_board({ "spawn": spawn_id })

	# enemy countdown
	if not is_inf(F.enemy.cdMax):
		F.enemy.cd -= 1
		if F.enemy.cd <= 0:
			view.hud(); await enemy_attack(); F.enemy.cd = F.enemy.cdMax
	if F.enemy.hp <= 0 and not F.over:                                # thorns can kill on the enemy's own turn
		await victory(); busy = false; return
	view.hud()
	if RUN.hp <= 0:
		await defeat("slain"); busy = false; return
	if not any_move(F.grid):
		await defeat("locked"); busy = false; return
	busy = false
	if queued != null:
		var q: String = queued; queued = null; do_swipe(q)

func apply_element(el: String, l: int, pot := 1.0) -> void:
	var e: Dictionary = F.enemy
	if el == "fire":
		e.burnT = 3 + RUN.gear.burnT; e.burnDmg = maxi(e.get("burnDmg", 0), ceili(l * pot) + RUN.gear.burnDmg)
	elif el == "ice" and not is_inf(e.cdMax):
		e.chill = e.get("chill", 0) + pot * RUN.gear.chillX                # diluted ice builds half a chill per hit
		var n := 0
		while e.chill >= 1 and e.cd < e.cdMax + 2:
			e.chill -= 1; e.cd += 1; n += 1
		if n: view.dmg_number("CHILLED +%d" % n, "warded", 18)
	elif el == "venom":
		e.venom = e.get("venom", 0) + ceili(l * pot) + RUN.gear.venomPlus
	view.hud()

func enemy_dot(n: int, ic: String) -> void:
	var e: Dictionary = F.enemy
	e.hp = maxi(0, e.hp - n); view.dmg_number("%s %d" % [ic, n], "rage", 20); RUN.stats.dmg += n; view.hud()

func enemy_heal(g: int) -> void:
	var e: Dictionary = F.enemy
	g = mini(g, e.maxHp - e.hp)
	if g <= 0 or e.hp <= 0: return
	e.hp += g; view.dmg_number("+%d" % g, "eheal", 22); view.hud()

func enemy_attack() -> void:
	var e: Dictionary = F.enemy
	view.sfx("roar"); view.enemy_attack_anim()
	await clock.wait(250)
	var stone: int = F.stone.amt if F.get("stone") != null and F.stone.left > 0 else 0
	var arm: int = RUN.gear.armor + stone
	var hit: int = maxi(1, e.atk - arm) if e.atk > 0 and arm else e.atk          # armor never takes a hit below 1
	if stone:
		F.stone.left -= 1
		if F.stone.left <= 0: F.stone = null
	if hit < e.atk: view.float_at_hero("🛡 −%d" % (e.atk - hit), "oh", -60)
	var absorbed := mini(F.oh, hit); var taken := hit - absorbed
	F.oh -= absorbed                                                    # overheal soaks damage first
	RUN.hp -= taken
	if absorbed: view.sfx("block"); view.float_at_hero("✚ soaked %d" % absorbed, "oh", -30)
	if taken:
		view.sfx("hurt"); view.red_flash(minf(1, 0.4 + taken / 10.0)); view.float_at_hero("-%d" % taken, "hurt", 20); view.shake("app", 8 + taken)
	else: view.shake("app", 4)
	view.hud()
	if absorbed and has("spiked"): view.pulse_relic("spiked")
	if absorbed and has("spiked"):
		run_hits([{ "kind": "thorns", "tile": { "t": "potion", "l": 3 }, "from": { "anchor": "hero" }, "dmg": absorbed, "color": "#ffe08a" }])
	if F.get("thorns", 0) > 0 and hit > 0:                             # Thorn Bark: the attacker takes the thorns, then they're spent
		var n: int = F.thorns; F.thorns = 0; view.float_at_hero("🌵 thorns %d" % n, "oh", -60)
		await run_hits([{ "kind": "thorns", "tile": { "t": "thorn", "l": 2 }, "from": { "anchor": "hero" }, "dmg": n, "color": "#8fd36a" }])
		if e.hp <= 0: return
	await clock.wait(180)
	if ab("drain") and taken > 0:
		enemy_heal(ceili(taken * 0.6)); await clock.wait(150)
	if ab("enrage"):
		e.atk += 1; view.dmg_number("ENRAGED ⚔+1", "rage", 20); view.hud(); await clock.wait(150)
	if ab("ward"):
		e.ward = e.get("ward", 0) + e.wardAmt; view.dmg_number("WARD +%d" % e.wardAmt, "warded", 20); view.sfx("ward"); view.hud(); await clock.wait(150)
	var clean: bool = F.get("cleanse", 0) > 0                          # Cleansing Herb blocks this attack's ailments
	if clean: F.cleanse -= 1
	if ab("burn"):
		if RUN.gear.burnImmune or clean: view.float_at_hero("🌿 cleansed" if clean else "burn immune", "oh")
		else: F.burn = 3; view.float_at_hero("burning!", "hurt")
		view.hud(); await clock.wait(120)
	if ab("summon"):
		F.summons = F.get("summons", 0) + 1
		if F.summons % 3 == 0:                                         # summons on every 3rd attack only
			var free := empties()
			var live: int = F.grid.filter(func(t): return t != null and t.t == "junk").size()
			if live >= 3: view.float_at_hero("summon fizzled", "oh")      # never more than 3 boulders on the board
			elif not free.is_empty() and not (RUN.gear.junkResist and rand() < RUN.gear.junkResist):
				var i: int = pick(free); F.grid[i] = { "id": nid(), "t": "junk", "l": 1 }; view.render_board({})
				view.sfx("junk"); view.shake("board", 4, 140); view.float_at_cell(i, "boulder!", "junk"); await clock.wait(200)
			elif not free.is_empty(): view.float_at_hero("summon fizzled", "oh")
	if ab("manaburn") and F.mana > 0:
		if RUN.gear.manaGuard: view.float_at_hero("mana guarded", "oh")
		else:
			F.mana = 0; view.float_at_hero("mana burned!", "curse"); view.sfx("manaburn"); view.hud(); await clock.wait(150)
	if ab("poison") and not F.poison and clean: view.float_at_hero("🌿 cleansed", "heal")
	elif ab("poison") and not F.poison:
		F.poison = true; view.float_at_hero("poisoned!", "poison"); view.hud(); await clock.wait(150)
	if ab("curse") and clean: view.float_at_hero("🌿 curse blocked", "heal")
	elif ab("curse"):
		var best := -1
		for i in F.grid.size():
			var t = F.grid[i]
			if t != null and Defs.is_atk(t.t) and (best < 0 or t.l > F.grid[best].l): best = i
		if best >= 0 and F.grid[best].l >= 2:
			view.curse_anim(true); view.sfx("curse")
			var id := nid()
			var nt: Dictionary = F.grid[best].duplicate(); nt.id = id; nt.l -= 1
			F.grid[best] = nt; view.render_board({ "cursed": [id] })
			view.float_at_cell(best, "cursed −1", "curse")
			await clock.wait(380); view.curse_anim(false)

func cast_bolt() -> void:
	if F == null or F.over or busy or F.mana < D().MANA_MAX: return
	busy = true; F.snap = null; F.mana = 0; view.hud()
	view.banner("Arcane Bolt", "%d damage · pierces armor and ward" % D().BOLT_DMG, 300)
	await run_hits([{ "kind": "bolt", "tile": { "t": "mana", "l": 4 }, "from": { "anchor": "skill" }, "dmg": D().BOLT_DMG, "pierce": true, "color": "#c9a2ff", "crit": true }])
	if F.enemy.hp <= 0:
		await victory(); busy = false; return
	view.hud(); busy = false

func undo() -> void:
	if F == null or busy or F.snap == null: return
	if not spend("undo", "undos"): return
	var s: Dictionary = F.snap
	var undos: int = F.undos; var was_over: bool = F.over
	F = s.F.duplicate(true); F.undos = undos; F.snap = null
	RUN.hp = s.hp; RUN.rng = s.rng; RUN.stats = s.stats.duplicate(true); RUN.stats.undos += 1
	if was_over: view.hide_end()
	F.over = false
	view.render_board({ "instant": true, "reset": true }); view.hud(); view.show_combo(F.combo)
	view.sfx("undo")

# ---------------- flow ----------------
func start_run(seed: String, world: int) -> void:
	ROOMS = Defs.worlds()[world].rooms
	var gfx := profile.gear_fx()
	var hp0: int = 40 + 5 * profile.upg.vigor + gfx.maxHp
	var run_bag: Array = profile.bag.duplicate() if profile.bag_valid() else D().DEFAULT_BAG.duplicate()
	RUN = { "seed": seed, "world": world, "gear": gfx, "gearIds": profile.equipped_gear(), "rng": Rng.hash_seed(seed + "#w" + str(world)),
		"room": 0, "bag": run_bag, "hp": hp0, "maxHp": hp0, "relics": [], "revived": false, "firstClear": false,
		"stats": { "swipes": 0, "maxCombo": 0, "biggest": 0, "dmg": 0, "undos": 0, "smashes": 0, "t0": Time.get_ticks_msec() } }
	# consume next-run boosts bought in the marketplace
	var b := profile.boost
	if b.get("ration", false): RUN.maxHp += 10; RUN.hp += 10
	if b.get("whet", false): RUN.relics.append("whetstone")
	RUN.elixir = b.get("elixir", false); RUN.map = b.get("map", false)
	RUN.boosts = b.keys().filter(func(k): return b[k])
	profile.boost = {}; profile.save()
	start_fight(0)

func start_fight(r: int) -> void:
	RUN.room = r
	var def: Dictionary = ROOMS[r].enemy
	var cd_max: float = INF if def.cd == null else float(def.cd + (1 if has("hourglass") else 0) + RUN.gear.cdPlus)
	var lay := parse_layout(ROOMS[r].get("layout"))
	N = lay.n; WALL = lay.walls
	var grid: Array = []; grid.resize(N * N)
	var enemy: Dictionary = def.duplicate(true)
	enemy.resist = D().OPP[def.weak] if def.get("weak") else null
	enemy.abilities = def.get("abilities", [])
	enemy.ward = 0; enemy.maxHp = def.hp; enemy.cdMax = cd_max; enemy.cd = cd_max
	F = { "grid": grid, "enemy": enemy, "oh": 0, "poison": false, "burn": 0, "combo": 0, "mana": 0,
		"pile": null, "next": null, "undos": D().FREE.undo + (1 if has("watch") else 0), "smashes": D().FREE.smash + profile.upg.toolkit,
		"snap": null, "swipes": 0, "over": false }
	smash_mode = false
	if RUN.elixir and r > 0: F.oh = 6
	if RUN.gear.startOh: F.oh = maxi(F.oh, RUN.gear.startOh)
	for i in lay.boulders: F.grid[i] = { "id": nid(), "t": "junk", "l": 1 }
	F.next = roll_tile(); spawn_tile(); spawn_tile()
	view.fight_started(r)
	view.render_board({ "reset": true }); view.mount_monster(); view.hud(); view.show_combo(0)
	view.hint(ROOMS[r].tip)
	var best: Array = profile.prog.best
	while best.size() <= RUN.world: best.append(0)
	best[RUN.world] = maxi(best[RUN.world] if best[RUN.world] != null else 0, r + 1); profile.save()
	var W: Dictionary = Defs.worlds()[RUN.world]
	view.banner("Boss" if def.get("boss", false) else "World %d" % (RUN.world + 1) if r == 0 else "Room %d" % (r + 1),
		"%s · %s" % [W.name, def.name] if r == 0 else def.name, 900 if r == 0 else 600)

func victory() -> void:
	F.over = true
	await view.monster_die()
	view.show_combo(0); view.sfx("win")
	var W: Dictionary = Defs.worlds()[RUN.world]
	var earned: int = W.gems.boss if F.enemy.get("boss", false) else W.gems.room
	var prog := profile.prog
	if F.enemy.get("boss", false):
		while prog.cleared.size() <= RUN.world: prog.cleared.append(false)
		RUN.firstClear = not prog.cleared[RUN.world]
		if RUN.firstClear: earned += D().FIRST_CLEAR_BONUS
		prog.cleared[RUN.world] = true
		prog.unlocked = maxi(prog.unlocked, mini(RUN.world + 1, Defs.worlds().size() - 1))
	profile.set_gems(profile.gems + earned); view.sfx("coin")
	await view.banner("Victory", "%d swipes · +%d 💎" % [F.swipes, earned], 600)
	var drop_key := "%d-%d" % [RUN.world, RUN.room]
	if not profile.gear.drops.has(drop_key):        # first defeat of this enemy: claim its drop and save before any screen
		var id = profile.roll_gear(1 if F.enemy.get("boss", false) else 0)
		profile.gear.drops[drop_key] = id if id != null else "gems"
		if id != null:
			var worn := profile.grant_gear(id)
			await view.loot_screen(id, worn, "%s dropped" % F.enemy.name)
		else:
			profile.set_gems(profile.gems + 60); await view.banner("Treasure", "Every item found · +60 💎", 600)
	if RUN.room >= ROOMS.size() - 1:
		end_screen(true, ""); return
	relic_screen()

## campfire heal + relic choice. Returns the options shown (pick one with pick_relic)
func relic_screen() -> Array:
	var pool: Array = D().RELICS.keys().filter(func(k): return not RUN.relics.has(k))
	var opts: Array = []
	while opts.size() < (4 if RUN.map else 3) and not pool.is_empty():
		opts.append(pool.pop_at(int(floor(rand() * pool.size()))))
	var heal_amt := ceili(RUN.maxHp * 0.4); var before: int = RUN.hp
	RUN.hp = mini(RUN.maxHp, RUN.hp + heal_amt)
	view.show_relic_pick(opts, RUN.hp - before)
	return opts

func pick_relic(k: String) -> void:
	RUN.relics.append(k)
	if k == "hide": RUN.maxHp += 10; RUN.hp = mini(RUN.maxHp, RUN.hp + 10)
	start_fight(RUN.room + 1)

func defeat(reason: String) -> void:
	F.over = true; view.sfx("lose")
	await view.banner("Board locked" if reason == "locked" else "Slain", "", 500)
	end_screen(false, reason)

func end_screen(won: bool, reason: String) -> void:
	view.show_end(won, reason)

func can_revive() -> bool: return RUN != null and not RUN.revived
func revive() -> void:
	RUN.revived = true; F.over = false; F.poison = false; F.burn = 0; F.snap = null
	RUN.hp = maxi(RUN.hp, ceili(RUN.maxHp / 2.0))
	if not any_move(F.grid):
		var lows: Array = []
		for i in F.grid.size():
			if F.grid[i] != null: lows.append({ "t": F.grid[i], "i": i })
		# stable sort by tier (JS sort is stable; Godot's sort_custom is not)
		var sorted: Array = []
		for o in lows:
			var p := sorted.size()
			while p > 0 and sorted[p - 1].t.l > o.t.l: p -= 1
			sorted.insert(p, o)
		for o in sorted.slice(0, 4): F.grid[o.i] = null
	view.hide_end()
	view.render_board({}); view.hud(); view.sfx("heal"); view.banner("Revived", "", 400)

## Smash: delete one tile, no swipe used (no countdown tick, no spawn)
func set_smash(on: bool) -> void:
	if on and (F == null or F.over or busy): return
	if on and not (F.smashes > 0) and not (profile.inv.smash > 0) and profile.gems < D().COST.smash:
		view.no_gems(); return
	smash_mode = on; view.set_smash_ui(on); view.hud()
	view.hint("🔨 [b]Tap a tile[/b] to smash it. No turn used." if on else ROOMS[RUN.room].tip)

func smash_at(i: int) -> void:
	var t = F.grid[i]
	if t == null or busy: return
	if not spend("smash", "smashes"):
		set_smash(false); return
	busy = true; RUN.stats.smashes = RUN.stats.get("smashes", 0) + 1
	if F.snap != null:   # a smash isn't a move: keep the last swipe undoable, minus the smashed tile and the charge spent
		var sn: Dictionary = F.snap
		for k in sn.F.grid.size():
			if sn.F.grid[k] != null and sn.F.grid[k].id == t.id: sn.F.grid[k] = null; break
		sn.F.smashes = F.smashes
	F.grid[i] = null; view.render_board({ "crumble": [t.id] })
	view.sfx("smash"); view.shake("board", 5, 160); view.float_at_cell(i, "smash!", "junk")
	set_smash(false)
	await clock.wait(200)
	busy = false   # a smash always leaves a gap, so the board can always move afterwards
	view.hud()

## healing: overflow past max HP becomes overheal (capped)
func heal(amount: int, at: Variant = null) -> void:
	var to_hp := mini(amount, RUN.maxHp - RUN.hp); var cap := Defs.jround(RUN.maxHp * D().OH_CAP)
	var to_oh := mini(amount - to_hp, cap - F.oh)
	RUN.hp += to_hp; F.oh += to_oh
	var parts: Array = []
	if to_hp: parts.append("+%d HP" % to_hp)
	if to_oh: parts.append("+%d ✚" % to_oh)
	var txt := " ".join(parts) if not parts.is_empty() else "full"
	if at != null: view.float_at_cell(at, txt, "oh" if to_oh and not to_hp else "heal")
	else: view.float_at_hero(txt, "heal")
	view.sfx("heal")
	if F.poison or F.burn > 0:
		F.poison = false; F.burn = 0; view.float_at_hero("cured!", "heal")

func shield(amount: int, at: int) -> void:   # Aegis merge: overheal only, no cure
	var cap := Defs.jround(RUN.maxHp * D().OH_CAP); var add := maxi(0, mini(amount, cap - F.oh))
	F.oh += add; view.float_at_cell(at, "+%d ✚" % add if add else "shield full", "oh"); view.sfx("block")

## item: drop two tier-2 tiles on adjacent empty cells
func adj_pair() -> Variant:
	var out: Array = []
	for i in N * N:
		if F.grid[i] == null and not WALL[i]:
			for j in neighbors(i):
				if j > i and F.grid[j] == null: out.append([i, j])
	return out if not out.is_empty() else null

func buy_pair(type: String) -> void:
	if F == null or F.over or busy: return
	var pairs = adj_pair()
	if pairs == null:
		view.hint("Needs [b]two empty cells side by side[/b]."); return
	if not spend("blades" if type == "sword" else "potions"): return
	if smash_mode: set_smash(false)
	F.snap = null
	var ab_: Array = pick(pairs)
	var ids := [nid(), nid()]
	F.grid[ab_[0]] = { "id": ids[0], "t": type, "l": 2 }; F.grid[ab_[1]] = { "id": ids[1], "t": type, "l": 2 }
	view.render_board({ "drop": ids })
	view.sfx("coin"); view.hud()

func mana_on() -> bool:
	return RUN.bag.any(func(k): return Defs.kind(k).t == "mana") and room_types().has("mana")

func quit_run() -> void:
	F = null; busy = false; queued = null; paused = false; smash_mode = false
