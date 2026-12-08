class_name UiKit
extends RefCounted
## Small factory for the flat UI look (theme, labels, buttons, cards).


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 34
	t.set_color(&"font_color", &"Label", Palette.TEXT)
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(22)
		box.content_margin_left = 36
		box.content_margin_right = 36
		box.content_margin_top = 18
		box.content_margin_bottom = 18
		box.bg_color = {
			&"normal": Palette.BUTTON, &"hover": Palette.BUTTON_HOVER, &"pressed": Palette.PLAYER.darkened(0.25),
			&"focus": Color(0, 0, 0, 0), &"disabled": Palette.BUTTON.darkened(0.4),
		}[state]
		if state == &"focus":
			box.draw_center = false
		t.set_stylebox(state, &"Button", box)
	t.set_color(&"font_color", &"Button", Palette.TEXT)
	t.set_color(&"font_hover_color", &"Button", Palette.TEXT)
	t.set_color(&"font_pressed_color", &"Button", Palette.BG_TOP)
	t.set_font_size(&"font_size", &"Button", 38)
	var card := StyleBoxFlat.new()
	card.bg_color = Palette.CARD
	card.set_corner_radius_all(32)
	card.set_content_margin_all(48)
	card.shadow_color = Color(0, 0, 0, 0.35)
	card.shadow_size = 24
	card.shadow_offset = Vector2(0, 10)
	t.set_stylebox(&"panel", &"PanelContainer", card)
	return t


static func label(text: String, size: int, color: Color = Palette.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func button(text: String, on_press: Callable, min_width: float = 380.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE  # keyboard is handled by game actions, not UI focus
	b.custom_minimum_size = Vector2(min_width, 96)
	b.pressed.connect(on_press)
	return b


## Centered card (PanelContainer) holding a vertical stack.
static func card(parent: Control) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center)
	var panel := PanelContainer.new()
	panel.resized.connect(func() -> void: panel.pivot_offset = panel.size * 0.5)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 22)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)
	return box


static func full_rect(node: Control, mouse_filter: Control.MouseFilter = Control.MOUSE_FILTER_IGNORE) -> Control:
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	node.mouse_filter = mouse_filter
	return node


## Fade + pop-in used by every screen transition.
static func pop_in(node: CanvasItem, target: Node) -> void:
	node.modulate.a = 0.0
	var tw := target.create_tween().set_parallel()
	tw.tween_property(node, ^"modulate:a", 1.0, 0.22)
	var panel := _first_panel(node)
	if panel:
		panel.scale = Vector2(0.88, 0.88)
		tw.tween_property(panel, ^"scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static func _first_panel(node: Node) -> Control:
	for c in node.get_children():
		if c is PanelContainer:
			return c
		var found := _first_panel(c)
		if found:
			return found
	return null
