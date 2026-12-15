extends SceneTree

# Run with: godot --headless --path . --script res://tests/smoke.gd
const Level = preload("res://scripts/Level.gd")
const Player = preload("res://scripts/Player.gd")

var failures := 0
var checks := 0
var level: Level
var player

func _initialize() -> void:
	call_deferred("_run")

func _expect(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)

func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func _face(at: Vector3, direction: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.look_at(at + direction, Vector3.UP)
	await physics_frame
	await physics_frame

func _attack(kind: String) -> void:
	player.stamina = 100.0
	player.request_attack(kind)
	await _wait(0.90)

func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event)
	await process_frame

func _key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	event.alt_pressed = key == KEY_ALT and pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _click(button: MouseButton) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()

func _check_combo(sequence: Array, bag: Node3D, total_damage: int, energy: float) -> void:
	player.restore()
	bag.reset()
	var damage: Array[int] = []
	var critical_hits: Array[bool] = []
	var collect := func(_target: Node3D, _point: Vector3, _kind: String, amount: int,
			critical: bool, _finisher: String) -> void:
		damage.append(amount)
		critical_hits.append(critical)
	player.attack_hit.connect(collect)
	for step in sequence:
		if step == KEY_F:
			_key(KEY_F, true)
			_key(KEY_F, false)
		else:
			_click(step)
		# Enter the next input during the attack and before recovery finishes.
		await _wait(0.23)
	await _wait(0.28)
	player.attack_hit.disconnect(collect)
	_expect(bag.hits == sequence.size() and damage.reduce(func(sum: int, hit: int): return sum + hit, 0) == total_damage
		and critical_hits.count(true) == 1 and critical_hits.back() and is_equal_approx(player.stamina, energy),
		"buffered combo %s applies one critical finisher and spends energy per strike" % str(sequence))

func _check_combat_inputs(bag: Node3D) -> void:
	await _face(Vector3(-15.1, 0.02, -7.3), Vector3.FORWARD)
	await _check_combo([MOUSE_BUTTON_LEFT, MOUSE_BUTTON_LEFT, MOUSE_BUTTON_LEFT], bag, 70, 64.0)
	await _check_combo([MOUSE_BUTTON_LEFT, MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT], bag, 93, 51.0)
	await _check_combo([MOUSE_BUTTON_LEFT, KEY_F], bag, 58, 70.0)

	player.restore()
	_click(MOUSE_BUTTON_LEFT)
	await _wait(0.22)
	_expect(player.combo_step == 1, "a confirmed light attack opens a combo")
	await _wait(0.67)
	_expect(player.combo_step == 0, "waiting past the combo window clears the chain")
	_click(MOUSE_BUTTON_LEFT)
	await _wait(0.20)
	player.rotate_y(PI)
	_click(MOUSE_BUTTON_LEFT)
	await _wait(0.37)
	_expect(player.combo_step == 0, "a missed follow-up clears the chain")

	player.restore()
	await _face(Vector3(-13, 0.02, 7), Vector3.FORWARD)
	await _wait(0.12)
	var origin: Vector3 = player.global_position
	_key(KEY_SPACE, true)
	_key(KEY_SPACE, false)
	await _wait(0.22)
	_expect(player.global_position.y > origin.y + 0.45 and player.pending_attack.is_empty()
		and player.stamina == 100.0, "Space jumps without attacking or spending attack energy")
	await _wait(0.85)
	_expect(player.is_on_floor(), "the jump lands normally")

	origin = player.global_position
	_key(KEY_D, true)
	_key(KEY_ALT, true)
	_key(KEY_ALT, false)
	await _wait(0.05)
	_key(KEY_D, false)
	_expect(player.receive_damage(18) == 0 and player.last_defense == Player.Defense.DODGE,
		"Alt with movement starts a dodge that avoids damage")
	await _wait(0.28)
	_expect(player.global_position.x > origin.x + 2.0 and is_equal_approx(player.stamina, 80.0)
		and player.receive_damage(18) == 18, "the dodge moves sideways, costs energy and loses immunity")
	player.restore()
	origin = player.global_position
	_key(KEY_ALT, true)
	_key(KEY_ALT, false)
	await _wait(0.30)
	_expect(player.global_position.z > origin.z + 2.0, "Alt without movement dodges backwards")
	player.restore()

