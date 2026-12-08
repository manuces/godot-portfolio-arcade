extends Node2D
## Short-lived floating score text; frees itself when its tween ends.

var text: String = ""
var color: Color = Palette.TEXT
var font_size: int = 34


func _ready() -> void:
	var tw := create_tween().set_parallel()
	tw.tween_property(self, ^"position:y", position.y - 90.0, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, ^"modulate:a", 0.0, 0.7).set_delay(0.25)
	scale = Vector2(0.6, 0.6)
	tw.tween_property(self, ^"scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(queue_free)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string_outline(font, Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Palette.BG_TOP)
	draw_string(font, Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
