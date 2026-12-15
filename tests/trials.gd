extends SceneTree

const Level = preload("res://scripts/Level.gd")
const Trial = Level.Trial
const Player = Level.Player

var level: Level
var player: Player
var trial: Trial
var checks := 0
var failures := 0
var rewards_path := "user://steel_clash_test_%d.cfg" % OS.get_process_id()

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

func _button(caption: String) -> BaseButton:
	for node in level.hud.overlay_box.find_children("*", "BaseButton", true, false):
		if node.text == caption:
			return node
	return null

func _press(caption: String) -> void:
	var button := _button(caption)
	_expect(button != null and not button.disabled, "available menu action: %s" % caption)
	if button and not button.disabled:
		button.pressed.emit()
	await process_frame

func _key_e(value: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = value
	Input.parse_input_event(key)
	Input.flush_buffered_events()

func _wait(seconds: float) -> void:
	await create_timer(seconds, true, true).timeout
	await process_frame

func _at(at: Vector3, aim_at := Vector3.ZERO) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	player.pitch = -0.10
	if aim_at != Vector3.ZERO:
		var ray := aim_at - (at + Vector3.UP * 1.70)
		player.rotation.y = atan2(-ray.x, -ray.z)
		player.pitch = atan2(ray.y, Vector2(ray.x, ray.z).length() - 0.16)
	player.camera_rig.rotation.x = player.pitch
	player.reset_physics_interpolation()
	await physics_frame
	await physics_frame

func _gate_blocks(index: int) -> bool:
	var at := trial.facility.gates[index].global_position + Vector3.UP
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.BACK, at + Vector3.FORWARD, 1)
	return not player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _repair() -> void:
	await _at(trial.facility.station.global_position + Vector3.UP * 0.02)
	_key_e(true)
	await _wait(2.12)
	_key_e(false)
	_expect(trial.stage == Trial.Stage.ARENA and player.hp == 100 and player.chest_condition == 100
		and player.drive_condition == 100, "continuous hold restores health and both components")

