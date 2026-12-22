class_name Plugins
## Finds optional mobile plugins at runtime. Plugin classes (BillingClient, RewardedAdLoader…) only exist when
## the plugin is installed, so services never name them directly: the project must run in the editor without them.

static func script_class(name: String) -> Script:
	for c in ProjectSettings.get_global_class_list():
		if c.class == name: return load(c.path)
	return null

static func autoload(name: String) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(name) if tree else null

static func singleton(name: String) -> Object:
	return Engine.get_singleton(name) if Engine.has_singleton(name) else null

static func is_android() -> bool: return OS.get_name() == "Android"
static func is_ios() -> bool: return OS.get_name() == "iOS"

## project setting under dungeon_swipe/, e.g. setting("ads/rewarded_android")
static func setting(key: String, default: Variant = "") -> Variant:
	return ProjectSettings.get_setting("dungeon_swipe/" + key, default)
