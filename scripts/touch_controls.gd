extends Node2D

const Art = preload("res://scripts/pixel_art.gd")
const ARROW_SIZE := Vector2(68, 62)
const JUMP_SIZE := Vector2(94, 78)
const MENU_SIZE := Vector2(92, 52)
var controls: Array[Dictionary] = []
var font: Font

func add_control(action: StringName, label: String, size: Vector2, direction: Vector2 = Vector2.ZERO) -> TouchScreenButton:
	var button := TouchScreenButton.new()
	var area := RectangleShape2D.new()
	area.size = size
	button.shape = area
	button.shape_visible = false
	button.shape_centered = false
	button.action = action
	button.pressed.connect(queue_redraw)
	button.released.connect(queue_redraw)
	add_child(button)
	controls.append({"button": button, "label": label, "size": size, "direction": direction})
	return button

func arrange(viewport: Rect2) -> void:
	var safe := viewport
	var physical := DisplayServer.get_display_safe_area()
	if physical.has_area():
		var mapped := get_viewport().get_final_transform().affine_inverse() * Rect2(physical)
		var intersection := viewport.intersection(mapped)
		if intersection.has_area():
			safe = intersection
	var left := safe.position.x
	var right := safe.end.x
	var low := safe.end.y - 68
	var top := safe.position.y + 40
	var points := [
		Vector2(left + 62, low), Vector2(left + 140, low),
		Vector2(left + 62, low - 72), Vector2(left + 140, low - 72),
		Vector2(right - 74, low), Vector2(right - 160, top), Vector2(right - 58, top),
	]
	for index in controls.size():
		controls[index].button.position = points[index]
	queue_redraw()

func _draw() -> void:
	for control in controls:
		var button: TouchScreenButton = control.button
		var size: Vector2 = control.size
		var rectangle := Rect2(button.position - size / 2, size)
		var pressed := button.is_pressed()
		draw_rect(rectangle, Art.BRASS if pressed else Color(Art.INK, 0.82))
		draw_rect(rectangle, Art.BRASS, false, 2)
		var color := Art.INK if pressed else Art.CREAM
		var direction: Vector2 = control.direction
		if direction != Vector2.ZERO:
			var side := direction.orthogonal()
			var center := button.position
			draw_colored_polygon(PackedVector2Array([
				center + direction * 12,
				center - direction * 9 + side * 10,
				center - direction * 9 - side * 10,
			]), color)
		else:
			var label: String = control.label
			var dimensions := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
			var baseline := font.get_ascent(18) - dimensions.y / 2
			draw_string(font, button.position + Vector2(-dimensions.x / 2, baseline), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color)
