extends SceneTree

# Run with: godot --headless --path . --script res://tests/smoke.gd
const Level = preload("res://scripts/Level.gd")
const Player = preload("res://scripts/Player.gd")
const Opponent = preload("res://scripts/ArenaOpponent.gd")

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

func _tap(key: Key) -> void:
	_key(key, true)
	_key(key, false)

func _check_combo(sequence: Array, bag: Node3D, total_damage: int, energy: float) -> void:
	player.restore()
	bag.reset()
	var damage: Array[int] = []
	var critical_hits: Array[bool] = []
	var collect := func(_target: Node3D, _point: Vector3, _kind: String, amount: int,
			critical: bool, _finisher: String, _part: StringName) -> void:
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
	level.opponent.windup = 0.07
	level.threat_zone.show()
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	await _wait(0.14)
	_expect(player.hp == 100 and player.stamina == 96.0 and enemy.stun_left > 0.0
		and level.opponent.windup < 0.0 and not level.threat_zone.visible, "a timed tap of Q parries and stuns the ring opponent")
	_click(MOUSE_BUTTON_LEFT)
	await _wait(0.22)
	_expect(enemy.hp == 70 and player.counter_left == 0.0, "the first counterattack after a parry is critical")

	await _press(KEY_R)
	await _face(enemy.position + Vector3(-2.2, 0.02, 0), Vector3.RIGHT)
	var origin := enemy.global_position
	await _wait(0.10)
	level.opponent.windup = 0.70
	level.threat_zone.show()
	_click(MOUSE_BUTTON_RIGHT)
	await _wait(0.40)
	_expect(enemy.hp == 65 and enemy.stun_left > 0.0 and enemy.global_position.x > origin.x + 0.15
		and not level.threat_zone.visible, "a heavy attack interrupts the windup and knocks the opponent back")

func _check_skills(hanging: Node3D, spring: Node3D) -> void:
	player.restore()
	hanging.reset()
	spring.reset()
	player._set_camera_mode(true)
	await _face(Vector3(-15.1, 0.02, -7.3), Vector3.FORWARD)
	_tap(KEY_2)
	await _wait(0.40)
	_expect(hanging.hits == 3 and player.stamina == 78.0 and player.skill_cooldowns["rapid_strikes"] > 4.0,
		"2 hits three times and spends energy once")
	await _wait(0.20)
	_tap(KEY_2)
	await _wait(0.15)
	_expect(player.pending_attack.is_empty() and hanging.hits == 3, "the same skill cannot fire during its cooldown")

	player.restore()
	var center := Vector3(-12.55, 0.02, -9.5)
	await _face(center, Vector3.RIGHT)
	var barrier := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.10, 2.7, 2.0)
	collider.shape = box
	barrier.add_child(collider)
	barrier.position = Vector3(-11.4, 1.35, -9.5)
	level.add_child(barrier)
	await physics_frame
	_tap(KEY_3)
	await _wait(0.35)
	_expect(hanging.hits == 4 and spring.hits == 0, "3 strikes behind the robot and respects walls")
	barrier.queue_free()
	await process_frame
	player.restore()
	_tap(KEY_3)
	await _wait(0.35)
	_expect(hanging.hits == 5 and spring.hits == 1, "3 damages multiple targets on the same swing")

	player.restore()
	_tap(KEY_5)
	_expect(player.skill_cooldowns.is_empty(), "5 at full energy leaves the skill ready")
	player.stamina = 10.0
	_tap(KEY_1)
	_expect(player.skill_cooldowns.is_empty() and player.pending_attack.is_empty() and player.stamina == 10.0,
		"a rejected skill does not start a cooldown or spend energy")
	player.restore()
	_tap(KEY_4)
	_expect(player.stamina == 85.0 and player.armor_left > 0.0 and player.receive_damage(18) == 7,
		"4 spends energy and reduces incoming damage")
	var before_pause: float = player.skill_cooldowns["reinforce"]
	await _press(KEY_ESCAPE)
	await create_timer(0.12, true).timeout
	_expect(player.skill_cooldowns["reinforce"] == before_pause, "pause freezes the skill cooldown")
	await _press(KEY_ESCAPE)
	await _wait(0.45)
	player.stamina = 10.0
	_tap(KEY_5)
	_expect(player.stamina == 65.0 and player.skill_cooldowns.has("reinforce") and player.skill_cooldowns.has("recharge"),
		"5 restores energy while 4 is still recharging")
	await _wait(4.65)
	_expect(player.armor_left == 0.0 and player.receive_damage(18) == 18, "armor expires after five seconds")
	await _press(KEY_R)
	_expect(player.skill_cooldowns.is_empty() and player.armor_left == 0.0 and player.stamina == 100.0,
		"R resets the skills along with the player")

	var enemy := level.enemy
	await _face(enemy.global_position + Vector3(-2.2, 0.02, 0), Vector3.RIGHT)
	var enemy_x := enemy.global_position.x
	level.opponent.windup = 0.75
	level.threat_zone.show()
	_tap(KEY_1)
	await _wait(0.55)
	_expect(enemy.hp == 52 and enemy.global_position.x > enemy_x + 1.25
		and enemy.stun_left > 0.0 and not level.threat_zone.visible, "1 interrupts the rival and sends it flying")
	await _press(KEY_R)

