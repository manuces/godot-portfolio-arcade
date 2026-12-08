extends CanvasLayer
## All screens (menu, HUD, pause, game over). Reacts to EventBus signals and
## sends requests back through it; it never touches the world or Main directly.

const BASE_MARGIN := 28.0

var _safe: MarginContainer
var _menu: Control
var _hud: Control
var _pause: Control
var _game_over: Control

var _menu_best: Label
var _sound_button: Button
var _hint: Label
var _score_label: Label
var _combo_label: Label
var _go_score: Label
var _go_best: Label
var _go_badge: Label
var _hint_tween: Tween


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := UiKit.full_rect(Control.new())
	root.theme = UiKit.make_theme()
	add_child(root)
	_safe = UiKit.full_rect(MarginContainer.new()) as MarginContainer
	root.add_child(_safe)
	var screens := UiKit.full_rect(Control.new())
	_safe.add_child(screens)

	_menu = _build_menu(screens)
	_hud = _build_hud(screens)
	_pause = _build_pause(screens)
	_game_over = _build_game_over(screens)

	get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()

	EventBus.state_changed.connect(_on_state_changed)
	EventBus.run_ended.connect(_on_run_ended)
	EventBus.score_changed.connect(_on_score_changed)
	EventBus.gem_collected.connect(func(_at: Vector2, _pts: int) -> void: _pop(_score_label, 1.25))
	EventBus.near_miss.connect(_on_near_miss)
	EventBus.best_score_changed.connect(func(best: int) -> void: _menu_best.text = "BEST  %d" % best)
	EventBus.sound_enabled_changed.connect(_set_sound_text)
	_menu_best.text = "BEST  %d" % SaveStore.best_score
	_set_sound_text(SaveStore.sound_enabled)


# --- Screens --------------------------------------------------------------------

func _build_menu(parent: Control) -> Control:
	var screen := UiKit.full_rect(Control.new())
	parent.add_child(screen)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_bottom = -300.0  # keep the lower third free for the hovering orb
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override(&"separation", 26)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(col)

	var title := HBoxContainer.new()
	title.alignment = BoxContainer.ALIGNMENT_CENTER
	title.add_theme_constant_override(&"separation", 0)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_child(UiKit.label("SWAP", 110))
	title.add_child(UiKit.label("LINE", 110, Palette.PLAYER))
	col.add_child(title)
	col.add_child(UiKit.label("switch lanes  -  dodge  -  collect", 30, Palette.MUTED))
	_add_spacer(col, 90)
	_menu_best = UiKit.label("", 40, Palette.GEM)
	col.add_child(_menu_best)
	col.add_child(_centered(UiKit.button("PLAY", func() -> void: EventBus.start_requested.emit(), 420)))
	_sound_button = UiKit.button("", func() -> void: EventBus.sound_toggle_requested.emit(), 420)
	_sound_button.add_theme_font_size_override(&"font_size", 30)
	col.add_child(_centered(_sound_button))
	_hint = UiKit.label("tap anywhere, Space or arrow keys", 28, Palette.MUTED)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.offset_bottom = -40.0
	screen.add_child(_hint)
	return screen


func _build_hud(parent: Control) -> Control:
	var screen := UiKit.full_rect(Control.new())
	parent.add_child(screen)
	_score_label = UiKit.label("0", 96)
	_score_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_score_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_score_label.position.y = 40
	_score_label.resized.connect(func() -> void: _score_label.pivot_offset = _score_label.size * 0.5)
	_score_label.add_theme_constant_override(&"outline_size", 12)
	_score_label.add_theme_color_override(&"font_outline_color", Palette.BG_TOP)
	screen.add_child(_score_label)

	_combo_label = UiKit.label("", 34, Palette.PLAYER)
	_combo_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_combo_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_combo_label.position.y = 160
	_combo_label.modulate.a = 0.0
	screen.add_child(_combo_label)

	var pause := UiKit.button("II", func() -> void: EventBus.pause_requested.emit(true), 104)
	pause.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause.offset_left = -104.0
	pause.offset_right = 0.0
	pause.offset_top = 0.0
	pause.offset_bottom = 96.0
	pause.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	screen.add_child(pause)
	return screen


func _build_pause(parent: Control) -> Control:
	var screen := _dimmed(parent)
	var box := UiKit.card(screen)
	box.add_child(UiKit.label("PAUSED", 64))
	box.add_child(UiKit.button("RESUME", func() -> void: EventBus.pause_requested.emit(false)))
	box.add_child(UiKit.button("RESTART", func() -> void: EventBus.start_requested.emit()))
	box.add_child(UiKit.button("MENU", func() -> void: EventBus.menu_requested.emit()))
	return screen


