extends Node3D

const Geometry = preload("res://scripts/FabricationMesh.gd")
const Metal = preload("res://assets/facility_metal.gdshader")
const RobotVisual = preload("res://scripts/RobotVisual.gd")

var frame := RobotVisual.metal(Color("#303a43"), 0.48, 0.48)
var housing := RobotVisual.metal(Color("#505c65"), 0.48, 0.43)
var steel := RobotVisual.metal(Color("#849197"), 0.64, 0.32)
var inset := RobotVisual.metal(Color("#121921"), 0.20, 0.82)
var yellow := RobotVisual.metal(Color("#c39043"), 0.22, 0.62)
var copper := RobotVisual.metal(Color("#986343"), 0.47, 0.50)
var ice := _emitter(Color("#a5ddff"), 1.50)
var warm := _emitter(Color("#ffd09a"), 1.48)
var teal := _emitter(Color("#62dfef"), 1.38)
var orange := _emitter(Color("#ff9d52"), 1.43)
var fans: Array[Node3D] = []

func _ready() -> void:
	var blockout := get_parent()
	var wall := _metal(Color("#515d69"), 2.1, 0.19)
	for node in blockout.get_children():
		var panel := node.get_node_or_null("Panel") as CSGBox3D
		if panel:
			panel.material = wall
	var ceiling := blockout.get_node("Ceiling") as MeshInstance3D
	ceiling.material_override = _metal(Color("#434c57"), 2.7, 0.30, true)
	var rooms := ["StartZone", "TrainingZone", "LabZone", "ArenaZone"]
	var floor_colors := [Color("#545f65"), Color("#4c6066"), Color("#655c50"), Color("#4c535b")]
	for index in range(rooms.size()):
		var room: Node3D = blockout.get_node(rooms[index])
		var floor: CSGBox3D = room.get_node("Floor")
		floor.material = _metal(floor_colors[index], 1.74, 0.30, true)
	var ring: MeshInstance3D = blockout.get_node("ArenaZone/RingMat")
	ring.material_override = _metal(Color("#626a72"), 1.75, 0.35, true, true)
	_portal(blockout.get_node("TrainingEntry"), teal)
	_portal(blockout.get_node("LabEntry"), orange)
	_portal(blockout.get_node("ArenaEntryNorth"), orange)
	_portal(blockout.get_node("ArenaEntryWest"), orange)
	_control_room()
	_training_hall()
	_test_hall()
	_arena()
	# Colored fills backlight the rooms while the overhead spots define shadows.
	for fill: String in ["StartZone/Fill0", "TrainingZone/Fill1", "LabZone/Fill2", "ArenaZone/Fill3"]:
		var light: OmniLight3D = blockout.get_node(fill)
		light.light_energy = 0.55
		light.omni_attenuation = 1.0

func _process(delta: float) -> void:
	for fan in fans:
		fan.rotate_z(delta * 1.6)

func _control_room() -> void:
	var room := _mount(self, "ControlRoom", Vector3.ZERO)
	_fixture(room, Vector3(-13.1, 4.10, 5.2), Vector3(-13.05, 0.5, 6.2), ice, 2.2, 1.3, true)
	_fixture(room, Vector3(-12.2, 4.12, 2.1), Vector3(-13.4, 0.25, 3.2), warm, 2.0, 1.05)
	_wall_bank(room, Vector3(-9.53, 0, 2.3), PI, teal)
	_wall_bank(room, Vector3(-17.72, 0, 8.2), PI / 2.0, teal)
	_pipe_rack(room, Vector3(-16.55, 3.88, 6.5), 10.5)
	var g := Geometry.new()
	_grate(g, Vector3(-13, 0.026, 5.25), 3.2)
	_grate(g, Vector3(-13, 0.026, 1.18), 4.3)
	g.build(room, "ServiceTrenches")
	_label(room, "ПУНКТ УПРАВЛЕНИЯ", Vector3(-12.88, 4.02, 0.23), 0.0065, Color("#bbced7"))

func _training_hall() -> void:
	var room := _mount(self, "TrainingHall", Vector3.ZERO)
	for x in [-15.1, -10.0, -4.9]:
		_fixture(room, Vector3(x, 4.14, -8.0), Vector3(x, 0.6, -9.45), ice, 2.4, 1.35, x == -10.0)
		_wall_bank(room, Vector3(x, 0, -12.73), 0, teal)
	_pipe_rack(room, Vector3(-16.7, 3.85, -6.5), 10.6)
	var g := Geometry.new()
	_grate(g, Vector3(-10.0, 0.026, -7.0), 12.9)
	g.build(room, "ServiceTrenches")

