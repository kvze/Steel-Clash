extends SceneTree

const Robot = preload("res://scenes/CombatRobot.tscn")
const Facility = preload("res://scripts/TrialFacility.gd")
var view: SubViewport
var stage: Node3D
var camera: Camera3D
var out := "C:/Projects/Steel-Clash/.presentation-build/assets/"

func _initialize() -> void:
	_run.call_deferred()

func setup(width: int, height: int) -> void:
	if is_instance_valid(view):
		root.remove_child(view)
		view.queue_free()
	view = SubViewport.new()
	view.size = Vector2i(width, height)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	stage = Node3D.new()
	view.add_child(stage)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#101922")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a6c2df")
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = env
	stage.add_child(world)
	camera = Camera3D.new()
	camera.fov = 40
	stage.add_child(camera)
	camera.make_current()
	light(Vector3(-4, 6, -5), Color("#dbe9ff"), 4.0, 12)
	light(Vector3(4, 4, 3), Color("#ff8745"), 4.0, 12)
	light(Vector3(-4, 3, 2), Color("#3ed8ef"), 3.0, 12)

func light(at: Vector3, color: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = reach
	stage.add_child(lamp)

func robot(at: Vector3, hp: int, paint: Color) -> Node3D:
	var bot = Robot.instantiate()
	bot.position = at
	bot.max_hp = hp
	bot.armor_color = paint
	bot.show_idle_label = false
	stage.add_child(bot)
	bot.label.hide()
	bot.set_physics_process(false)
	bot.set_process(false)
	return bot

func aim(at: Vector3, target: Vector3) -> void:
	camera.position = at
	camera.look_at(target)

func save_image(name: String) -> void:
	for i in range(12):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := view.get_texture().get_image()
	var status := img.save_png(out + name + ".png")
	print("CAPTURE ", name, " ", status)

func _run() -> void:
	setup(1100, 1300)
	var hero = robot(Vector3.ZERO, 180, Color("#ae563a"))
	hero.rotation.y = -0.22
	aim(Vector3(3.9, 2.4, -7.5), Vector3(0, 1.18, 0))
	await save_image("hero")
	setup(1600, 900)
	robot(Vector3(-3.1, 0, 0), 100, Color(0.68, 0.20, 0.13))
	robot(Vector3(0, 0, 0), 80, Color(0.16, 0.53, 0.62))
	robot(Vector3(3.1, 0, 0), 140, Color(0.62, 0.41, 0.17))
	aim(Vector3(0.3, 2.7, -13.6), Vector3(0, 1.15, 0))
	await save_image("lineup")
	setup(1100, 1300)
	var detail = robot(Vector3.ZERO, 140, Color("#687789"))
	detail.rotation.y = -0.20
	aim(Vector3(3.7, 2.3, -7.4), Vector3(0, 1.15, 0))
	await save_image("detail")
	detail._detach(&"RightArm", detail.right_arm.global_position, Vector3(1, 0.1, 0), 0.0)
	var piece: RigidBody3D = detail.debris[-1]
	piece.freeze = true
	piece.position += Vector3(0.40, 0, -0.10)
	piece.rotation.z = -0.30
	detail._detach(&"ChestPlate", detail.parts[&"ChestPlate"].global_position, Vector3.FORWARD, 0.0)
	var chest: RigidBody3D = detail.debris[-1]
	chest.freeze = true
	chest.position += Vector3(-0.5, 0.20, -0.65)
	await save_image("destruction")
	setup(1600, 900)
	var facility := Facility.new()
	stage.add_child(facility)
	var boss = robot(Vector3(0, 0.02, facility.center(4) - 2.45), 180, Color("#ae563a"))
	boss.rotation.y = PI
	aim(Vector3(6.8, 3.3, facility.center(4) + 6.7), boss.position + Vector3(0, 1.0, 0))
	await save_image("arena")
	aim(Vector3(0, 2.8, facility.center(0) + 6.8), Vector3(0, 1.9, facility.center(0) - 7.0))
	await save_image("preparation")
	setup(1600, 900)
	var level = load("res://scenes/Main.tscn").instantiate()
	stage.add_child(level)
	paused = false
	level.process_mode = Node.PROCESS_MODE_DISABLED
	level.hud.hide()
	level.player.hide()
	for label in level.find_children("*", "Label3D", true, false):
		if label.name == "EnemyLabel":
			label.hide()
	aim(Vector3(-14.5, 3.9, -0.8), Vector3(-11, 1.3, -10.0))
	camera.make_current()
	await save_image("training")
	aim(Vector3(1.0, 3.1, 9.9), Vector3(9.8, 1.2, 6.4))
	await save_image("sandbox_arena")
	quit()
