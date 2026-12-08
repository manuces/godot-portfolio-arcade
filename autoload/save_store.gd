extends Node
## Persists best score and settings in a ConfigFile under user://.
## Tests create their own instance with a different `path`.

const DEFAULT_PATH := "user://swapline_save.cfg"

var path: String = DEFAULT_PATH
var best_score: int = 0
var sound_enabled: bool = true


func _ready() -> void:
	load_data()


func load_data() -> void:
	best_score = 0
	sound_enabled = true
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	best_score = maxi(0, int(cfg.get_value("score", "best", 0)))
	sound_enabled = bool(cfg.get_value("settings", "sound", true))


func save_data() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("score", "best", best_score)
	cfg.set_value("settings", "sound", sound_enabled)
	return cfg.save(path)


## Returns true when `score` is a new best (and persists it).
func submit_score(score: int) -> bool:
	if score <= best_score:
		return false
	best_score = score
	save_data()
	_emit("best_score_changed", best_score)
	return true


func set_sound_enabled(enabled: bool) -> void:
	sound_enabled = enabled
	save_data()
	_emit("sound_enabled_changed", enabled)


# Standalone instances (tests) may live outside the tree, where the bus is unreachable.
func _emit(signal_name: StringName, value: Variant) -> void:
	if not is_inside_tree():
		return
	var bus := get_node_or_null(^"/root/EventBus")
	if bus != null:
		bus.emit_signal(signal_name, value)
