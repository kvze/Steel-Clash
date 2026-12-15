extends RefCounted

signal attack_started(title: String, duration: float)
signal attack_landed(damage: int)
signal attack_evaded

const Robot = preload("res://scripts/CombatRobot.gd")
const Player = preload("res://scripts/Player.gd")
const GUARD_COLOR := Color(0.37, 0.72, 1.0)
const DODGE_COLOR := Color(0.29, 0.95, 0.79)
const WARNING_COLOR := Color(1.0, 0.40, 0.30)

const PROFILES := [
	{"name": "Боксёр", "hp": 100, "color": Color(0.68, 0.20, 0.13), "speed": 2.75,
		"damage": 1.0, "dodge": 0.42, "pattern": ["jab", "heavy", "jab", "kick"]},
	{"name": "Разведчик", "hp": 80, "color": Color(0.16, 0.53, 0.62), "speed": 3.65,
		"damage": 0.84, "dodge": 0.85, "pattern": ["kick", "jab", "jab"]},
	{"name": "Тяжеловес", "hp": 140, "color": Color(0.62, 0.41, 0.17), "speed": 1.95,
		"damage": 1.22, "dodge": 0.10, "pattern": ["heavy", "jab", "heavy", "kick"]},
]
const DIFFICULTIES := [
	{"name": "Лёгкая", "speed": 0.82, "tempo": 1.27, "damage": 0.72, "defense": 0.30, "reaction": 0.13},
	{"name": "Средняя", "speed": 1.0, "tempo": 1.0, "damage": 1.0, "defense": 0.55, "reaction": 0.075},
	{"name": "Высокая", "speed": 1.14, "tempo": 0.78, "damage": 1.20, "defense": 0.86, "reaction": 0.035},
]
const ATTACKS := {
	"jab": {"name": "Прямой удар", "damage": 18, "reach": 2.85, "angle": 35.0, "windup": 0.85, "recovery": 1.30},
	"heavy": {"name": "Тяжёлый удар", "damage": 29, "reach": 2.65, "angle": 55.0, "windup": 1.02, "recovery": 1.65},
	"kick": {"name": "Удар ногой", "damage": 22, "reach": 3.25, "angle": 29.0, "windup": 0.70, "recovery": 1.42},
}
const PATROL := [Vector2(-3, -2), Vector2(2, -2), Vector2(2, 2), Vector2(-4, 2)]

enum Defense { NONE, GUARD, DODGE }

var robot: Robot
var player: Player
var warning: MeshInstance3D
var ring: Rect2
var movement_area: Rect2
var profile_index := 0
var difficulty_index := 1
var active := true
var cooldown := 0.65
var windup := -1.0
var attack_kind := "jab"
var last_attack_kind := "jab"
var defense := Defense.NONE
var defense_left := 0.0
var defense_cooldown := 0.0
var rng := RandomNumberGenerator.new()

var _pattern_step := 0
var _patrol_step := 0
var _patrol_wait := 0.9
var _reaction_left := -1.0
var _dodge_target := Vector3.ZERO
var _warning_mesh := ImmediateMesh.new()

func _init(enemy: Robot, target: Player, threat_zone: MeshInstance3D, bounds: Rect2) -> void:
	robot = enemy
	player = target
	warning = threat_zone
	warning.mesh = _warning_mesh
	ring = bounds
	movement_area = bounds.grow(-0.75)
	set_profile(0)

func set_profile(index: int) -> void:
	profile_index = index
	var profile: Dictionary = PROFILES[index]
	robot.configure(profile["name"], profile["hp"], profile["color"])
	reset()

func set_active(value: bool) -> void:
	if active == value:
		return
	active = value
	cancel_action()
	cooldown = 0.65
	_patrol_wait = 0.65

func reset() -> void:
	robot.reset()
	cancel_action()
	cooldown = 0.65
	defense_cooldown = 0.0
	_pattern_step = 0
	_patrol_step = 0
	_patrol_wait = 0.9

func cancel_action(keep_pose := false) -> void:
	windup = -1.0
	attack_kind = "jab"
	warning.hide()
	defense = Defense.NONE
	defense_left = 0.0
	_reaction_left = -1.0
	robot.stop_walk()
	robot.clear_action(keep_pose)

