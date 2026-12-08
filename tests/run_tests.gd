extends SceneTree
## Headless test runner:
##   godot --headless --path . -s tests/run_tests.gd
## Exit code 0 = all passed. Engine/script errors raised during the run count as failures.

const SAVE_PATH := "user://test_save.cfg"
const FIXED_DT := 1.0 / 60.0


## Counts engine and script errors (Godot 4.5+ Logger API).
class ErrorCounter extends Logger:
	var errors: PackedStringArray = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		errors.append("%s (%s:%d %s)" % [rationale if rationale else code, file, line, function])

	func _log_message(_message: String, _error: bool) -> void:
		pass


var _checks := 0
var _failures: PackedStringArray = []
var _started := false
var _logger := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_logger)


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run_all()  # autoloads are ready on the first frame
	return false


func _run_all() -> void:
	var tests: Array[Callable] = [
		test_difficulty_curve, test_scoring, test_save_load_best, test_simulated_60s_run,
		test_crash_flow_saves_best, test_lifecycle_pause_and_back,
	]
	for t in tests:
		var before := _failures.size()
		var errors_before := _logger.errors.size()
		await t.call()
		for i in range(errors_before, _logger.errors.size()):
			_fail("engine error: " + _logger.errors[i])
		print("%s %s" % ["PASS" if _failures.size() == before else "FAIL", t.get_method()])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	print("\n%d checks, %d failures" % [_checks, _failures.size()])
	for f in _failures:
		print("  - " + f)
	OS.remove_logger(_logger)
	quit(0 if _failures.is_empty() else 1)


# --- Tests ----------------------------------------------------------------------

func test_difficulty_curve() -> void:
	var curve := load("res://data/default_difficulty.tres") as DifficultyCurve
	_check(curve != null, "default_difficulty.tres loads as DifficultyCurve")
	_near(curve.speed_at(0.0), curve.start_speed, "speed starts at start_speed")
	_near(curve.speed_at(curve.ramp_seconds), curve.max_speed, "speed reaches max at ramp end")
	_near(curve.speed_at(curve.ramp_seconds * 5.0), curve.max_speed, "speed clamps after ramp")
	_near(curve.spawn_interval_at(0.0), curve.start_spawn_interval, "interval starts at start value")
	_near(curve.spawn_interval_at(1e6), curve.min_spawn_interval, "interval clamps at min")
	var monotonic := true
	for i in range(1, 200):
		var t := i * 0.75
		if curve.speed_at(t) < curve.speed_at(t - 0.75) or curve.spawn_interval_at(t) > curve.spawn_interval_at(t - 0.75):
			monotonic = false
	_check(monotonic, "speed never drops and spawn interval never grows")
	# Fairness: at max difficulty the gap between blocks must leave time to switch lanes.
	var gap_px := curve.max_speed * curve.min_spawn_interval - 58.0 - 60.0
	_check(gap_px / curve.max_speed > 0.2, "worst-case gap leaves > 0.2 s to react")


func test_scoring() -> void:
	var s := ScoreKeeper.new()
	_eq(s.score, 0, "starts at zero")
	s.add_distance(1000.0)
	_eq(s.score, 10, "1 point per 100 px")
	s.add_distance(-500.0)
	_eq(s.score, 10, "negative distance ignored")
	_eq(s.add_gem(), ScoreKeeper.GEM_POINTS, "gem returns its points")
	_eq(s.score, 10 + ScoreKeeper.GEM_POINTS, "gem adds bonus")
	var before := s.score
	_eq(s.add_near_miss(), ScoreKeeper.NEAR_MISS_POINTS, "first near miss = base points")
	_eq(s.add_near_miss(), ScoreKeeper.NEAR_MISS_POINTS * 2, "chained near miss doubles")
	_eq(s.score, before + ScoreKeeper.NEAR_MISS_POINTS * 3, "near misses add up")
	s.tick(ScoreKeeper.COMBO_WINDOW + 0.1)
	_eq(s.combo, 0, "combo expires after its window")
	for i in 20:
		s.add_near_miss()
	_eq(s.combo, ScoreKeeper.MAX_COMBO, "combo is capped")
	s.reset()
	_eq(s.score, 0, "reset clears score")