func _test_hall() -> void:
	var room := _mount(self, "TestHall", Vector3.ZERO)
	for x in [2.0, 8.0, 14.0]:
		_fixture(room, Vector3(x - 0.9, 4.10, -7.5), Vector3(x, 0.6, -9.3), warm, 2.5, 1.55, true)
		_fixture(room, Vector3(x + 1.05, 4.13, -10.75), Vector3(x, 1.10, -9.27), ice, 1.0, 1.0)
		_wall_bank(room, Vector3(x, 0, -12.74), 0, orange)
	var g := Geometry.new()
	_grate(g, Vector3(8, 0.025, -7.12), 15.8)
	for x in [2.0, 8.0, 14.0]:
		for side in [-1, 1]:
			g.box(yellow, Vector3(x + side * 1.74, 0.031, -9.2), Vector3(0.10, 0.012, 2.80), 0.002)
	g.build(room, "TestBayBoundaries")
	_fan(room, Vector3(17.68, 2.08, -6.7), -PI / 2.0)

func _arena() -> void:
	var room := _mount(self, "RingInfrastructure", Vector3.ZERO)
	for x in [-1.4, 5.5, 12.25]:
		_fixture(room, Vector3(x, 4.12, 5.05), Vector3(x + 0.5, 0.7, 7.25), warm, 3.0, 1.58, true)
		_fixture(room, Vector3(x + 0.45, 4.10, 9.18), Vector3(x, 0.6, 7.2), ice, 2.2, 1.25)
	for x in [-4.3, 0.4, 10.5, 15.3]:
		_wall_bank(room, Vector3(x, 0, 12.73), PI, orange)
	for z in [3.0, 7.0, 11.0]:
		_fan(room, Vector3(17.69, 2.22, z), -PI / 2.0)
	_pipe_rack(room, Vector3(16.66, 3.79, 6.5), 11.2)
	var g := Geometry.new()
	for z in [1.73, 12.03]:
		_grate(g, Vector3(5.5, 0.024, z), 19)
	for x in [-3.6, 5.5, 14.6]:
		for z in [2.79, 11.20]:
			for i in range(5):
				g.box(yellow, Vector3(x + (i - 2) * 0.18, 0.031, z), Vector3(0.10, 0.009, 0.30),
					0.002, Vector3(0, -0.57, 0))
	g.build(room, "RingGratesAndMarkings")
	var logo := _label(room, "STEEL CLASH", Vector3(5.5, 0.031, 7.0), 0.012, Color("#8d9496"))
	logo.rotation_degrees = Vector3(-90, -90, 0)

func _portal(portal: Node3D, status: Material) -> void:
	var g := Geometry.new()
	var width: float = portal.get_node("Right").position.x
	for side in [-1, 1]:
		var x := width * float(side)
		g.box(housing, Vector3(x, 0.23, 0), Vector3(0.42, 0.44, 0.70), 0.035)
		g.box(housing, Vector3(x, 2.40, 0), Vector3(0.33, 1.67, 0.60), 0.035)
		for z in [-0.31, 0.31]:
			g.box(inset, Vector3(x, 2.27, z), Vector3(0.252, 1.23, 0.055), 0.018)
			g.box(status, Vector3(x, 2.47, z * 1.12), Vector3(0.055, 0.66, 0.037), 0.009)
			for index in range(3):
				g.box(yellow, Vector3(x, 0.43 + index * 0.14, z * 1.15), Vector3(0.19, 0.071, 0.026),
					0.005, Vector3(0, 0, side * 0.29))
	g.box(housing, Vector3(0, 4.10, 0), Vector3(width * 2.0 + 0.42, 0.18, 0.70), 0.029)
	g.build(portal, "PortalHardware")

func _wall_bank(room: Node3D, at: Vector3, yaw: float, emission: Material) -> void:
	var bank := _mount(room, "WallEquipment", at)
	bank.rotation.y = yaw
	var g := Geometry.new()
	g.box(frame, Vector3(0, 1.52, 0.02), Vector3(2.86, 2.63, 0.19), 0.045)
	g.box(housing, Vector3(0, 1.52, 0.13), Vector3(2.70, 2.46, 0.12), 0.052)
	g.box(inset, Vector3(0, 1.55, 0.20), Vector3(2.53, 1.64, 0.11), 0.040)
	for row in range(7):
		g.box(frame, Vector3(0, 0.89 + 0.206 * row, 0.28), Vector3(2.39, 0.116, 0.105),
			0.017, Vector3(0.36, 0, 0))
	for side in [-1, 1]:
		g.box(steel, Vector3(side * 1.36, 1.52, 0.24), Vector3(0.104, 2.31, 0.15), 0.022)
		g.box(emission, Vector3(side * 0.89, 2.58, 0.24), Vector3(0.28, 0.040, 0.047), 0.008)
		for y in [0.43, 2.67]:
			g.drum(steel, Vector3(side * 1.22, y, 0.222), 0.037, 0.04, Vector3(PI / 2, 0, 0), 6)
	g.build(bank, "VentCassette")

