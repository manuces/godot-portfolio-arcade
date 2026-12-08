extends Node
## Owns the game-flow state machine: MENU -> PLAYING <-> PAUSED -> GAME_OVER.
## Handles app lifecycle (background pause, Android back) and keyboard shortcuts.

const World := preload("res://game/world.gd")
const UiRoot := preload("res://ui/ui_root.gd")
## Delay between the crash and the game-over card, so the explosion reads.
const GAME_OVER_DELAY := 0.8

var state: GameFlow.State = GameFlow.State.MENU
var world: World
var autoplay := false
var _game_over_pending := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# `-- --autoplay` runs the bot (used to record the README GIF) with a throwaway save.
	autoplay = "--autoplay" in OS.get_cmdline_user_args()
	if autoplay:
		SaveStore.path = "user://autoplay_save.cfg"
		SaveStore.best_score = 0
	world = World.new()
	world.name = "World"
	add_child(world)
	var ui := UiRoot.new()
	ui.name = "UI"
	add_child(ui)

	EventBus.start_requested.connect(start_run)
	EventBus.pause_requested.connect(set_paused)
	EventBus.menu_requested.connect(go_to_menu)
	EventBus.sound_toggle_requested.connect(func() -> void: SaveStore.set_sound_enabled(not SaveStore.sound_enabled))
	EventBus.player_crashed.connect(_on_player_crashed)

	_set_state(GameFlow.State.MENU)
	if autoplay:
		world.autopilot_enabled = true
		world.autopilot_crash_after = 9.0
		get_tree().create_timer(1.5).timeout.connect(start_run)


func start_run() -> void:
	get_tree().paused = false
	_set_state(GameFlow.State.PLAYING)
	EventBus.run_started.emit()


func set_paused(paused: bool) -> void:
	if paused and state == GameFlow.State.PLAYING:
		get_tree().paused = true
		_set_state(GameFlow.State.PAUSED)
	elif not paused and state == GameFlow.State.PAUSED:
		get_tree().paused = false
		_set_state(GameFlow.State.PLAYING)


func go_to_menu() -> void:
	get_tree().paused = false
	_set_state(GameFlow.State.MENU)


func handle_back() -> void:
	match state:
		GameFlow.State.PLAYING:
			set_paused(true)
		GameFlow.State.PAUSED, GameFlow.State.GAME_OVER:
			go_to_menu()
		GameFlow.State.MENU:
			if not OS.has_feature("web"):
				get_tree().quit()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if state == GameFlow.State.PLAYING and not autoplay:
				set_paused(true)
		NOTIFICATION_WM_GO_BACK_REQUEST:
			handle_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		if state == GameFlow.State.PLAYING:
			set_paused(true)
		elif state == GameFlow.State.PAUSED:
			set_paused(false)
	elif state == GameFlow.State.MENU and event is InputEventMouseButton and event.pressed 			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		start_run()  # tap anywhere on the title screen
	elif event.is_action_pressed(&"confirm"):
		match state:
			GameFlow.State.MENU, GameFlow.State.GAME_OVER:
				if not _game_over_pending:
					start_run()
			GameFlow.State.PAUSED:
				set_paused(false)
	else:
		return
	get_viewport().set_input_as_handled()


func _on_player_crashed(_at: Vector2, final_score: int) -> void:
	_set_state(GameFlow.State.GAME_OVER)
	var is_new_best := SaveStore.submit_score(final_score)
	_game_over_pending = true
	await get_tree().create_timer(GAME_OVER_DELAY).timeout
	_game_over_pending = false
	if state == GameFlow.State.GAME_OVER:
		EventBus.run_ended.emit(final_score, SaveStore.best_score, is_new_best)


func _set_state(new_state: GameFlow.State) -> void:
	state = new_state
	EventBus.state_changed.emit(state)
