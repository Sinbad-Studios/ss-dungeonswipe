class_name Clock
extends RefCounted
## Time source for the game flow. `await clock.wait(ms)` mirrors the web build's `await wait(ms)`.
## Real mode uses scene-tree timers. Virtual mode (tests) queues waits and `settle()` fires them in
## time order instantly, so concurrent hits interleave exactly as they do in the browser.

class Waiter extends RefCounted:
	signal done
	var at: float
	var seq: int

var virtual := false
var now := 0.0
var _seq := 0
var _queue: Array[Waiter] = []
var _tree: SceneTree

func _init(is_virtual := false) -> void:
	virtual = is_virtual
	if not virtual: _tree = Engine.get_main_loop() as SceneTree

func wait(ms: float) -> Signal:
	if not virtual:
		return _tree.create_timer(maxf(ms, 0.0) / 1000.0, false).timeout
	var w := Waiter.new()
	w.at = now + maxf(ms, 0.0); w.seq = _seq; _seq += 1
	_queue.append(w)
	return w.done

## run until no waits are pending (virtual mode only)
func settle() -> void:
	var guard := 0
	while not _queue.is_empty():
		guard += 1
		assert(guard < 100000, "Clock.settle: runaway timers")
		var best := 0
		for i in range(1, _queue.size()):
			var a := _queue[i]; var b := _queue[best]
			if a.at < b.at or (a.at == b.at and a.seq < b.seq): best = i
		var w := _queue[best]
		_queue.remove_at(best)
		now = w.at
		w.done.emit()
