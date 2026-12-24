extends SceneTree

const Art = preload("res://scripts/pixel_art.gd")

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

func ticks(count: int) -> void:
	for n in count:
		await physics_frame
		await process_frame

func freeze_traps() -> void:
	for encounter in game.traps:
		encounter.set_physics_process(false)
		for device in encounter.devices:
			device.set_physics_process(false)

func fresh_run(at: Vector2) -> void:
	for action in ["move_left", "move_right", "jump", "climb_up", "climb_down"]:
		Input.action_release(action)
	game.start_run()
	game.player.respawn(at)
	await ticks(4)

func screen_of(point: Vector2) -> Vector2:
	return point - game.camera.position + Vector2(480, 270)

func body_chunks() -> int:
	var count := 0
	for particle in game.particles:
		if particle.color != Art.CUTTING_EDGE:
			count += 1
	return count

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.records.path = "user://death-test-records.json"
	await ticks(3)
	game.start_run()
	freeze_traps()
	await ticks(4)

	# --- a trap death shatters the traveler into tumbling pixel chunks ---
	await fresh_run(Vector2(600, 416))
	game.player.die("hazard")
	check(not game.player.alive and not game.player.visible, "The body leaves the screen the moment a death starts")
	check(game.particles.size() >= 24, "A death throws at least two dozen chunks (%d)" % game.particles.size())
	check(body_chunks() >= 16 and body_chunks() <= 40, "The burst is made of a body-sized set of chunks (%d)" % body_chunks())
	var colors := {}
	var sizes := {}
	var sides := {}
	var slowest := INF
	var fastest := 0.0
	var spinning := 0
	var falling_apart := true
	for particle in game.particles:
		colors[particle.color] = true
		sizes[particle.size] = true
		sides["%d%d" % [-1 if particle.velocity.x < 0 else 1, -1 if particle.velocity.y < 0 else 1]] = true
		slowest = minf(slowest, particle.velocity.length())
		fastest = maxf(fastest, particle.velocity.length())
		if particle.has("spin") and absf(float(particle.spin_speed)) > 0:
			spinning += 1
		if float(particle.size) != snappedf(float(particle.size), Art.DOT) or float(particle.size) < Art.DOT:
			falling_apart = false
		if float(particle.get("gravity", 0.0)) <= 0.0 or float(particle.get("drag", 0.0)) <= 0.0:
			falling_apart = false
	check(colors.size() >= 4, "Chunks keep the traveler's own colors (%d tones)" % colors.size())
	check(sizes.size() >= 3, "Chunk sizes vary instead of repeating one dot (%d sizes)" % sizes.size())
	check(sides.size() == 4, "Chunks fly out in every direction")
	check(slowest > 30.0 and fastest < 560.0, "Chunk speeds are scattered but readable (%.0f-%.0f px/s)" % [slowest, fastest])
	check(spinning == game.particles.size(), "Every chunk tumbles")
	check(falling_apart, "Chunks stay on the pixel grid and fall under gravity and drag")
	check(game.death_flash > 0.0, "A short flash marks the instant of the burst")
	var first_spins := []
	var first_sizes := []
	var biggest := 0.0
	for particle in game.particles:
		first_spins.append(float(particle.spin))
		first_sizes.append(float(particle.size))
		biggest = maxf(biggest, float(particle.size))
	check(biggest >= 6.0, "At least one chunk is large enough to read as a body piece (%.0f px)" % biggest)
	await ticks(2)
	var turned := 0
	for index in mini(game.particles.size(), first_spins.size()):
		if float(game.particles[index].spin) != first_spins[index]:
			turned += 1
	check(turned >= mini(game.particles.size(), first_spins.size()) - 1, "Rotation advances every frame")
	await ticks(18)
	var shrank := 0
	var inside := true
	for particle in game.particles:
		if float(particle.size) < float(particle.start_size):
			shrank += 1
		if float(particle.size) < Art.DOT or float(particle.size) > float(particle.start_size):
			inside = false
	check(shrank >= 3, "Chunks shrink as they burn out (%d of %d)" % [shrank, game.particles.size()])
	check(inside, "No chunk shrinks below one pixel dot or grows back")
	var trap_ticks := 0
	while not game.player.alive and trap_ticks < 120:
		await ticks(1)
		trap_ticks += 1
	check(game.player.alive and trap_ticks <= 48, "A trap death hands control back inside 0.38 s (%d ticks)" % trap_ticks)
	check(game.particles.is_empty() and game.death_flash == 0.0, "Respawn sweeps away every leftover chunk and the flash")
	check(game.player.visible, "The body is drawn again at the checkpoint")

	# --- a pit death bursts upward so the chunks stay on screen ---
	game.start_run()
	await ticks(4)
	game.player.respawn(Vector2(TryCourse.origin(2) + 240, TryCourse.FLOOR - 80))
	await ticks(2)
	var death_y := 0.0
	var death_frame := -1
	for i in 400:
		await ticks(1)
		if not game.player.alive:
			death_frame = i
			death_y = game.player.position.y
			break
	check(death_frame >= 0 and death_y > TryPlayer.FALL_LIMIT and death_y <= TryPlayer.FALL_LIMIT + 8, "The pit death is still declared at the bottom edge")
	check(game.run_deaths == 1, "A pit fall counts exactly one death")
	var burst_y := game.death_flash_at.y
	check(burst_y < death_y and burst_y <= TryPlayer.FALL_LIMIT - 8.0, "The pit burst is lifted above the death point")
	var on_screen := true
	var launched_up := 0
	for particle in game.particles:
		var screen := screen_of(particle.position)
		if screen.y >= 540.0 or screen.x < 0.0 or screen.x > 960.0:
			on_screen = false
		if float(particle.velocity.y) < 0.0:
			launched_up += 1
	check(game.particles.size() >= 20, "The pit burst throws a full set of chunks (%d)" % game.particles.size())
	check(on_screen, "Every pit chunk starts inside the 960x540 frame")
	check(launched_up >= int(game.particles.size() * 0.8), "Pit chunks are thrown upward into view (%d of %d)" % [launched_up, game.particles.size()])
	await ticks(6)
	var still_visible := true
	for particle in game.particles:
		if screen_of(particle.position).y >= 540.0:
			still_visible = false
	check(still_visible, "Pit chunks keep rising instead of sinking out of the frame")
	var pit_ticks := 0
	while not game.player.alive and pit_ticks < 120:
		await ticks(1)
		pit_ticks += 1
	check(game.player.alive and pit_ticks <= 30 + 6, "A pit death still returns to the checkpoint inside a quarter second (%d ticks)" % pit_ticks)
	check(game.particles.is_empty(), "The pit burst is cleaned up before play resumes")

	# --- a mid-death retry sweeps the burst instead of carrying it forward ---
	await fresh_run(Vector2(600, 416))
	game.player.die("hazard")
	check(not game.particles.is_empty(), "A burst is on screen before the retry")
	check(not game.death_notice.visible and game.run_deaths == 1, "An ordinary death counts without showing a taunt")
	check(game.death_notice.mouse_filter == Control.MOUSE_FILTER_IGNORE, "The death notice cannot block gameplay input")
	game.retry_run()
	await ticks(1)
	check(game.player.alive and game.particles.is_empty() and game.death_flash == 0.0, "Retrying mid-death clears the burst and the flash")
	check(game.player.visible and game.player.position.distance_to(game.spawn_point) < 4, "The retried body is drawn at the checkpoint")
	await ticks(30)
	check(game.particles.is_empty(), "No chunk survives into the retried run")
	for milestone in [10, 50, 100]:
		game.run_deaths = milestone - 1
		game.player.die("hazard")
		check(game.death_notice_count.text == "사망 %d회" % milestone and game.death_notice_message.text == OneMoreGame.DEATH_MILESTONES[milestone], "Milestone %d shows its own taunt" % milestone)
		game.respawn()
		await ticks(1)
	check(game.death_notice.visible, "A milestone notice stays readable after respawn")
	var initial_y := game.death_notice.position.y
	var initial_alpha := game.death_notice.modulate.a
	game.player.die("hazard")
	check(game.death_notice_count.text == "사망 100회", "An ordinary death does not replace a visible milestone notice")
	await ticks(220)
	check(game.death_notice.visible and game.death_notice.position.y < initial_y and game.death_notice.modulate.a < initial_alpha, "The milestone floats up and becomes transparent before disappearing")
	await ticks(60)
	check(not game.death_notice.visible, "The taunt disappears on its own")
	game.run_deaths = 109
	game.player.die("hazard")
	check(game.death_notice.visible and game.death_notice_count.text == "사망 110회" and game.death_notice_message.text in OneMoreGame.DEATH_TAUNTS, "The ten-death cadence continues after the special milestones")
	game.start_run()
	check(not game.death_notice.visible and game.run_deaths == 0, "Starting a new run clears the old death notice and count")
	var repeat_at := Vector2(600, 416)
	for offset in [0, 8, 16, 20]:
		game.player.respawn(repeat_at + Vector2(offset, 0))
		game.player.die("hazard")
		if offset == 8:
			check(not game.death_notice.visible, "Two nearby deaths are still quiet")
		if offset == 16:
			check(game.death_notice_count.text == "사망 3회" and game.death_notice_message.text in OneMoreGame.REPEATED_DEATH_TAUNTS, "The third consecutive death at the same spot displays a repeat taunt")
		if offset == 20:
			check(game.death_notice_count.text == "사망 3회", "The fourth death at the same spot does not restart the popup")
	await ticks(280)
	for offset in [120, 124]:
		game.player.respawn(repeat_at + Vector2(offset, 0))
		game.player.die("hazard")
	check(not game.death_notice.visible, "Moving to a different spot starts a new streak")
	game.run_deaths = 9
	game.player.respawn(repeat_at + Vector2(128, 0))
	game.player.die("hazard")
	check(game.death_notice_message.text == OneMoreGame.DEATH_MILESTONES[10], "A milestone message takes priority when the two triggers coincide")
	for count in [20, 150, 300, 350, 400]:
		game.run_deaths = count - 1
		game.player.respawn(repeat_at)
		game.player.die("hazard")
		var expected: String = OneMoreGame.DEATH_MILESTONES.get(count, OneMoreGame.LATE_MILESTONE_TAUNTS[1 if count == 400 else 0])
		check(game.death_notice_message.text == expected, "Death %d selects the specified milestone or late rotation" % count)

	# --- inspector travel sweeps a burst that is still on screen ---
	await fresh_run(Vector2(600, 416))
	game.player.die("hazard")
	check(not game.particles.is_empty(), "A burst is on screen before tools travel")
	var tools: TryInspector = game.inspector
	var hotkey := InputEventKey.new()
	hotkey.keycode = KEY_F8
	hotkey.pressed = true
	hotkey.ctrl_pressed = true
	hotkey.shift_pressed = true
	tools._input(hotkey)
	check(tools.active and tools.is_open(), "The inspection panel opens for the travel check")
	tools.set_flying(true)
	check(game.player.alive and game.player.visible, "Flight brings back a body the death hid")
	tools.teleport(Vector2(TryCourse.origin(24) + 120, 416))
	check(game.particles.is_empty() and game.death_flash == 0.0, "Tools travel clears the death burst")
	tools.set_flying(false)
	tools.close_panel()

	# --- ordinary bursts keep their old, chunk-free look ---
	game.burst(Vector2(600, 400), Art.CREAM, 8)
	check(game.particles.size() == 8, "Plain bursts still emit their requested count")
	var plain := true
	for particle in game.particles:
		if particle.has("spin") or particle.has("min_size") or float(particle.size) > Art.DOT * 2:
			plain = false
	check(plain, "Plain bursts stay single-dot sparks without shrink or spin")
	var plain_size: float = game.particles[0].size
	await ticks(6)
	check(is_equal_approx(float(game.particles[0].size), plain_size), "Plain sparks never shrink")

	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://death-test-records.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_inspection_records.json"))
	print("\nDeath burst: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
