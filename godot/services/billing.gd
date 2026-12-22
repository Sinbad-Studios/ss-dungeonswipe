extends Node
## In-app purchases (consumable gem packs + one-time starter pack).
## Android: GodotGooglePlayBilling (BillingClient). iOS: godot-ios-plugins InAppStore.
## Rewards are granted through `granted` exactly once per transaction (tokens are remembered in the profile),
## then the purchase is consumed / finished, so a crash between payment and reward re-delivers it on next launch.
## Without a plugin: debug builds grant instantly (like the web prototype), release builds hide cash offers.

signal granted(product_id: String)          ## award the goods (App connects this to the profile)
signal products_updated
signal _purchase_done(product_id: String, ok: bool)

const PRODUCTS := { "g30": "gems_30", "g160": "gems_160", "g350": "gems_350", "g1900": "gems_1900", "g4000": "gems_4000", "starter": "starter_pack" }

var backend := "none"           ## "play" | "appstore" | "debug" | "none"
var prices := {}                ## store product id -> localized price string
var _client: Node = null        ## Android BillingClient
var _store: Object = null       ## iOS InAppStore singleton
var _pending_offer := ""

func _ready() -> void:
	if Plugins.is_android() and Plugins.script_class("BillingClient") != null:
		backend = "play"
		_client = Plugins.script_class("BillingClient").new()
		add_child(_client)
		_client.connected.connect(_on_play_connected)
		_client.query_product_details_response.connect(_on_play_details)
		_client.query_purchases_response.connect(_on_play_purchases)
		_client.on_purchase_updated.connect(_on_play_purchases)
		_client.consume_purchase_response.connect(func(_r): pass)
		_client.start_connection()
	elif Plugins.is_ios() and Plugins.singleton("InAppStore") != null:
		backend = "appstore"
		_store = Plugins.singleton("InAppStore")
		_store.set_auto_finish_transaction(false)
		_store.request_product_info({ "product_ids": PRODUCTS.values() })
		var t := Timer.new(); t.wait_time = 0.5; t.autostart = true; add_child(t)
		t.timeout.connect(_poll_appstore)
	elif OS.is_debug_build():
		backend = "debug"

func is_available() -> bool: return backend != "none"

## localized price if the store sent one, else the price from game data
func price_label(offer_id: String, fallback: String) -> String:
	return prices.get(PRODUCTS.get(offer_id, ""), fallback)

## Starts a purchase. Returns true when the store confirmed it (the reward arrives through `granted`).
func purchase(offer_id: String) -> bool:
	var pid: String = PRODUCTS.get(offer_id, "")
	if pid == "": return false
	match backend:
		"debug":
			granted.emit(offer_id)
			return true
		"play":
			var res: Dictionary = _client.purchase(pid)
			if int(res.get("response_code", -1)) != 0: return false
		"appstore":
			if _store.purchase({ "product_id": pid }) != OK: return false
		_:
			return false
	_pending_offer = offer_id
	while true:
		var r: Array = await _purchase_done          # [product_id, ok]
		if r[0] == pid:
			_pending_offer = ""
			return r[1]
	return false

func _offer_of(pid: String) -> String:
	for k in PRODUCTS:
		if PRODUCTS[k] == pid: return k
	return ""

## grant once per transaction id, remembering it in the save
func _grant_once(pid: String, token: String) -> void:
	var seen: Array = App.profile.meta.get("iap", [])
	if seen.has(token): return
	seen.append(token)
	App.profile.meta.iap = seen.slice(-100)
	var offer := _offer_of(pid)
	if offer != "": granted.emit(offer)
	App.profile.save()

# ---------------- Google Play ----------------
func _on_play_connected() -> void:
	_client.query_product_details(PackedStringArray(PRODUCTS.values()), 0)   # ProductType.INAPP
	_client.query_purchases(0)                                               # re-deliver anything paid but not consumed

func _on_play_details(res: Dictionary) -> void:
	if int(res.get("response_code", -1)) != 0: return
	for p in res.get("product_details", []):
		var otp = p.get("one_time_purchase_offer_details", {})
		if otp is Dictionary and otp.has("formatted_price"): prices[p.product_id] = otp.formatted_price
	products_updated.emit()

func _on_play_purchases(res: Dictionary) -> void:
	var code := int(res.get("response_code", -1))
	if code != 0:
		if _pending_offer != "": _purchase_done.emit(PRODUCTS[_pending_offer], false)
		return
	for p in res.get("purchases", []):
		if int(p.get("purchase_state", 0)) != 1: continue                     # PurchaseState.PURCHASED
		for pid in p.get("product_ids", []):
			_grant_once(pid, p.purchase_token)
			_purchase_done.emit(pid, true)
		_client.consume_purchase(p.purchase_token)                           # consumables (consuming also acknowledges)

# ---------------- App Store ----------------
func _poll_appstore() -> void:
	while _store.get_pending_event_count() > 0:
		var ev: Dictionary = _store.pop_pending_event()
		match ev.get("type", ""):
			"product_info":
				if ev.get("result") == "ok":
					var ids: Array = ev.get("ids", []); var lp: Array = ev.get("localized_prices", [])
					for i in mini(ids.size(), lp.size()): prices[ids[i]] = lp[i]
					products_updated.emit()
			"purchase":
				var pid: String = ev.get("product_id", "")
				if ev.get("result") == "ok":
					_grant_once(pid, str(ev.get("transaction_id", pid)))
					_store.finish_transaction(pid)
					_purchase_done.emit(pid, true)
				elif ev.get("result") in ["error", "unhandled"]:
					_purchase_done.emit(pid, false)