func _run() -> void:
	level = load("res://scenes/Main.tscn").instantiate()
	root.add_child(level)
	current_scene = level
	player = level.player
	await _press("Боевые испытания")
	trial = level.trials
	if not is_instance_valid(trial):
		quit(1)
		return
	trial.rewards_path = rewards_path
	trial.coins = 0
	player._set_camera_mode(true)
	await _wait(0.10)
	_expect(trial.stage == Trial.Stage.PREPARATION and _gate_blocks(0), "preparation gate has solid collision")
	await _at(trial.facility.terminal.global_position + Vector3(0, 0.02, 2.0))
	_key_e(true)
	await _wait(0.10)
	_key_e(false)
	_expect(paused and level.hud.screen == "loadout", "E at the terminal opens the skill panel")
	if level.hud.screen != "loadout":
		quit(1)
		return
	var recharge := _button("5     Подзарядка") as CheckButton
	var rapid := _button("2     Шквал") as CheckButton
	_expect(rapid.disabled, "fourth skill cannot be equipped")
	recharge.button_pressed = false
	_expect(_button("Запустить испытание").disabled, "two skills cannot launch the run")
	rapid.button_pressed = true
	await _press("Запустить испытание")
	await _wait(0.88)
	_expect(trial.stage == Trial.Stage.TECHNIQUE and not paused and not _gate_blocks(0),
		"launch opens the preparation gate and removes its collision")
	player.stamina = 70.0
	player.request_skill("recharge")
	_expect(not player.skill_cooldowns.has("recharge"), "unequipped skill cannot activate")
	var center: Vector3 = trial.technique.global_position
	await _at(center + Vector3(0, 0, 2.52), center + Vector3.UP * 1.30)
	player.request_skill("power_strike")
	await _wait(0.90)
	_expect(trial.stage == Trial.Stage.DESTRUCTION and trial.stats.y == 1,
		"an aimed skill hit on the training robot completes technique")
	var battery := trial.facility.batteries[0]
	player.stamina = 36.0
	player.regen_delay = 6.0
	await _at(battery.global_position + Vector3.UP * 0.02)
	_expect(not battery.visible and is_equal_approx(player.stamina, 81.0) and trial.battery_count == 1,
		"walking over a battery restores energy once")
	await _wait(0.14)
	_expect(is_equal_approx(player.stamina, 81.0), "collected battery does not trigger again")
	_expect(_gate_blocks(2), "destruction exit is locked before the two specified parts break")
	for part in Trial.ARMOR_PARTS:
		for attempt in range(3):
			if trial.armored.part_hp[part] == 0:
				break
			var point := trial.armored.parts[part].global_position
			await _at(Vector3(point.x, 0.02, point.z + 2.18), point)
			player.request_attack("heavy")
			await _wait(0.89)
		_expect(trial.armored.part_hp[part] == 0 and not trial.armored.parts[part].visible,
			"aimed heavy hits detach %s" % part)
	_expect(trial.stage == Trial.Stage.RECOVERY and player.hp == 80 and player.drive_condition < 100,
		"destroying both target parts opens the recovery room and applies the calibration damage")
	await _at(trial.facility.station.global_position + Vector3.UP * 0.02)
	_key_e(true)
	await _wait(0.45)
	_key_e(false)
	await _wait(0.12)
	_expect(trial.repair_time == 0.0 and player.hp == 80 and _gate_blocks(3),
		"releasing E interrupts repair and leaves the arena locked")
	await _repair()
	await _wait(0.82)
	var boss_at := trial.boss.global_position
	await _at(boss_at + Vector3(0, 0, 5.2), boss_at + Vector3.UP * 1.35)
	await _wait(0.60)
	_expect(trial.boss_engaged and trial.boss.position.z > trial.boss.home.origin.z and _gate_blocks(3),
		"entering the arena locks the rear gate and the active boss advances")
	player.receive_damage(999)
	_expect(trial.stage == Trial.Stage.RECOVERY and trial.failures == 1 and player.hp == 100,
		"defeat sends the player to the repair checkpoint")
	await _repair()
	await _wait(0.81)
	await _at(boss_at + Vector3(0, 0, 4.7), boss_at + Vector3.UP * 1.35)
	trial.opponent.cooldown = 30.0
	trial.opponent.defense_cooldown = 30.0
	for shot in range(7):
		if trial.stage == Trial.Stage.REWARD:
			break
		var at := trial.boss.parts[&"Torso"].global_position
		await _at(Vector3(at.x, 0.02, at.z + 2.2), at)
		player.request_attack("heavy")
		await _wait(0.89)
	_expect(trial.stage == Trial.Stage.REWARD and trial.boss.hp == 0 and trial.coins == 0,
		"boss victory unlocks the reward without awarding it automatically")
	await _wait(0.82)
	_expect(not _gate_blocks(4), "the reward room gate opens after victory")
	await _at(trial.facility.reward.global_position + Vector3(0, 0.02, 2.0))
	_key_e(true)
	await _wait(0.12)
	_key_e(false)
	var balance := trial.coins
	var saved := ConfigFile.new()
	_expect(paused and level.hud.screen == "results" and trial.stage == Trial.Stage.FINISHED
		and trial.run_result.get("rank") == "B" and balance == 125
		and saved.load(rewards_path) == OK and saved.get_value("rewards", "coins", 0) == balance,
		"opening the container persists the coins and displays ranked results")
	await _wait(0.55)
	_expect(trial.facility.reward_lid.rotation.x < -1.5, "reward lid opens while the result screen is visible")
	await _press("Осмотреть сектор")
	_key_e(true)
	await _wait(0.12)
	_key_e(false)
	_expect(trial.coins == balance and level.hud.screen == "results", "reopening the result does not duplicate the reward")
	await _press("Новое прохождение")
	_expect(trial.stage == Trial.Stage.PREPARATION and trial.stats == Vector3i.ZERO
		and trial.boss.hp == 180 and trial.facility.batteries[0].visible and _gate_blocks(0)
		and trial.coins == balance, "new run resets the complex and keeps earned coins")
	level._launch_trials(trial.loadout.duplicate())
	center = trial.technique.global_position
	await _at(center + Vector3(0, 0, 2.26), center + Vector3.UP * 1.30)
	player.request_attack("jab")
	await _wait(0.40)
	_expect(trial.stage == Trial.Stage.TECHNIQUE and trial.stats.y == 1, "an ordinary jab alone does not clear technique")
	player.request_attack("kick")
	await _wait(0.25)
	_expect(trial.stage == Trial.Stage.DESTRUCTION and trial.stats.y == 2, "the jab–kick combo also clears technique")
	level._main_menu()
	await _press("Тренировочный полигон")
	_expect(not level.in_trials and player.active_skills.is_empty() and not level.hud.trial_brief.visible,
		"switching to the polygon restores sandbox skills and HUD")
	if FileAccess.file_exists(rewards_path):
		DirAccess.remove_absolute(rewards_path)
	print("Trials: ", checks - failures, "/", checks, " passed")
	current_scene = null
	level.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
