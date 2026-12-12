extends SceneTree

var game: OneMoreGame
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
	else:
		print("PASS: " + message)

func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func key(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	game._unhandled_input(event)

func place(at: Vector2) -> void:
	Input.action_release("move_right")
	Input.action_release("move_left")
	Input.action_release("jump")
	game.player.respawn(at)
	await frames(4)

func pad_events(action: String) -> Array:
	var found := []
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			found.append(event)
	return found

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await frames(3)

	# --- falling into a pit returns to the checkpoint as fast as any other death ---
	game.start_run()
	# Freeze the traps so each measurement only sees the fall under test.
	for encounter in game.traps:
		encounter.set_physics_process(false)
		for device in encounter.devices:
			device.set_physics_process(false)
	await frames(4)
	var hole := TryCourse.origin(2) + 240
	game.player.respawn(Vector2(hole, TryCourse.FLOOR - 80))
	await frames(2)
	var death_frame := -1
	var death_y := 0.0
	var burst_visible := false
	for i in 400:
		await frames(1)
		if death_frame < 0 and not game.player.alive:
			death_frame = i
			death_y = game.player.position.y
			burst_visible = not game.particles.is_empty() and game.particles[0].position.y < 540
		if death_frame >= 0 and game.player.alive:
			check(i - death_frame <= 30, "Falling into a pit hands control back within a quarter second of the death")
			break
	check(death_y > 0 and death_y <= TryPlayer.FALL_LIMIT + 8, "A pit death is declared before the body leaves the screen")
	check(burst_visible, "The pit death burst happens where the player can still see it")
	check(game.run_deaths == 1, "A pit fall counts exactly one death")

	# --- lower walkways stay below the fall limit and remain safe ---
	for entry in [[TryCourse.origin(24) + 300, 480.0], [TryCourse.origin(35) + 300, 464.0]]:
		game.start_run()
		await frames(4)
		game.player.respawn(Vector2(entry[0], entry[1]))
		await frames(60)
		check(game.player.alive and absf(game.player.position.y - entry[1]) < 2, "The lower walkway at y=%d stays walkable" % int(entry[1]))

	# --- a message never freezes on screen while the world is held still ---
	game.start_run()
	await frames(4)
	key("pause_game")
	key("mute")
	check(game.toast_label.visible, "Muting inside the pause menu reports the change")
	await frames(240)
	check(game.mode == OneMoreGame.Mode.PAUSED and not game.toast_label.visible, "Paused play clears its own message instead of leaving it on screen")
	key("mute")
	game.show_menu()
	game.show_records()
	await frames(2)
	key("mute")
	await frames(300)
	check(game.mode == OneMoreGame.Mode.RECORDS and not game.toast_label.visible, "The records screen clears its message too")
	key("mute")

	# --- sound toggles keep the pause card and its focused control ---
	game.start_run()
	await frames(4)
	key("pause_game")
	var music_button: Button = game.pause_music_button
	music_button.grab_focus()
	key("mute")
	check(is_instance_valid(music_button) and game.pause_music_button == music_button, "Muting does not rebuild the pause menu under the player")
	check(root.gui_get_focus_owner() == music_button, "The focused pause control keeps focus after muting")
	check(game.pause_mute_label.visible, "The pause card shows the global mute state")
	key("mute")
	check(not game.pause_mute_label.visible, "Unmuting hides the global mute state again")
	var effects_before: bool = game.records.data.sfx
	game.pause_effect_button.pressed.emit()
	check(game.records.data.sfx != effects_before and game.pause_effect_button.text.ends_with("꺼짐" if not game.records.data.sfx else "켜짐"), "The effects toggle updates its own label in place")
	check(is_instance_valid(music_button) and game.pause_music_button == music_button, "Toggling effects also keeps the same pause card")
	game.pause_effect_button.pressed.emit()

	# --- retry works from the pause menu and from the clear screen ---
	game.start_run()
	await frames(4)
	await place(Vector2(TryCourse.origin(20) + 300, TryCourse.FLOOR))
	var deaths_before: int = game.run_deaths
	key("pause_game")
	key("retry")
	await frames(6)
	check(game.mode == OneMoreGame.Mode.PLAYING, "Retry leaves the pause menu")
	check(game.player.alive and game.player.position.distance_to(game.spawn_point) < 4, "Retry from the pause menu returns to the checkpoint")
	check(game.run_deaths == deaths_before + 1, "Retry from the pause menu counts a single death")
	game.elapsed = 61.5
	game.finish_run()
	await frames(3)
	key("pause_game")
	check(game.mode == OneMoreGame.Mode.MENU, "Escape on the clear screen returns to the title")
	game.start_run()
	game.elapsed = 62.5
	game.finish_run()
	await frames(3)
	var attempts_before: int = game.records.data.attempts
	key("retry")
	await frames(4)
	check(game.mode == OneMoreGame.Mode.PLAYING and game.records.data.attempts == attempts_before + 1, "Retry on the clear screen begins a new run")
	check(game.checkpoint_index == -1 and game.run_deaths == 0, "A run started from the clear screen starts from the beginning")

	# --- controller: every play action answers to a pad, and menus can confirm ---
	for action in ["move_left", "move_right", "jump", "climb_up", "climb_down", "retry", "pause_game"]:
		check(not pad_events(action).is_empty(), "%s is reachable with a controller" % action)
	var analog := false
	for event in pad_events("move_right"):
		if event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_X:
			analog = true
	check(analog, "The left stick moves the player with analog strength")
	var accept_pad := false
	var cancel_pad := false
	for event in pad_events("ui_accept"):
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
			accept_pad = true
	for event in pad_events("ui_cancel"):
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B:
			cancel_pad = true
	check(accept_pad and cancel_pad, "A controller can confirm and cancel menu controls")
	var jump_keys := 0
	for event in InputMap.action_get_events("jump"):
		if event is InputEventKey:
			jump_keys += 1
	check(jump_keys == 1, "Keyboard bindings are not duplicated by the pad setup")

	# --- the title screen states the controls before the first run ---
	game.show_menu()
	await frames(2)
	var legend := ""
	for child in game.overlay.get_children():
		if child is Label and child.text.contains("SPACE"):
			legend = child.text
	check(legend.contains("이동") and legend.contains("점프") and legend.contains("다시하기"), "The title screen lists movement, jump and retry before play starts")

	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_records.json"))
	print("\nUX: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