func _aim_at_part(part: MeshInstance3D, height_offset := 0.0) -> void:
	var point := part.global_position + Vector3.UP * height_offset
	player.pitch = atan2(point.y - 1.67, 1.95)
	player.camera_rig.rotation.x = player.pitch
	await _face(Vector3(point.x, 0.02, point.z + 1.95), Vector3.FORWARD)

func _damage_seed(force_critical: bool, force_break: bool) -> int:
	var probe := RandomNumberGenerator.new()
	for candidate in range(1000):
		probe.seed = candidate
		var critical := probe.randf()
		var detach := probe.randf()
		if (critical < 0.06 if force_critical else critical > 0.25) and (detach < 0.08 if force_break else detach > 0.9):
			return candidate
	return -1

func _check_destruction() -> void:
	var dummy := level.dummies.get_node("Dummy3") as Level.Robot
	var rival := level.enemy
	var original_pitch: float = player.pitch
	player._set_camera_mode(true)
	await _aim_at_part(dummy.left_leg, -0.22)
	_expect(player.get_aim_hit().get("part") == &"LeftLeg" and level.hud.aim_part.text.begins_with("Левая нога"),
		"first-person aim identifies the leg and shows its local HP")
	dummy.damage_rng.seed = _damage_seed(true, false)
	await _attack("jab")
	_expect(dummy.hp == 120 and dummy.part_hp[&"LeftLeg"] == dummy.part_capacity[&"LeftLeg"] - 32
		and dummy.part_hp[&"RightLeg"] == dummy.part_capacity[&"RightLeg"] and dummy.debris.is_empty()
		and dummy.movement_factor() < 1.0, "a local critical weakens only the exact leg and slows movement without detaching it")
	dummy.damage_rng.seed = _damage_seed(false, false)
	await _attack("heavy")
	_expect(dummy.part_hp[&"LeftLeg"] == 0 and dummy.left_leg.visible and dummy.debris.is_empty()
		and dummy.effects.smoke_sources.has(dummy.left_leg), "a worn-out leg can remain attached and smoke")

	var arm := dummy.right_arm
	await _aim_at_part(arm)
	var aimed_point: Vector3 = player.get_aim_hit().get("position", Vector3.ZERO)
	var arm_position := arm.global_position
	var dummy_pose := dummy.position
	dummy.damage_rng.seed = _damage_seed(false, true)
	await _attack("jab")
	_expect(aimed_point.distance_to(arm_position) < 0.32 and dummy.hp == 65 and not arm.visible
		and dummy.left_arm.visible and dummy.left_leg.visible and dummy.debris.size() == 1
		and dummy.debris[0].global_position.z < arm_position.z - 0.2 and dummy.position == dummy_pose,
		"an aimed jab can knock off an undamaged arm, with physics carrying it away from the attacker")
	_expect(player.get_aim_target() == null, "the detached arm leaves a gap in the hitboxes")

	var plate := dummy.parts[&"ChestPlate"]
	await _aim_at_part(plate)
	_expect(player.get_aim_hit().get("part") == &"ChestPlate", "the front armor plate has its own hitbox")
	dummy.damage_rng.seed = _damage_seed(false, true)
	await _attack("jab")
	_expect(dummy.hp == 45 and not plate.visible and player.get_aim_hit().get("part") == &"Torso",
		"breaking the plate exposes the torso to the next aimed hit")
	await _attack("heavy")
	await _attack("heavy")
	_expect(dummy.hp == 0 and dummy.collision_layer == 0 and dummy.debris.size() == 7
		and not dummy.torso.visible and not dummy.left_leg.visible and player.get_aim_target() == null,
		"destruction releases all remaining parts and clears the robot from aim and collision")
	await _press(KEY_R)
	_expect(dummy.hp == dummy.max_hp and dummy.part_hp == dummy.part_capacity and dummy.left_leg.visible
		and arm.visible and plate.visible and dummy.collision_layer == 2 and dummy.debris.is_empty()
		and dummy.effects.smoke_sources.is_empty(), "R restores individual health, model, collision and effects")

	await _aim_at_part(plate)
	player._set_camera_mode(false)
	await physics_frame
	player.third_person_camera.look_at(plate.global_position)
	_expect(player.get_aim_hit().get("part") == &"ChestPlate", "third-person contact also uses the exact center of the reticle")
	player.pitch = original_pitch
	player.camera_rig.rotation.x = original_pitch

	rival.damage_rng.seed = _damage_seed(false, true)
	rival.strike(20, &"LeftArm", rival.left_arm.global_position, Vector3.RIGHT, "jab", false)
	_expect(rival.attack_arms() == 1 and rival.attack(), "one missing arm leaves a single usable arm for attacks")
	rival.damage_rng.seed = _damage_seed(false, true)
	rival.strike(20, &"RightArm", rival.right_arm.global_position, Vector3.RIGHT, "jab", false)
	_expect(rival.attack_arms() == 0 and not rival.attack(), "both missing arms disable the rival's attack")
	rival.damage_rng.seed = _damage_seed(false, true)
	rival.strike(20, &"LeftLeg", rival.left_leg.global_position, Vector3.RIGHT, "jab", false)
	rival.damage_rng.seed = _damage_seed(false, true)
	rival.strike(20, &"RightLeg", rival.right_leg.global_position, Vector3.RIGHT, "jab", false)
	await _wait(0.35)
	_expect(rival.hp > 0 and rival.movement_factor() == 0.0 and rival.chassis.position.y < -0.5,
		"loss of both legs stops movement and lowers the chassis to the floor")
	rival.reset()