func interrupt(duration: float, impulse: Vector3) -> void:
	cancel_action()
	robot.stagger(duration, impulse)
	cooldown = 0.35
	defense_cooldown = maxf(defense_cooldown, duration + 0.45)

func observe_attack(_kind: String) -> void:
	if active and player_in_ring() and windup < 0.0 and defense_cooldown <= 0.0 and robot.stun_left <= 0.0:
		_reaction_left = DIFFICULTIES[difficulty_index]["reaction"]

func player_in_ring() -> bool:
	var at := player.global_position
	return ring.has_point(Vector2(at.x, at.z))

func tick(delta: float) -> void:
	if robot.stun_left > 0.0:
		robot.recover(delta, movement_area)
		return
	if not active:
		return
	var profile: Dictionary = PROFILES[profile_index]
	if not player_in_ring():
		if windup >= 0.0 or defense != Defense.NONE:
			var was_attacking := windup >= 0.0
			cancel_action()
			cooldown = 0.65
			if was_attacking:
				attack_evaded.emit()
		_reaction_left = -1.0
		_patrol(delta, profile["speed"])
		return
	_patrol_wait = 0.5
	var difficulty: Dictionary = DIFFICULTIES[difficulty_index]
	defense_cooldown = maxf(0.0, defense_cooldown - delta)
	var offset := player.global_position - robot.global_position
	offset.y = 0.0
	if windup >= 0.0:
		windup -= delta
		if windup <= 0.0:
			_finish_attack(offset, profile, difficulty)
		return
	if defense != Defense.NONE:
		defense_left -= delta
		if defense_left <= 0.0:
			cancel_action()
		elif defense == Defense.DODGE:
			_move_toward(_dodge_target, 8.5, delta, false)
		return
	cooldown = maxf(0.0, cooldown - delta)
	if _reaction_left >= 0.0:
		_reaction_left -= delta
		if _reaction_left <= 0.0 and _try_defend(offset, profile, difficulty):
			return
	var kind: String = profile["pattern"][_pattern_step]
	if kind == "kick" and not robot.can_kick():
		kind = "jab"
	var reach: float = ATTACKS[kind]["reach"]
	if offset.length() > reach - 0.25:
		_move_toward(player.global_position, float(profile["speed"]) * float(difficulty["speed"]), delta)
		return
	robot.stop_walk()
	if offset.length_squared() <= 0.0025:
		return
	robot.look_at(robot.global_position + offset, Vector3.UP)
	if cooldown <= 0.0 and robot.attack_arms() > 0 and _clear_path():
		_start_attack(kind, difficulty)

func _patrol(delta: float, speed: float) -> void:
	if _patrol_wait > 0.0:
		_patrol_wait -= delta
		robot.stop_walk()
		return
	var point: Vector2 = PATROL[_patrol_step]
	var goal := robot.home.origin + Vector3(point.x, 0.0, point.y)
	if _move_toward(goal, speed * 0.55, delta):
		_patrol_step = (_patrol_step + 1) % PATROL.size()
		_patrol_wait = 0.65

func _move_toward(goal: Vector3, speed: float, delta: float, face_motion := true) -> bool:
	var at := robot.global_position
	var point := Vector2(goal.x, goal.z).clamp(movement_area.position, movement_area.end)
	var offset := Vector3(point.x - at.x, 0.0, point.y - at.z)
	if offset.length_squared() < 0.01:
		robot.stop_walk()
		return true
	robot.step(offset.normalized(), minf(speed, offset.length() / delta), delta, face_motion)
	return false

