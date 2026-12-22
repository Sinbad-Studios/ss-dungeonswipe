extends Node
## Rewarded video ads. Backend: Poing Studios AdMob plugin (addons/admob) on Android/iOS.
## Without the plugin: debug builds simulate a watched ad, release builds report ads as unavailable
## (the UI hides ad buttons). The reward is granted only from the plugin's "user earned reward" callback.
##   var ok: bool = await App.ads.show_rewarded("revive")

signal _finished(granted: bool)

## Google's public test units: replace via Project Settings > dungeon_swipe/ads/* before release
const TEST_ANDROID := "ca-app-pub-3940256099942544/5224354917"
const TEST_IOS := "ca-app-pub-3940256099942544/1712485313"

var backend := "none"           ## "admob" | "debug" | "none"
var _ad: Object = null          ## loaded RewardedAd
var _loading := false
var _showing := false
var _earned := false

func _ready() -> void:
	if Plugins.script_class("RewardedAdLoader") != null and (Plugins.is_android() or Plugins.is_ios()):
		backend = "admob"
		var mobile_ads: Object = Plugins.autoload("MobileAds")
		if mobile_ads == null: mobile_ads = Plugins.script_class("MobileAds")
		if mobile_ads and mobile_ads.has_method("initialize"): mobile_ads.initialize()
		_load()
	elif OS.is_debug_build():
		backend = "debug"

func is_available() -> bool:
	return backend == "debug" or (backend == "admob" and (_ad != null or not _loading))

func _unit_id() -> String:
	if Plugins.is_ios(): return Plugins.setting("ads/rewarded_ios", TEST_IOS)
	return Plugins.setting("ads/rewarded_android", TEST_ANDROID)

func _load() -> void:
	if _loading or _ad != null: return
	_loading = true
	var cb: Object = Plugins.script_class("RewardedAdLoadCallback").new()
	cb.on_ad_failed_to_load = func(err): _loading = false; push_warning("rewarded ad failed to load: %s" % err.message)
	cb.on_ad_loaded = func(ad): _loading = false; _ad = ad
	var req: Object = Plugins.script_class("AdRequest").new()
	Plugins.script_class("RewardedAdLoader").new().load(_unit_id(), req, cb)

## Shows a rewarded ad. Returns true only if the player earned the reward.
func show_rewarded(placement: String) -> bool:
	if _showing: return false
	match backend:
		"debug":
			_showing = true
			await get_tree().create_timer(0.6).timeout
			_showing = false
			print("[ads] debug reward for ", placement)
			return true
		"admob":
			if _ad == null:
				_load()
				return false
			_showing = true; _earned = false
			var fs_cls := Plugins.script_class("FullScreenContentCallback")
			if fs_cls and "full_screen_content_callback" in _ad:
				var fs: Object = fs_cls.new()
				fs.on_ad_dismissed_full_screen_content = func(): _finished.emit.call_deferred(_earned)
				fs.on_ad_failed_to_show_full_screen_content = func(_e): _finished.emit.call_deferred(false)
				_ad.full_screen_content_callback = fs
			var listener: Object = Plugins.script_class("OnUserEarnedRewardListener").new(func(_reward): _earned = true)
			_ad.show(listener)
			var granted: bool = await _finished
			_showing = false
			_ad = null
			_load()                      # preload the next one
			return granted
	return false