func _route(from: Vector3, to: Vector3, message: String) -> void:
	var pose := Transform3D(Basis.IDENTITY, from)
	_expect(not player.test_move(pose, to - from), message)

func _defense_seed(dodge_chance: float, dodge: bool) -> int:
	var probe := RandomNumberGenerator.new()
	for candidate in range(100):
		probe.seed = candidate
		var reaction_success := probe.randf() < 0.86
		if reaction_success and (probe.randf() < dodge_chance) == dodge:
			return candidate
	return -1

func _check_arena_opponents() -> void:
	var ai := level.opponent
	var enemy := level.enemy
	var home := enemy.home.origin
	await _face(level.arena_entry.global_position, Vector3.RIGHT)
	await _press(KEY_R)
	await _wait(1.40)
	_expect(enemy.position.distance_to(home) > 0.35 and not level.threat_zone.visible and player.hp == 100,
		"the active robot patrols independently and does not attack outside the ring")
	await _face(home + Vector3(-2.2, 0.02, 0.0), Vector3.RIGHT)
	await _press(KEY_R)
	await _wait(0.75)
	_expect(level.threat_zone.visible and level.threat_zone.mesh.get_surface_count() == 1,
		"the robot draws a warning sector for the current strike")
	await _face(home + Vector3(2.2, 0.02, 0.0), Vector3.LEFT)
	await _wait(0.82)
	_expect(player.hp == 100 and not level.threat_zone.visible, "moving behind the robot avoids a locked strike")

	await _press(KEY_ESCAPE)
	var options: Array[Node] = level.hud.overlay_box.find_children("*", "OptionButton", true, false)
	_expect(options.size() == 3, "the arena pause menu exposes robot, behavior and difficulty selectors")
	if options.size() != 3:
		await _press(KEY_ESCAPE)
		return
	options[0].item_selected.emit(2)
	options[1].item_selected.emit(1)
	options[2].item_selected.emit(2)
	_expect(paused and enemy.hp == 140 and enemy.title == "Тяжеловес" and not ai.active and ai.difficulty_index == 2,
		"selecting a profile restarts the match while applying mode and difficulty in pause")
	await _press(KEY_ESCAPE)
	player._set_camera_mode(true)
	await _face(home + Vector3(-2.2, 0.02, 0.0), Vector3.RIGHT)
	await _attack("jab")
	await _wait(0.80)
	_expect(enemy.position == home and enemy.hp == 120 and player.hp == 100 and not level.threat_zone.visible,
		"passive mode stays still and accepts hits without attacking or defending")
	await _press(KEY_R)
	_expect(enemy.hp == 140 and not ai.active and ai.difficulty_index == 2,
		"reset preserves the opponent profile, mode and difficulty")
	await _press(KEY_ESCAPE)
	options = level.hud.overlay_box.find_children("*", "OptionButton", true, false)
	_expect(options[0].selected == 2 and options[1].selected == 1 and options[2].selected == 2,
		"reopening pause displays the current sparring settings")
	options[1].item_selected.emit(0)
	await _press(KEY_ESCAPE)
	await _wait(0.76)
	_expect(ai.attack_kind == "heavy" and ai.windup > 0.0 and ai.windup < 0.80,
		"the heavyweight opens with a faster heavy windup on high difficulty")
	await _wait(0.82)
	_expect(player.hp == 58, "the heavyweight and high difficulty raise damage to 42 HP")

	level._select_opponent(0)
	ai.cooldown = 5.0
	ai.rng.seed = _defense_seed(0.42, false)
	enemy.damage_rng.seed = _damage_seed(false, false)
	await _face(home + Vector3(-2.2, 0.02, 0.0), Vector3.RIGHT)
	_click(MOUSE_BUTTON_LEFT)
	await _wait(0.18)
	_expect(ai.defense == Opponent.Defense.GUARD and enemy.hp == 93 and player.combo_step == 0,
		"front-facing block reduces a jab from 20 to 7 damage and resets the combo")

	level._select_opponent(1)
	ai.cooldown = 5.0
	ai.rng.seed = _defense_seed(0.85, true)
	await _face(home + Vector3(-2.2, 0.02, 0.0), Vector3.RIGHT)
	_click(MOUSE_BUTTON_LEFT)
	await _wait(0.15)
	_expect(ai.defense == Opponent.Defense.DODGE and enemy.hp == 80 and absf(enemy.position.z - home.z) > 0.35,
		"the scout reacts to an incoming punch with a lateral dodge")
	level._select_difficulty(0)
	await _press(KEY_R)
	await _wait(0.75)
	_expect(ai.attack_kind == "kick" and ai.windup > 0.70 and level.threat_zone.visible,
		"the scout opens with a longer kick warning on easy difficulty")
	await _wait(0.85)
	_expect(player.hp == 87, "the scout's kick deals 13 HP on easy difficulty")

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

	await _check_destruction()

	var enemy := level.enemy
	var home := enemy.position
	await _face(Vector3(-5.4,0.02,7), Vector3.RIGHT)
	await _wait(0.25)
	_expect(not level.threat_zone.visible and player.hp == 100, "the opponent does not start combat outside the ring")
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
	await _check_skills(hanging, spring)
	player._set_camera_mode(false)
	await _face(Vector3(7.7,0.02,7), Vector3.RIGHT)
	level.opponent.cooldown = 6.0
	level.opponent.defense_cooldown = 6.0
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
	await _check_arena_opponents()
	print("Steel Clash: ", checks - failures, "/", checks, " passed")
	current_scene = null
	level.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