func _try_defend(offset: Vector3, profile: Dictionary, difficulty: Dictionary) -> bool:
	if player.pending_attack.is_empty() or player.get_aim_target() != robot:
		return false
	if rng.randf() >= float(difficulty["defense"]):
		return false
	var can_guard := robot.attack_arms() > 0 and (-robot.global_basis.z).dot(offset.normalized()) > 0.25
	if robot.movement_factor() > 0.0 and (not can_guard or rng.randf() < float(profile["dodge"])):
		var side := offset.normalized().cross(Vector3.UP)
		var at := Vector2(robot.global_position.x, robot.global_position.z)
		var lateral := Vector2(side.x, side.z) * 2.3
		var first := (at + lateral).clamp(movement_area.position, movement_area.end)
		var second := (at - lateral).clamp(movement_area.position, movement_area.end)
		var destination := first if first.distance_squared_to(at) >= second.distance_squared_to(at) else second
		if destination.distance_squared_to(at) > 0.36:
			defense = Defense.DODGE
			defense_left = 0.30
			_dodge_target = Vector3(destination.x, robot.global_position.y, destination.y)
			robot.pose_dodge(signf(robot.global_basis.x.dot(_dodge_target - robot.global_position)))
			robot.set_combat_action("УКЛОНЕНИЕ", DODGE_COLOR)
	if defense == Defense.NONE and can_guard:
		defense = Defense.GUARD
		defense_left = 0.42
		robot.pose_guard()
		robot.set_combat_action("БЛОК", GUARD_COLOR)
	if defense == Defense.NONE:
		return false
	defense_cooldown = 2.3 * float(difficulty["tempo"])
	return true

func defend_hit(kind: String) -> Defense:
	if defense == Defense.DODGE and defense_left > 0.08:
		return Defense.DODGE
	if defense == Defense.GUARD:
		var toward := robot.global_position.direction_to(player.global_position)
		if (-robot.global_basis.z).dot(toward) > 0.35:
			if kind in ["heavy", "kick", "power_strike", "spin_strike"]:
				cancel_action()
			return Defense.GUARD
	return Defense.NONE

func _start_attack(kind: String, difficulty: Dictionary) -> void:
	attack_kind = kind
	var data: Dictionary = ATTACKS[kind]
	windup = float(data["windup"]) * float(difficulty["tempo"])
	if robot.attack_arms() == 1 and kind != "kick":
		windup *= 1.29
	robot.prepare_attack(kind, windup)
	robot.set_combat_action(String(data["name"]).to_upper(), WARNING_COLOR)
	_show_warning(data["reach"], data["angle"])
	attack_started.emit(data["name"], windup)

func _finish_attack(offset: Vector3, profile: Dictionary, difficulty: Dictionary) -> void:
	var kind := attack_kind
	var data: Dictionary = ATTACKS[kind]
	var weak := robot.attack_arms() == 1 and kind != "kick"
	cancel_action(true)
	if not robot.attack(kind):
		return
	_pattern_step = (_pattern_step + 1) % profile["pattern"].size()
	cooldown = float(data["recovery"]) * float(difficulty["tempo"]) * (1.42 if weak else 1.0)
	defense_cooldown = maxf(defense_cooldown, 0.40)
	var in_arc := offset.is_zero_approx() or (-robot.global_basis.z).dot(offset.normalized()) >= cos(deg_to_rad(data["angle"]))
	if offset.length() > float(data["reach"]) or not in_arc or not _clear_path():
		attack_evaded.emit()
		return
	var damage := float(data["damage"]) * float(profile["damage"]) * float(difficulty["damage"])
	last_attack_kind = kind
	attack_landed.emit(roundi(damage * (0.67 if weak else 1.0)))

func _clear_path() -> bool:
	var query := PhysicsRayQueryParameters3D.create(robot.global_position + Vector3.UP * 1.1,
		player.global_position + Vector3.UP, 1)
	query.exclude = [player.get_rid()]
	return robot.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _show_warning(reach: float, angle: float) -> void:
	const SEGMENTS := 20
	_warning_mesh.clear_surfaces()
	_warning_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for step in range(SEGMENTS):
		var a := deg_to_rad(lerpf(-angle, angle, float(step) / SEGMENTS))
		var b := deg_to_rad(lerpf(-angle, angle, float(step + 1) / SEGMENTS))
		_warning_mesh.surface_add_vertex(Vector3.ZERO)
		_warning_mesh.surface_add_vertex(Vector3(sin(b), 0.0, -cos(b)) * reach)
		_warning_mesh.surface_add_vertex(Vector3(sin(a), 0.0, -cos(a)) * reach)
	_warning_mesh.surface_end()
	warning.global_transform = Transform3D(robot.global_basis, robot.global_position + Vector3.UP * 0.045)
	warning.show()
