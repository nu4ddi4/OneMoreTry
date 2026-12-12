extends Node2D

const Art = preload("res://scripts/pixel_art.gd")
const ARROW_SIZE := Vector2(68, 62)
const JUMP_SIZE := Vector2(94, 78)
const MENU_SIZE := Vector2(92, 52)
const SCALES := [0.85, 1.0, 1.15]
const OPACITIES := [0.35, 0.55, 0.8]
var size_index := 1
var opacity_index := 1
var vibration := true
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
	# Only direction buttons may be activated by sliding across their edges.
	button.passby_press = direction != Vector2.ZERO
	if not button.passby_press:
		button.pressed.connect(pulse)
	button.pressed.connect(queue_redraw)
	button.released.connect(queue_redraw)
	add_child(button)
	controls.append({"button": button, "label": label, "size": size, "direction": direction})
	return button

func pulse(duration: int = 12) -> void:
	if vibration and OS.get_name() == "Android":
		Input.vibrate_handheld(duration)

func safe_rect(viewport: Rect2) -> Rect2:
	var safe := viewport
	var physical := DisplayServer.get_display_safe_area()
	if physical.has_area():
		var mapped := get_viewport().get_final_transform().affine_inverse() * Rect2(physical)
		var intersection := viewport.intersection(mapped)
		if intersection.has_area():
			safe = intersection
	return safe

func arrange(viewport: Rect2) -> void:
	var safe := safe_rect(viewport)
	# Keep a gap between the player's feet and the top of the lower row.
	var feet := viewport.get_center().y + (416.0 - 270.0)
	var available := safe.end.y - feet - 20.0
	var scale_factor := minf(SCALES[size_index], safe.size.x / 570.0)
	var arrow := (ARROW_SIZE * scale_factor).snapped(Vector2(2, 2))
	var jump := (JUMP_SIZE * scale_factor).snapped(Vector2(2, 2))
	var menu := (MENU_SIZE * scale_factor).snapped(Vector2(2, 2))
	var left := safe.position.x + 18.0
	if available < arrow.y:
		left = maxf(left, 130.0)
	var bottom := safe.end.y - 12.0
	var right := safe.end.x - 14.0
	var top := safe.position.y + menu.y / 2.0 + 12.0
	for index in controls.size():
		var item := controls[index]
		var button: TouchScreenButton = item.button
		var size := arrow
		if index < 4:
			var x := left + arrow.x / 2.0 + index * (arrow.x + 4.0)
			if index >= 2:
				x += 12.0
			button.position = Vector2(x, bottom - arrow.y / 2.0)
		elif index == 4:
			size = jump
			button.position = Vector2(right - jump.x / 2.0, bottom - jump.y / 2.0)
		else:
			size = menu
			var x := right - menu.x / 2.0
			if index == 5:
				x -= menu.x + 36.0
			button.position = Vector2(x, top)
		button.position = button.position.round()
		(button.shape as RectangleShape2D).size = size
		item.size = size
	queue_redraw()

func draw_key(rect: Rect2, pressed: bool) -> void:
	var alpha: float = 1.0 if pressed else OPACITIES[opacity_index]
	var edge := Color(Art.INK if pressed else Art.BRASS, alpha)
	var fill := Color(Art.BRASS if pressed else Art.INK, alpha)
	draw_rect(Rect2(rect.position + Vector2(2, 2), rect.size - Vector2(4, 4)), fill)
	for y in [rect.position.y, rect.end.y - 2]:
		draw_rect(Rect2(rect.position.x + 4, y, rect.size.x - 8, 2), edge)
	for x in [rect.position.x, rect.end.x - 2]:
		draw_rect(Rect2(x, rect.position.y + 4, 2, rect.size.y - 8), edge)
		var corner_x: float = x + (2 if x == rect.position.x else -2)
		for y in [rect.position.y + 2, rect.end.y - 4]:
			draw_rect(Rect2(corner_x, y, 2, 2), edge)
	if not pressed:
		draw_rect(Rect2(rect.position.x + 4, rect.end.y - 5, rect.size.x - 8, 3), Color(Art.STEEL, alpha))

func _draw() -> void:
	for control in controls:
		var button: TouchScreenButton = control.button
		var size: Vector2 = control.size
		var rectangle := Rect2(button.position - size / 2, size)
		var pressed := button.is_pressed()
		var center := button.position + Vector2(0, 2 if pressed else 0)
		rectangle.position.y += 2 if pressed else 0
		draw_key(rectangle, pressed)
		var color := Art.INK if pressed else Color(Art.CREAM, minf(1.0, OPACITIES[opacity_index] + 0.28))
		var direction: Vector2 = control.direction
		if direction != Vector2.ZERO:
			var side := direction.orthogonal()
			for row in range(-4, 5):
				var length := 20 - absi(row) * 4
				for step in range(0, length, 2):
					var at := center + direction * (step - 8) + side * (row * 2)
					draw_rect(Rect2(at - Vector2.ONE, Vector2(2, 2)), color)
		else:
			var label: String = control.label
			var dimensions := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
			var baseline := font.get_ascent(18) - dimensions.y / 2
			draw_string(font, center + Vector2(-dimensions.x / 2, baseline), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color)
