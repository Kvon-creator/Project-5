class_name FloatingText
extends RefCounted
## A small label that rises and fades, for combat/mechanic feedback that
## playtesters asked for by name (Nov 18: "what do the pickups do?"). Built
## the same way as ImpactFX - a plain node + Tween, added straight to the
## world so it moves with the camera like everything else at that position.


static func spawn(parent: Node, at: Vector2, text: String, colour: Color,
		font_size: int = 16, rise_px: float = 26.0, hold_seconds: float = 0.55) -> void:
	var label := Label.new()
	label.text = text
	label.z_index = 20
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_outline_color", Palette.INK)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	# Label's auto-size isn't known until after a layout pass, so this is an
	# estimate rather than a true centre - close enough for a value that's
	# about to rise and fade.
	label.global_position = at + Vector2(-6.0 * text.length(), -20.0)

	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - rise_px, hold_seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, hold_seconds * 0.5) \
			.set_delay(hold_seconds * 0.5)
	tween.chain().tween_callback(label.queue_free)