func _build_game_over(parent: Control) -> Control:
	var screen := _dimmed(parent)
	var box := UiKit.card(screen)
	box.add_child(UiKit.label("GAME OVER", 60, Palette.OBSTACLE))
	_go_score = UiKit.label("0", 120)
	box.add_child(_go_score)
	_go_badge = UiKit.label("NEW BEST!", 40, Palette.GEM)
	_go_badge.resized.connect(func() -> void: _go_badge.pivot_offset = _go_badge.size * 0.5)
	box.add_child(_go_badge)
	_go_best = UiKit.label("", 34, Palette.MUTED)
	box.add_child(_go_best)
	_add_spacer(box, 10)
	box.add_child(UiKit.button("PLAY AGAIN", func() -> void: EventBus.start_requested.emit()))
	box.add_child(UiKit.button("MENU", func() -> void: EventBus.menu_requested.emit()))
	return screen


# --- Reactions ------------------------------------------------------------------

func _on_state_changed(state: int) -> void:
	match state:
		GameFlow.State.MENU:
			_show_only(_menu)
			_start_hint_pulse()
		GameFlow.State.PLAYING:
			_score_label.text = "0"
			_combo_label.modulate.a = 0.0
			_show_only(_hud)
		GameFlow.State.PAUSED:
			_show_only(_pause, [_hud])
		GameFlow.State.GAME_OVER:
			pass  # wait for run_ended so the crash can be seen first


func _on_run_ended(score: int, best: int, is_new_best: bool) -> void:
	_go_best.text = "BEST  %d" % best
	_go_badge.visible = is_new_best
	_show_only(_game_over)
	# Count the score up for a bit of drama.
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: _go_score.text = str(int(v)), 0.0, float(score), 0.6) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if is_new_best:
		tw.tween_callback(func() -> void: _pop(_go_badge, 1.4))


func _on_score_changed(score: int) -> void:
	_score_label.text = str(score)


func _on_near_miss(_at: Vector2, combo: int, points: int) -> void:
	_combo_label.text = "NEAR MISS x%d  +%d" % [combo, points]
	_combo_label.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(0.8)
	tw.tween_property(_combo_label, ^"modulate:a", 0.0, 0.4)
	_pop(_score_label, 1.15)


func _set_sound_text(enabled: bool) -> void:
	_sound_button.text = "SOUND: ON" if enabled else "SOUND: OFF"


# --- Helpers --------------------------------------------------------------------

func _show_only(screen: Control, keep: Array[Control] = []) -> void:
	for s: Control in [_menu, _hud, _pause, _game_over]:
		if s != screen and not keep.has(s):
			s.visible = false
	if not screen.visible:
		screen.visible = true
		UiKit.pop_in(screen, self)


func _pop(node: Control, amount: float) -> void:
	var tw := create_tween()
	node.scale = Vector2.ONE * amount
	tw.tween_property(node, ^"scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _start_hint_pulse() -> void:
	if _hint_tween:
		_hint_tween.kill()
	_hint_tween = create_tween().set_loops()
	_hint_tween.tween_property(_hint, ^"modulate:a", 0.35, 0.8)
	_hint_tween.tween_property(_hint, ^"modulate:a", 1.0, 0.8)


func _dimmed(parent: Control) -> Control:
	var screen := UiKit.full_rect(Control.new())
	parent.add_child(screen)
	var dim := ColorRect.new()
	dim.color = Color(Palette.BG_TOP, 0.6)
	UiKit.full_rect(dim, Control.MOUSE_FILTER_STOP)  # overlays swallow taps
	screen.add_child(dim)
	screen.visible = false
	return screen


func _centered(node: Control) -> Control:
	var c := CenterContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(node)
	return c


func _add_spacer(parent: Control, height: float) -> void:
	var s := Control.new()
	s.custom_minimum_size.y = height
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(s)


## Keeps the UI inside notches / rounded corners on phones.
func _apply_safe_area() -> void:
	var insets := [BASE_MARGIN, BASE_MARGIN, BASE_MARGIN, BASE_MARGIN]  # left, top, right, bottom
	if OS.has_feature("mobile") and not OS.has_feature("web"):
		var win := DisplayServer.window_get_size()
		var safe := DisplayServer.get_display_safe_area()
		var view := get_viewport().get_visible_rect().size
		if win.x > 0 and win.y > 0:
			var k := view / Vector2(win)
			insets[0] += safe.position.x * k.x
			insets[1] += safe.position.y * k.y
			insets[2] += maxf(0.0, win.x - safe.end.x) * k.x
			insets[3] += maxf(0.0, win.y - safe.end.y) * k.y
	for i in 4:
		_safe.add_theme_constant_override([&"margin_left", &"margin_top", &"margin_right", &"margin_bottom"][i], int(insets[i]))
