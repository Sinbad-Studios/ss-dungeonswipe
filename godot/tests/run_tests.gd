extends SceneTree
## Parity tests: replays golden vectors recorded from the web build (tools/golden.mjs) through the Godot core.
##   godot --headless --path godot -s res://tests/run_tests.gd
## Exit code 0 = all pass.

var fails := 0
var passes := 0

func _init() -> void:
	if not (load("res://core/game.gd") as GDScript).can_instantiate():
		printerr("FAIL core/game.gd does not compile"); quit(1); return
	test_rng()
	test_moves()
	test_runs()
	test_profile()
	print("\n%s  %d passed, %d failed" % ["OK" if fails == 0 else "FAILED", passes, fails])
	quit(1 if fails else 0)

func golden(name: String) -> Variant:
	return Defs.norm(JSON.parse_string(FileAccess.get_file_as_string("res://tests/golden/%s.json" % name)))

func check(ok: bool, what: String) -> bool:
	if ok: passes += 1
	else:
		fails += 1
		if fails <= 40: printerr("FAIL ", what)
	return ok

static func same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float): return absf(float(a) - float(b)) < 1e-9
	if a is Array and b is Array:
		if a.size() != b.size(): return false
		for i in a.size():
			if not same(a[i], b[i]): return false
		return true
	if a is Dictionary and b is Dictionary:
		for k in b:
			if not same(a.get(k), b[k]): return false
		return true
	return a == b

func test_rng() -> void:
	for v in golden("rng"):
		check(Rng.hash_seed(v.seed) == v.hash, "hashSeed(%s) = %d, want %d" % [v.seed, Rng.hash_seed(v.seed), v.hash])
		var st: int = v.hash
		var seq: Array = []
		for i in v.seq.size():
			var r := Rng.next(st); st = r[0]; seq.append(r[1])
		check(same(seq, v.seq), "rand sequence for %s" % v.seed)

func test_moves() -> void:
	var g := Game.new(Profile.new(), Clock.new(true))
	var k := 0
	for v in golden("moves"):
		g.N = v.n; g.WALL = v.walls; g.next_id = 1000
		var res := g.compute_move(v.grid, v.dir)
		var ok: bool = same(res.moved, v.res.moved) and res.moves.size() == v.res.moves.size() and same(res.moves, v.res.moves)
		for i in res.grid.size():
			var a = res.grid[i]; var b = v.res.grid[i]
			if (a == null) != (b == null) or (a != null and not (a.t == b.t and a.l == b.l and a.id == b.id and bool(a.get("d", 0)) == bool(b.get("d", 0)))):
				ok = false
		check(ok, "computeMove case %d (n=%d %s)" % [k, v.n, v.dir])
		k += 1

func snap(g: Game) -> Dictionary:
	var F: Dictionary = g.F; var R: Dictionary = g.RUN; var e: Dictionary = F.enemy
	return {
		"grid": F.grid.map(func(t): return null if t == null else [t.t, t.l, 1 if t.get("d") else 0]),
		"hp": R.hp, "maxHp": R.maxHp, "oh": F.oh, "poison": F.poison, "burn": F.burn, "combo": F.combo, "mana": F.mana,
		"thorns": F.get("thorns", 0), "stone": null if F.get("stone") == null else [F.stone.amt, F.stone.left], "cleanse": F.get("cleanse", 0),
		"e": { "hp": e.hp, "cd": e.cd, "atk": e.atk, "ward": e.get("ward", 0), "burnT": e.get("burnT", 0), "burnDmg": e.get("burnDmg", 0), "venom": e.get("venom", 0), "chill": e.get("chill", 0) },
		"next": [F.next.t, F.next.l], "rng": R.rng, "over": F.over, "swipes": F.swipes, "undos": F.undos, "smashes": F.smashes, "snap": F.snap != null,
		"stats": { "swipes": R.stats.swipes, "maxCombo": R.stats.maxCombo, "biggest": R.stats.biggest, "dmg": R.stats.dmg },
	}

func diff(a: Dictionary, b: Dictionary, path := "") -> String:
	for k in b:
		var x = a.get(k); var y = b[k]
		if x is Dictionary and y is Dictionary:
			var d := diff(x, y, path + k + ".")
			if d != "": return d
		elif not same(x, y): return "%s%s: godot %s, web %s" % [path, k, str(x), str(y)]
	return ""

func test_runs() -> void:
	var runs: Array = golden("runs")
	var fights_ok := 0
	for cfg in runs:
		var p := Profile.new()
		p.gems = 99999
		for w in Defs.worlds().size():
			for r in Defs.worlds()[w].rooms.size(): p.gear.drops["%d-%d" % [w, r]] = "gems"
		p.bag = cfg.bag.duplicate()
		if cfg.get("upg"): p.upg.merge(cfg.upg, true)
		if cfg.get("gear"):
			var gl: Array = cfg.gear
			p.gear.owned = gl.duplicate()
			p.gear.equip = { "rings": [gl[0] if gl.size() > 0 else null, gl[1] if gl.size() > 1 else null], "armor": gl[2] if gl.size() > 2 else null }
		var clock := Clock.new(true)
		var g := Game.new(p, clock)
		g.start_run(cfg.seed, cfg.world); clock.settle()
		g.RUN.relics = cfg.get("relics", []).duplicate()
		g.start_fight(cfg.room); clock.settle()
		var harmless: bool = Defs.worlds()[cfg.world].rooms[cfg.room].enemy.cd == null
		var ok := true
		for si in cfg.steps.size():
			var st: Dictionary = cfg.steps[si]
			var act: String = st.act
			match act:
				"start": pass
				"bolt": g.cast_bolt()
				"undo": g.undo()
				"blades": g.buy_pair("sword")
				"potions": g.buy_pair("potion")
				_:
					if act.begins_with("smash:"):
						g.smash_mode = true; g.smash_at(int(act.substr(6)))
					else: g.do_swipe(act)
			clock.settle()
			var want: Dictionary = st.s.duplicate(true)
			var got := snap(g)
			if harmless:    # web bug: undo's JSON round-trip turns a harmless enemy's Infinity countdown into null; the port keeps Infinity
				want.e.erase("cd")
			var d := diff(got, want)
			if d != "":
				ok = false
				check(false, "fight %s (world %d room %d) step %d '%s': %s" % [cfg.seed, cfg.world, cfg.room, si, act, d])
				break
		if ok: fights_ok += 1; passes += 1
	print("fights matching the web build: %d / %d" % [fights_ok, runs.size()])

func test_profile() -> void:
	var path := "user://test_save.json"
	var p := Profile.new(path)
	p.reset(); p.gems = 777; p.bag = ["sword1", "sword1"]; p.inv.smash = 3; p.gear.drops["0-1"] = "emberRing"; p.save()
	var q := Profile.new(path)
	check(q.gems == 777 and q.bag.size() == 2 and q.inv.smash == 3 and q.gear.drops.get("0-1") == "emberRing", "profile save/load round trip")
	check(q.buy_item("smash3") and q.inv.smash == 6 and q.gems == 717, "buy item")
	check(not q.bag_valid(), "bag of 2 is not valid")
	q.bag_fill(); check(q.bag_valid() and q.bag.size() == 10, "bag fill")
	var id = q.buy_chest("common")
	check(id != null and q.gear.owned.has(id) and q.gems == 417, "chest grants unowned gear")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
