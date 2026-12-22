class_name NullView
extends RefCounted
## The interface Game calls to show what happens. This one shows nothing: used by tests and headless sims.
## The Battle scene implements the same methods with animation, sound and haptics. Methods the game awaits
## (fly, banner, monster_die, loot_screen) are coroutines there and return at once here.

func fight_started(_r: int) -> void: pass
func hud() -> void: pass
func hint(_text: String) -> void: pass
func render_board(_o := {}) -> void: pass
func slide(_moves: Array) -> void: pass
func bump(_dir: String) -> void: pass
func sink(_at: int, _tile: Dictionary, _spent: bool, _target: String) -> void: pass
func fly(_from: Dictionary, _tile: Dictionary, _dur := 175.0, _to := "") -> void: pass
func hit_blocked() -> void: pass
func hit_dodged() -> void: pass
func hit_freeze(_h: Dictionary, _on: bool) -> void: pass
func hit_landed(_h: Dictionary, _warded: int) -> void: pass
func dmg_number(_text: String, _cls: String, _size: float, _mult := 0.0) -> void: pass
func float_at_cell(_i: int, _text: String, _cls: String) -> void: pass
func float_at_hero(_text: String, _cls: String, _dx := 0.0) -> void: pass
func show_combo(_c: int) -> void: pass
func banner(_text: String, _sub := "", _hold := 700.0) -> void: pass
func red_flash(_strength := 1.0) -> void: pass
func shake(_target: String, _mag: float, _dur := 260.0) -> void: pass
func sparks_at(_anchor: Dictionary, _n: int, _color: String, _spread := 90.0) -> void: pass
func enemy_attack_anim() -> void: pass
func curse_anim(_on: bool) -> void: pass
func mount_monster() -> void: pass
func monster_die() -> void: pass
func pulse_relic(_k: String) -> void: pass
func sfx(_name: String, _a: Variant = null, _b: Variant = null, _c: Variant = null) -> void: pass
func loot_screen(_id: String, _worn: bool, _from: String) -> void: pass
func show_relic_pick(_opts: Array, _healed: int) -> void: pass
func show_end(_won: bool, _reason: String) -> void: pass
func hide_end() -> void: pass
func set_smash_ui(_on: bool) -> void: pass
func no_gems() -> void: pass
func gem_float(_n: int) -> void: pass
func show_title() -> void: pass
