extends Node
## Global entry point (autoload "App"): the saved profile and the platform services.

const SAVE_PATH := "user://save.json"

var profile: Profile
var audio: Node
var haptics: Node
var ads: Node
var billing: Node
var cloud: Node

func _enter_tree() -> void:
	profile = Profile.new(SAVE_PATH)

func _ready() -> void:
	audio = _add("Audio", preload("res://services/audio.gd"))
	haptics = _add("Haptics", preload("res://services/haptics.gd"))
	ads = _add("Ads", preload("res://services/ads.gd"))
	billing = _add("Billing", preload("res://services/billing.gd"))
	cloud = _add("Cloud", preload("res://services/cloud.gd"))
	billing.granted.connect(_on_iap_granted)

func _add(n: String, script: Script) -> Node:
	var node: Node = script.new()
	node.name = n
	add_child(node)
	return node

func _on_iap_granted(offer_id: String) -> void:
	if offer_id == "starter": profile.grant_starter()
	else: profile.grant_gem_pack(offer_id)

func _notification(what: int) -> void:
	# mobile apps are often killed from the background: push the save to the cloud when leaving
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if cloud: cloud.upload()

func sfx(name: String, a: Variant = null, b: Variant = null, c: Variant = null) -> void:
	if audio: audio.play(name, a, b, c)

func haptic(kind: String, scale := 1.0) -> void:
	if haptics: haptics.play(kind, scale)