func _check_parry() -> void:
	var enemy := level.enemy
	await _face(enemy.position + Vector3(-2.2, 0.02, 0), Vector3.RIGHT)
	await _wait(0.10)
	level.enemy_windup = 0.07
	level.threat_zone.show()
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	await _wait(0.14)
	_expect(player.hp == 100 and player.stamina == 96.0 and enemy.stun_left > 0.0
		and level.enemy_windup < 0.0 and not level.threat_zone.visible, "a timed tap of Q parries and stuns the ring opponent")
	_click(MOUSE_BUTTON_LEFT)
	await _wait(0.22)
	_expect(enemy.hp == 70 and player.counter_left == 0.0, "the first counterattack after a parry is critical")

	await _press(KEY_R)
	await _face(enemy.position + Vector3(-2.2, 0.02, 0), Vector3.RIGHT)
	var origin := enemy.global_position
	await _wait(0.10)
	level.enemy_windup = 0.70
	level.threat_zone.show()
	_click(MOUSE_BUTTON_RIGHT)
	await _wait(0.40)
	_expect(enemy.hp == 65 and enemy.stun_left > 0.0 and enemy.global_position.x > origin.x + 0.15
		and not level.threat_zone.visible, "a heavy attack interrupts the windup and knocks the opponent back")

func _route(from: Vector3, to: Vector3, message: String) -> void:
	var pose := Transform3D(Basis.IDENTITY, from)
	_expect(not player.test_move(pose, to - from), message)

