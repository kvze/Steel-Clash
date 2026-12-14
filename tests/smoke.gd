extends SceneTree

# Run with: godot --headless --path . --script res://tests/smoke.gd
const Level = preload("res://scripts/Level.gd")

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
	player.block_held = true
	var blocked: int = player.receive_damage(18)
	_expect(blocked == 4 and player.stamina == 92.0, "blocking consumes energy and reduces damage")
	await _face(Vector3(-5.4,0.02,7), Vector3.RIGHT)
	await _press(KEY_R)
	_expect(is_same(current_scene, level) and enemy.position == home and player.hp == 100, "R restarts the arena in the same scene")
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