func _fan(room: Node3D, at: Vector3, yaw: float) -> void:
	var fan := _mount(room, "ExtractionFan", at)
	fan.rotation.y = yaw
	var g := Geometry.new()
	var face := Vector3(PI / 2.0, 0, 0)
	g.box(frame, Vector3.ZERO, Vector3(2.46, 2.47, 0.28), 0.061)
	g.drum(steel, Vector3(0, 0, 0.19), 1.10, 0.20, face, 32)
	g.drum(inset, Vector3(0, 0, 0.30), 0.992, 0.12, face, 32)
	g.box(orange, Vector3(0, -1.05, 0.315), Vector3(0.54, 0.041, 0.060), 0.006)
	for i in range(9):
		var height := (i - 4) * 0.205
		var span := 2.0 * sqrt(0.91 * 0.91 - height * height)
		g.box(housing, Vector3(0, height, 0.46), Vector3(span, 0.034, 0.039), 0.009)
	g.build(fan, "GuardAndHousing")
	var rotor := _mount(fan, "Rotor", Vector3(0, 0, 0.395))
	g = Geometry.new()
	g.drum(housing, Vector3.ZERO, 0.25, 0.064, face)
	for blade in range(7):
		var angle := float(blade) * TAU / 7.0
		g.box(steel, Vector3(-0.15, 0.53, 0).rotated(Vector3.BACK, angle),
			Vector3(0.25, 0.70, 0.042), 0.011, Vector3(0.50, 0, angle + 0.4), 0.68)
	g.build(rotor, "Impeller")
	fans.append(rotor)

func _pipe_rack(room: Node3D, at: Vector3, length: float) -> void:
	var rack := _mount(room, "CeilingServices", at)
	var g := Geometry.new()
	for index in range(3):
		var x := index * 0.23
		var a := Vector3(x, 0, -length * 0.5)
		var b := Vector3(x, 0, length * 0.5)
		g.rod(copper if index == 1 else housing, a, b, 0.078)
		for z in [-0.36, 0.0, 0.36]:
			g.drum(steel, Vector3(x, 0, length * z), 0.104, 0.098, Vector3(PI / 2.0, 0, 0))
	for z in [-0.36, 0.0, 0.36]:
		g.box(frame, Vector3(0.23, -0.11, z * length), Vector3(0.78, 0.10, 0.13), 0.014)
		for x in [-0.13, 0.59]:
			g.rod(steel, Vector3(x, -0.13, z * length), Vector3(x, 0.65, z * length), 0.028)
	g.build(rack, "Pipework")

func _fixture(room: Node3D, at: Vector3, target: Vector3, emitter: StandardMaterial3D,
		length: float, strength: float, shadows := false) -> void:
	var g := Geometry.new()
	g.box(frame, at, Vector3(length + 0.28, 0.19, 0.48), 0.037)
	g.box(housing, at - Vector3.UP * 0.082, Vector3(length + 0.12, 0.105, 0.36), 0.022)
	for z in [-0.10, 0.10]:
		g.box(emitter, at + Vector3(0, -0.14, z), Vector3(length, 0.030, 0.096), 0.008)
	for x in [-length * 0.41, length * 0.41]:
		g.box(frame, at + Vector3(x, 0.19, 0), Vector3(0.14, 0.40, 0.19), 0.016)
	g.build(room, "OverheadFixture").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spot := SpotLight3D.new()
	room.add_child(spot)
	spot.position = at - Vector3.UP * 0.17
	spot.look_at(target, Vector3.UP)
	spot.light_color = emitter.albedo_color
	spot.light_energy = strength
	spot.spot_range = 9.0
	spot.spot_angle = 51.0
	spot.spot_angle_attenuation = 0.75
	spot.spot_attenuation = 0.83
	spot.shadow_enabled = shadows
	spot.shadow_bias = 0.10

func _grate(g: Geometry, at: Vector3, length: float) -> void:
	g.box(inset, at, Vector3(length, 0.015, 0.44), 0.002)
	for side in [-1, 1]:
		g.box(steel, at + Vector3(0, 0.009, side * 0.206), Vector3(length, 0.013, 0.041), 0.002)
	var slats := floori(length / 0.15)
	for index in range(slats):
		var x := (index + 0.5) * length / slats - length * 0.5
		g.box(housing, at + Vector3(x, 0.007, 0), Vector3(0.052, 0.022, 0.39), 0.003)

func _mount(parent: Node3D, node_name: String, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	node.position = at
	parent.add_child(node)
	return node

func _label(parent: Node3D, value: String, at: Vector3, pixels: float, tint: Color) -> Label3D:
	var label := Label3D.new()
	label.text = value
	label.position = at
	label.font_size = 58
	label.pixel_size = pixels
	label.outline_size = 0
	label.modulate = tint
	parent.add_child(label)
	return label

func _emitter(color: Color, strength: float) -> StandardMaterial3D:
	var material := RobotVisual.metal(color, 0.05, 0.37)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = strength
	return material

func _metal(color: Color, grid_size: float, metalness: float, deck := false, grip := false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Metal
	material.set_shader_parameter("base_color", color)
	material.set_shader_parameter("grid_size", grid_size)
	material.set_shader_parameter("metalness", metalness)
	material.set_shader_parameter("deck", deck)
	material.set_shader_parameter("grip", grip)
	return material