func _run() -> void:
	level = load("res://scenes/Main.tscn").instantiate()
	root.add_child(level)
	current_scene = level
	player = level.player
	await _wait(0.12)
	_expect(player.enabled and level.zone == Level.Zone.START, "play starts directly in the hub")
	_route(Vector3(-13,0.12,2), Vector3(-13,0.12,-2), "start to training is open")
	_route(Vector3(-10,0.12,7.2), Vector3(-6,0.12,7.2), "start to arena is open")
	_route(Vector3(-4,0.12,-6.5), Vector3(0,0.12,-6.5), "training to lab is open")
	_route(Vector3(7,0.12,-2), Vector3(7,0.12,2), "lab to arena is open")
	_expect(player.test_move(Transform3D(Basis.IDENTITY, Vector3(1,0.12,-2)), Vector3(0,0,4)),
		"divider blocks movement away from the passage")

	var hanging = level.bags.get_node("Bag1")
	var spring = level.bags.get_node("Bag2")
	var armored = level.bags.get_node("Bag3")
	player._set_camera_mode(true)
	await _face(Vector3(-14.46,0.02,-7.3), Vector3.FORWARD)
	_expect(player.get_aim_target() == null, "first-person aim requires the center dot to line up")
	player._set_camera_mode(false)
	await physics_frame
	await physics_frame
	_expect(player.get_aim_target() == hanging, "third-person aim accepts a nearby off-center target")
	_expect(level.hud.crosshair.position.is_equal_approx(root.get_visible_rect().size * 0.5),
		"third-person reticle stays in the center while selecting a target")
	_expect(player.avatar.visible and player.spring_arm.get_hit_length() > 5.0,
		"open space leaves the avatar visible with the camera pulled back")
	await _face(Vector3(1,0.02,-0.65), Vector3.FORWARD)
	_expect(player.spring_arm.get_hit_length() < 1.0,
		"the shoulder camera retracts when there is a wall behind the player")
	_expect(not player.avatar.visible, "the avatar clears the reticle when the wall forces the camera close")

	player._set_camera_mode(true)
	await _face(Vector3(-15.1,0.02,-7.3), Vector3.FORWARD)
	player.camera_rig.rotation.x = deg_to_rad(38)
	await physics_frame
	_expect(player.get_aim_target() == null, "looking up takes the first-person dot off the bag")
	player.camera_rig.rotation.x = player.pitch
	_expect(player.get_aim_target() == hanging, "pitching the view back down reacquires the bag")
	_expect(level.hud.crosshair.position.is_equal_approx(root.get_visible_rect().size * 0.5),
		"first-person reticle remains centered when pitch changes")

	var barrier := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.5, 1.42, 0.12)
	collision.shape = shape
	barrier.add_child(collision)
	barrier.position = Vector3(-15.1, 0.71, -8.13)
	level.add_child(barrier)
	await physics_frame
	await physics_frame
	_expect(player.get_aim_target() == null, "a low wall blocks hits even when the camera can see over it")
	await _attack("jab")
	_expect(hanging.hits == 0, "aim and attack agree on the blocked target")
	barrier.queue_free()
	await process_frame

	await _face(Vector3(-15.1,0.02,-6.32), Vector3.FORWARD)
	_expect(player.get_aim_target() == null, "the dot stays neutral beyond jab reach")
	player.request_attack("kick")
	_expect(player.get_aim_target() == hanging, "the same target is in range during kick windup")
	player.restore()
	await _face(Vector3(-15.1,0.02,-7.3), Vector3.FORWARD)
	await _attack("jab")
	await _attack("jab")
	_expect(hanging.hits == 2, "hanging bag takes repeated first-person strikes")
	await _face(Vector3(-10,0.02,-7.0), Vector3.FORWARD)
	player._set_camera_mode(false)
	await _attack("heavy")
	_expect(spring.hits == 1, "spring bag takes third-person heavy strikes")
	await _face(Vector3(-4.9,0.02,-6.7), Vector3.FORWARD)
	await _attack("kick")
	_expect(armored.hits == 1, "armored bag takes kicks")
	await _press(KEY_R)
	_expect(hanging.hits == 0 and spring.hits == 0 and armored.hits == 0, "R resets all three bags in place")
	player._set_camera_mode(true)
	await _check_combat_inputs(hanging)
	player._set_camera_mode(false)

	var dummy = level.dummies.get_node("Dummy1")
	await _face(Vector3(2,0.02,-7.05), Vector3.FORWARD)
	var dummy_pose: Vector3 = dummy.position
	await _attack("heavy")
	_expect(dummy.hp == 25 and not dummy.left_arm.visible and dummy.position == dummy_pose,
		"heavy damages a stationary dummy and detaches its arm")
	await _attack("kick")
	_expect(dummy.hp == 0 and dummy.collision_layer == 0, "destroyed dummy clears its collision")
	await _press(KEY_R)
	_expect(dummy.hp == 60 and dummy.left_arm.visible and dummy.right_arm.visible and dummy.debris.is_empty()
		and dummy.collision_layer == 1, "lab reset restores armor, HP and collision and removes debris")

	var enemy := level.enemy
	var home := enemy.position
	await _face(Vector3(-5.4,0.02,7), Vector3.RIGHT)
	await _wait(0.25)
	_expect(enemy.position == home and not level.threat_zone.visible, "sparring stays inactive outside the ring")
	await _face(Vector3(5.5,0.02,7), Vector3.RIGHT)
	await _wait(0.37)
	_expect(enemy.position.x < home.x, "opponent closes distance inside the ring")
	await _wait(0.55)
	_expect(level.threat_zone.visible, "opponent telegraphs its attack")
	await _face(Vector3(-5.4,0.02,7), Vector3.RIGHT)
	await _wait(0.90)
	_expect(player.hp == 100 and not level.threat_zone.visible, "leaving the ring cancels the telegraph")
	await _face(enemy.position + Vector3(-2.2, 0.02, 0), Vector3.RIGHT)
	await _wait(1.62)
	_expect(player.hp == 82, "staying inside the warning radius allows the opponent to land a blow")
	_key(KEY_Q, true)
	await _wait(0.25)
	var blocked: int = player.receive_damage(18)
	_key(KEY_Q, false)
	_expect(blocked == 4 and player.stamina == 92.0, "blocking consumes energy and reduces damage")
	await _face(Vector3(-5.4,0.02,7), Vector3.RIGHT)
	await _press(KEY_R)
	_expect(is_same(current_scene, level) and enemy.position == home and player.hp == 100, "R restarts the arena in the same scene")
	await _check_parry()
	await _press(KEY_R)
	await _face(Vector3(7.7,0.02,7), Vector3.RIGHT)
	level.enemy_cd = 6.0
	await _attack("heavy")
	await _attack("heavy")
	await _attack("heavy")
	_expect(level.round_state == Level.Round.WON and enemy.hp == 0 and player.enabled, "arena victory keeps the sandbox playable")
	await _press(KEY_R)
	_expect(level.round_state == Level.Round.READY and enemy.hp == 100 and enemy.left_arm.visible,
		"R restores the opponent after victory")
	player.receive_damage(200)
	_expect(level.round_state == Level.Round.LOST and player.enabled and player.hp == 100
		and player.position.distance_to(level.arena_entry.position) < 0.1, "defeat restores control at the ring entrance")
	await _press(KEY_ESCAPE)
	_expect(paused, "Escape pauses the sandbox")
	await _press(KEY_R)
	_expect(not paused and level.round_state == Level.Round.READY, "reset from pause starts a rematch")
	print("Steel Clash: ", checks - failures, "/", checks, " passed")
	current_scene = null
	level.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