func test_save_load_best() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var store := _new_store()
	_eq(store.best_score, 0, "missing file -> best 0")
	_check(store.submit_score(120), "120 is a new best")
	_check(not store.submit_score(80), "80 is not a new best")
	_check(not store.submit_score(120), "equal score is not a new best")
	store.set_sound_enabled(false)
	var reloaded := _new_store()
	_eq(reloaded.best_score, 120, "best score persists")
	_check(not reloaded.sound_enabled, "sound setting persists")
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	f.store_string("this is [not a valid config")
	f.close()
	var corrupt := _new_store()
	_eq(corrupt.best_score, 0, "corrupt file falls back to 0")
	for n: Node in [store, reloaded, corrupt]:
		n.free()


func test_simulated_60s_run() -> void:
	var main := await _spawn_main()
	var world: Node2D = main.world
	world.manual_stepping = true
	world.autopilot_enabled = true
	main.start_run()
	world.start_run(1234)  # deterministic seed
	var start_speed: float = world.current_speed
	var gems_seen := [0]  # lambdas capture locals by value, so count in an array
	var cb := func(_at: Vector2, _p: int) -> void: gems_seen[0] += 1
	root.get_node("EventBus").gem_collected.connect(cb)
	for i in 60 * 60:
		world.step(FIXED_DT)
		if not world.running:
			break
	root.get_node("EventBus").gem_collected.disconnect(cb)
	_check(world.running, "autopilot survives 60 s (run is fair)")
	_check(world.elapsed >= 59.99, "simulated 60 s (got %.2f)" % world.elapsed)
	_check(world.scorer.score > 300, "score grows with distance (got %d)" % world.scorer.score)
	_check(gems_seen[0] > 0, "gems collected (%d)" % gems_seen[0])
	_check(world.current_speed > start_speed, "speed ramps up")
	_check(world.obstacles.size() < 12, "off-screen obstacles are recycled (%d alive)" % world.obstacles.size())
	await create_timer(1.2).timeout  # real frames so tweens/particles can finish
	_eq(world.get_child_count(), 0, "floating texts and particles free themselves")
	await _despawn(main)


func test_crash_flow_saves_best() -> void:
	var main := await _spawn_main()
	var world: Node2D = main.world
	world.manual_stepping = true
	main.start_run()
	world.start_run(7)
	for i in 600:
		world.step(FIXED_DT)  # player never moves: first block in lane 0 hits
		if not world.running:
			break
	_check(not world.running, "standing still eventually crashes")
	_eq(main.state, GameFlow.State.GAME_OVER, "state is GAME_OVER after crash")
	var ended := [false]
	root.get_node("EventBus").run_ended.connect(func(_s: int, _b: int, _n: bool) -> void: ended[0] = true, CONNECT_ONE_SHOT)
	_check(root.get_node("SaveStore").best_score == world.scorer.score, "crash score saved as best")
	await create_timer(1.5).timeout  # real frames: game-over delay + particles finish
	_check(ended[0], "run_ended emitted after the delay")
	var particles := world.find_children("*", "CPUParticles2D", false, false)
	_eq(particles.size(), 0, "crash particles freed themselves")
	await _despawn(main)


func test_lifecycle_pause_and_back() -> void:
	var main := await _spawn_main()
	main.start_run()
	main._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_eq(main.state, GameFlow.State.PAUSED, "app backgrounded -> paused")
	_check(paused, "scene tree paused")
	main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_eq(main.state, GameFlow.State.MENU, "back while paused -> menu")
	_check(not paused, "tree unpaused at menu")
	main.start_run()
	main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_eq(main.state, GameFlow.State.PAUSED, "back while playing -> pause")
	paused = false
	await _despawn(main)


# --- Helpers --------------------------------------------------------------------

func _new_store() -> Node:
	var store: Node = load("res://autoload/save_store.gd").new()
	store.path = SAVE_PATH
	store.load_data()
	return store


func _spawn_main() -> Node:
	var save := root.get_node("SaveStore")
	save.path = SAVE_PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	save.load_data()
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	return main


func _despawn(main: Node) -> void:
	paused = false
	main.queue_free()
	await process_frame


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fail(what)


func _eq(got: Variant, want: Variant, what: String) -> void:
	_check(got == want, "%s (got %s, want %s)" % [what, got, want])


func _near(got: float, want: float, what: String) -> void:
	_check(absf(got - want) < 0.001, "%s (got %s, want %s)" % [what, got, want])


func _fail(what: String) -> void:
	_failures.append(what)
	printerr("  FAIL: " + what)
