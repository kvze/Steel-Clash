extends SceneTree

# Run with: godot --headless --path . --script res://tests/smoke.gd
# Exercises the real scene and real physics queries, not mock game logic.
var failures: int = 0
var checks: int = 0
var level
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

func _load_level() -> void:
	level = load("res://scenes/Main.tscn").instantiate()
	root.add_child(level)
	current_scene = level
	player = level.get_node("Player")
	await physics_frame
	await physics_frame
	await physics_frame

func _face(position: Vector3, direction: Vector3) -> void:
	player.global_position = position
	player.velocity = Vector3.ZERO
	player.look_at(position + direction, Vector3.UP)
	await physics_frame
	await physics_frame

func _attack(kind: String) -> void:
	player.stamina = 100.0
	player.request_attack(kind)
	await _wait(1.0)

func _run() -> void:
	await _load_level()
	level._start(false)
	_expect(level.state == "play" and not level.sparring, "training mode starts")
	var gate: AnimatableBody3D = level.training_gate
	_expect(gate.collision_layer == 1 and not level.training_open, "first gate starts closed")
	# Check the actual collision of the locked gate, not just its state.
	await _face(Vector3(-10.0, 0.02, 0), Vector3.RIGHT)
	await physics_frame
	var gate_hit: Dictionary = player._scan_attack(3.2)
	_expect(gate_hit.get("collider") == gate, "locked gate physically blocks forward ray")
	await _face(Vector3(-16.0, 0.02, -2.35), Vector3.LEFT)
	await _attack("jab")
	_expect(level.targets.size() == 0, "miss does not count")
	await _face(Vector3(-16.0, 0.02, -2.35), Vector3.RIGHT)
	player._set_camera_mode(true)
	await _attack("jab")
	_expect(level.targets.size() == 1, "first-person hit counts bag")
	await _attack("jab")
	_expect(level.targets.size() == 1, "repeat bag is not counted twice")
	await _face(Vector3(-13.4, 0.02, 2.55), Vector3.RIGHT)
	player._set_camera_mode(false)
	await _attack("heavy")
	_expect(level.targets.size() == 2 and level.training_open, "third-person heavy hit counts second bag")
	await _wait(0.5)
	_expect(gate.collision_layer == 0 and gate.position.y > 6, "first gate raised and collision disabled")
	await _face(Vector3(0.8, 0.02, 1.8), Vector3.RIGHT)
	await _attack("heavy")
	_expect(level.enemy_hp == 65, "heavy attack deals 35 HP")
	await _attack("kick")
	_expect(level.enemy_hp == 40 and not level.enemy_left_arm.visible, "kick damage and first detached arm")
	await _attack("jab")
	_expect(level.enemy_hp == 20 and not level.enemy_right_arm.visible, "jab and second detached arm")
	await _attack("jab")
	_expect(level.enemy_hp == 0 and level.enemy_defeated and level.final_open, "win opens final gate")
	await _wait(0.5)
	_expect(level.final_gate.collision_layer == 0, "final gate has no collision after opening")
	await _face(Vector3(11.0, 0.02, 0), Vector3.RIGHT)
	_expect(level.coins == 0, "reward not granted before pad")
	await _face(Vector3(13.1, 0.02, 0), Vector3.RIGHT)
	await _wait(0.2)
	_expect(level.coins == 100 and level.reward_claimed and level.state == "result", "reward pad grants exactly 100 coins")
	level._on_final_entered(player)
	_expect(level.coins == 100, "reward cannot be claimed twice")
	current_scene = null
	level.queue_free()
	await process_frame
	await _load_level()
	level._start(true)
	_expect(level.sparring, "sparring is optional")
	player.block_held = true
	player.stamina = 100
	var blocked: int = player.receive_damage(18)
	_expect(blocked == 4 and player.hp == 96 and player.stamina == 92, "block consumes energy and reduces damage")
	player.block_held = false
	player.receive_damage(200)
	_expect(level.state == "result" and player.hp == 0 and level.coins == 0, "defeat grants no reward")
	print("Steel Clash: ", checks - failures, "/", checks, " passed")
	quit(0 if failures == 0 else 1)
