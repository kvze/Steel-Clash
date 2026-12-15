extends Node3D

const Geometry = preload("res://scripts/FabricationMesh.gd")
const RobotVisual = preload("res://scripts/RobotVisual.gd")
const Metal = preload("res://assets/facility_metal.gdshader")
const LightShaft = preload("res://assets/arena_light_shaft.gdshader")
const ROOM_LENGTH := 18.0
const ROOM_NAMES := ["ЗОНА ПОДГОТОВКИ", "ИСПЫТАНИЕ ТЕХНИКИ", "ИСПЫТАНИЕ РАЗРУШЕНИЙ",
	"ЗОНА ВОССТАНОВЛЕНИЯ", "ФИНАЛЬНАЯ АРЕНА", "ВЫДАЧА НАГРАДЫ"]
const ACCENTS := [Color("#47d9ec"), Color("#75c7ff"), Color("#ff9d59"),
	Color("#6de9b0"), Color("#ffb44d"), Color("#efd181")]
const LOCKED := Color("#ce553e")
const OPEN := Color("#67e8a4")

class Gate extends Node3D:
	var door: StaticBody3D
	var collider: CollisionShape3D
	var light: StandardMaterial3D
	var sign_text: Label3D
	var motion: Tween
	var opened := false

	func set_open(value: bool, instant := false) -> void:
		if motion and motion.is_valid():
			motion.kill()
		opened = value
		sign_text.text = "ПРОХОД ОТКРЫТ" if opened else "ЗАБЛОКИРОВАНО"
		sign_text.modulate = OPEN if opened else LOCKED
		light.albedo_color = sign_text.modulate
		light.emission = sign_text.modulate
		var height := 4.1 if opened else 0.0
		if instant:
			door.position.y = height
			collider.disabled = opened
			return
		if not opened:
			door.position.y = 0.0
			collider.disabled = false
			return
		collider.disabled = false
		motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		motion.tween_property(door, "position:y", height, 0.78)
		motion.tween_callback(func(): collider.disabled = true)

var gates: Array[Gate] = []
var terminal: Node3D
var station: Node3D
var reward: Node3D
var reward_lid: Node3D
var lid_motion: Tween
var batteries: Array[Node3D] = []
var battery_cores: Array[Node3D] = []
var station_light: StandardMaterial3D
var clock := 0.0
var steel := RobotVisual.metal(Color("#677781"), 0.35, 0.49)
var frame := RobotVisual.metal(Color("#252d37"), 0.28, 0.64)
var inset := RobotVisual.metal(Color("#131a22"), 0.12, 0.77)
var paint := RobotVisual.metal(Color("#a6753b"), 0.13, 0.69)
var wall := _metal(Color("#384552"), false)
var deck := _metal(Color("#39434b"), true)

func _ready() -> void:
	for index in ROOM_NAMES.size():
		_build_room(index)
		if index < ROOM_NAMES.size() - 1:
			_build_gate(index)
	_solid(self, Vector3(0, 3.2, 9.0), Vector3(20, 6.4, 0.5), wall)
	_solid(self, Vector3(0, 3.2, center(5) - 9.0), Vector3(20, 6.4, 0.5), wall)
	_build_terminal()
	_build_workcell(1, -2.2)
	_build_workcell(2, -2.6)
	_build_station()
	_build_ring()
	_build_reward()
	_build_battery(Vector3(3.2, 0, center(1) - 4.4))
	_build_battery(Vector3(-5.3, 0, center(4) + 3.0))

func center(index: int) -> float:
	return -ROOM_LENGTH * index

func reset_props() -> void:
	for gate in gates:
		gate.set_open(false, true)
	if lid_motion and lid_motion.is_valid():
		lid_motion.kill()
	reward_lid.rotation.x = 0.0
	for battery in batteries:
		battery.show()
	set_repair_glow(0.0)

func set_repair_glow(progress: float) -> void:
	station_light.emission_energy_multiplier = 0.65 + progress * 2.8

func open_reward() -> void:
	lid_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	lid_motion.tween_property(reward_lid, "rotation:x", -1.65, 0.52).set_trans(Tween.TRANS_CUBIC)

func _process(delta: float) -> void:
	clock += delta
	for core in battery_cores:
		core.position.y = 0.79 + sin(clock * 2.75) * 0.095
		core.rotation.y = clock * 1.65

func _build_room(index: int) -> void:
	var z := center(index)
	var room := _mount(self, "Room%02d" % (index + 1), Vector3(0, 0, z))
	var accent: Color = ACCENTS[index]
	var strip := _emitter(accent, 0.85)
	var sign_color := accent.lightened(0.25)
	_solid(room, Vector3(0, -0.24, 0), Vector3(20, 0.48, ROOM_LENGTH), deck)
	_solid(room, Vector3(0, 6.65, 0), Vector3(20, 0.55, ROOM_LENGTH), inset)
	var g := Geometry.new()
	for side: int in [-1, 1]:
		var x := 9.85 * side
		_solid(room, Vector3(x, 3.2, 0), Vector3(0.50, 6.4, ROOM_LENGTH), wall)
		for row in range(-2, 3):
			var q := row * 3.5
			g.box(frame, Vector3(x - side * 0.43, 3.15, q), Vector3(0.44, 6.2, 0.36), 0.045)
			g.box(steel, Vector3(x - side * 0.59, 0.96, q), Vector3(0.29, 1.75, 0.55))
			g.box(inset, Vector3(x - side * 0.28, 3.38, q + 1.43), Vector3(0.17, 1.8, 2.32))
			for slot in range(5):
				g.box(frame, Vector3(x - side * 0.39, 2.82 + slot * 0.18, q + 1.43),
					Vector3(0.09, 0.053, 1.8), 0.01)
		for y: float in [0.26, 4.42, 4.66]:
			g.rod(steel if y == 4.42 else frame,
				Vector3(x - side * 0.5, y, -8.7), Vector3(x - side * 0.5, y, 8.7), 0.078)
		for q: float in [-6.0, -3.0, 0.0, 3.0, 6.0]:
			g.box(strip, Vector3(2.28 * side, 0.017, q), Vector3(0.055, 0.022, 1.7), 0.006)
		g.box(frame, Vector3(6.6 * side, 5.85, 0), Vector3(0.55, 0.43, 17.7))
		g.box(strip, Vector3(6.6 * side, 5.61, 0), Vector3(0.11, 0.038, 14.5), 0.008)
	for q: float in [-6.7, 0.0, 6.7]:
		g.box(frame, Vector3(0, 5.98, q), Vector3(19.2, 0.37, 0.36))
		g.box(inset, Vector3(0, 0.005, q), Vector3(19.0, 0.012, 0.12), 0.003)
	g.build(room, "ConduitAndPanels")
	if index != 4:
		_spot(room, Vector3(-3.8, 5.72, 1.7), Vector3(0, 0.5, -2.0), accent.lerp(Color.WHITE, 0.60), 2.9, 52.0)
		_spot(room, Vector3(5.1, 5.8, -5.3), Vector3(0, 0.0, -6.0), accent, 1.0, 58.0)
		_spot(room, Vector3(4.5, 5.6, 6.8), Vector3(0.0, 1.1, 4.0), Color("#8ab4e2"), 0.82, 58.0)
	var sign_mesh := Geometry.new()
	sign_mesh.box(inset, Vector3(0, 4.68, -8.35), Vector3(9.4, 0.96, 0.28), 0.08)
	sign_mesh.box(strip, Vector3(0, 4.22, -8.18), Vector3(8.7, 0.045, 0.06), 0.008)
	sign_mesh.build(room, "SectorSign")
	_label(room, "%02d   /   %s" % [index + 1, ROOM_NAMES[index]], Vector3(0, 4.68, -8.19),
		sign_color, 0.011)

func _build_gate(index: int) -> void:
	var gate := Gate.new()
	gate.name = "Gate%02d" % (index + 1)
	gate.position.z = center(index) - 9.0
	add_child(gate)
	gates.append(gate)
	for side in [-1, 1]:
		_solid(gate, Vector3(side * 6.0, 3.2, 0), Vector3(8.1, 6.4, 0.54), wall)
	_solid(gate, Vector3(0, 5.22, 0), Vector3(4.0, 2.46, 0.62), wall)
	gate.light = _emitter(LOCKED, 1.15)
	var g := Geometry.new()
	for side in [-1, 1]:
		g.box(steel, Vector3(side * 2.04, 1.99, 0), Vector3(0.37, 3.98, 0.94), 0.075)
		g.box(inset, Vector3(side * 2.31, 1.99, 0.19), Vector3(0.29, 3.98, 0.92))
		for front in [-1.0, 1.0]:
			g.box(gate.light, Vector3(side * 2.29, 2.04, front * 0.67), Vector3(0.09, 3.30, 0.04), 0.014)
		g.box(inset, Vector3(side * 5.9, 1.24, 0.30), Vector3(5.9, 1.52, 0.16))
		for n in range(6):
			g.box(frame, Vector3(side * 5.9, 0.70 + n * 0.20, 0.41), Vector3(5.8, 0.095, 0.08))
	g.box(gate.light, Vector3(0, 3.85, 0.55), Vector3(3.51, 0.045, 0.13), 0.012)
	g.build(gate, "GateFrame")
	gate.sign_text = _label(gate, "", Vector3(0, 3.57, 0.53), LOCKED, 0.0056)
	gate.door = _solid(gate, Vector3.ZERO, Vector3(3.92, 3.94, 0.30), null, Vector3.UP * 1.97)
	gate.collider = gate.door.get_child(0)
	var shutter := Geometry.new()
	for slat in range(8):
		var y := 0.25 + slat * 0.49
		shutter.box(frame, Vector3(0, y, 0), Vector3(3.91, 0.47, 0.30), 0.038)
		shutter.box(steel, Vector3(0, y - 0.13, 0.14), Vector3(3.78, 0.073, 0.055), 0.013)
	for n in range(9):
		shutter.box(paint if n % 2 == 0 else inset, Vector3((n - 4) * 0.40, 1.54, 0.167),
			Vector3(0.33, 0.15, 0.02), 0.008, Vector3(0, 0, -0.36))
	shutter.build(gate.door, "Shutter")
	gate.set_open(false, true)

func _build_terminal() -> void:
	var cyan := _emitter(ACCENTS[0], 1.2)
	terminal = _solid(self, Vector3(0, 0, -3.5), Vector3(1.43, 1.4, 0.85), null, Vector3.UP * 0.7)
	var g := Geometry.new()
	g.box(frame, Vector3(0, 0.12, 0), Vector3(1.58, 0.24, 1.11))
	g.box(steel, Vector3(0, 0.67, -0.05), Vector3(1.07, 1.15, 0.71), 0.11)
	g.box(inset, Vector3(0, 1.30, 0.03), Vector3(1.56, 0.84, 0.20), 0.08, Vector3(-0.26, 0, 0))
	g.box(cyan, Vector3(0, 1.36, 0.149), Vector3(1.30, 0.47, 0.05), 0.03, Vector3(-0.26, 0, 0))
	g.box(frame, Vector3(0, 1.04, 0.32), Vector3(1.35, 0.12, 0.42))
	for key in range(5):
		g.box(cyan, Vector3((key - 2) * 0.16, 1.113, 0.43), Vector3(0.10, 0.026, 0.078), 0.006)
	g.build(terminal, "Console")
	_label(terminal, "ТЕРМИНАЛ", Vector3(0, 1.94, 0.1), ACCENTS[0], 0.005)
	for side in [-1, 1]:
		var rack := _solid(self, Vector3(side * 5.8, 1.22, -4.7), Vector3(2.14, 2.44, 1.0), null)
		var cabinet := Geometry.new()
		cabinet.box(frame, Vector3.ZERO, Vector3(2.14, 2.44, 1.00), 0.10)
		cabinet.box(inset, Vector3(0, 0, 0.52), Vector3(1.86, 2.11, 0.16))
		for slot in range(7):
			var y := (slot - 3) * 0.277
			cabinet.box(steel, Vector3(-0.15, y, 0.61), Vector3(1.44, 0.17, 0.07), 0.012)
			cabinet.box(cyan, Vector3(0.62, y, 0.62), Vector3(0.12, 0.037, 0.04), 0.008)
		cabinet.build(rack, "DiagnosticsRack")

func _build_workcell(index: int, depth: float) -> void:
	var cell := _mount(self, "Workcell%02d" % index, Vector3(0, 0, center(index) + depth))
	var accent := _emitter(ACCENTS[index], 0.73)
	var g := Geometry.new()
	if index == 1:
		g.drum(frame, Vector3.UP * 0.011, 2.37, 0.028, Vector3.ZERO, 48)
		for side in [-1, 1]:
			g.box(accent, Vector3(side * 1.99, 0.038, 0), Vector3(0.078, 0.015, 1.40), 0.003)
		_ring_mark(cell, 2.14, Vector3.UP * 0.040, steel)
	else:
		g.box(inset, Vector3.UP * 0.012, Vector3(6.7, 0.035, 4.52), 0.007)
		for side in [-1, 1]:
			for index_strip in range(8):
				g.box(paint, Vector3(side * 2.78, 0.042, (index_strip - 3.5) * 0.49),
					Vector3(0.68, 0.013, 0.22), 0.003, Vector3(0, -0.43, 0))
			var p := Vector3(side * 2.91, 0, -1.65)
			_solid(cell, p + Vector3.UP * 0.77, Vector3(0.60, 1.54, 0.69), null)
			g.box(frame, p + Vector3.UP * 0.77, Vector3(0.60, 1.54, 0.69), 0.07)
			g.box(accent, p + Vector3.UP * 1.59, Vector3(0.38, 0.078, 0.41), 0.018)
		g.rod(steel, Vector3(-2.87, 0.15, -1.65), Vector3(2.87, 0.15, -1.65), 0.08)
	g.build(cell, "CalibrationBay")

func _build_station() -> void:
	station = _mount(self, "RepairStation", Vector3(0, 0, center(3)))
	station_light = _emitter(ACCENTS[3], 0.65)
	var g := Geometry.new()
	g.drum(inset, Vector3(0, 0.012, 0), 2.15, 0.028, Vector3.ZERO, 48)
	for side in [-1, 1]:
		_solid(station, Vector3(side * 2.08, 1.57, -0.48), Vector3(0.52, 3.14, 0.98), null)
		g.box(frame, Vector3(side * 2.08, 1.55, -0.48), Vector3(0.57, 3.10, 1.05), 0.10)
		g.box(station_light, Vector3(side * 2.08, 1.68, 0.057), Vector3(0.15, 2.45, 0.05))
		g.rod(steel, Vector3(side * 2.08, 2.38, 0.0), Vector3(side * 1.54, 1.60, 0.49), 0.11)
		g.box(steel, Vector3(side * 1.48, 1.57, 0.51), Vector3(0.28, 0.34, 0.51))
	g.box(frame, Vector3(0, 3.08, -0.48), Vector3(4.5, 0.55, 1.08), 0.10)
	g.box(station_light, Vector3(0, 2.86, 0.02), Vector3(3.7, 0.09, 0.08))
	g.build(station, "ServiceGantry")
	_ring_mark(station, 1.78, Vector3(0, 0.031, 0), station_light)
	_label(station, "РЕМОНТНАЯ СТАНЦИЯ", Vector3(0, 3.12, 0.09), ACCENTS[3], 0.006)

func _build_battery(at: Vector3) -> void:
	var prop := _mount(self, "Battery%02d" % (batteries.size() + 1), at)
	batteries.append(prop)
	var neon := _emitter(Color("#68f8dc"), 1.4)
	var base := Geometry.new()
	base.drum(inset, Vector3(0, 0.047, 0), 0.49, 0.094)
	base.drum(neon, Vector3(0, 0.10, 0), 0.34, 0.024)
	base.build(prop, "ChargingDock")
	var core := _mount(prop, "Cell", Vector3.UP * 0.8)
	battery_cores.append(core)
	var g := Geometry.new()
	g.drum(neon, Vector3.ZERO, 0.19, 0.51)
	for y in [-0.29, 0.29]:
		g.drum(steel, Vector3.UP * y, 0.27, 0.10)
	for n in range(4):
		var a := TAU * n / 4.0
		g.box(frame, Vector3(cos(a) * 0.19, 0, sin(a) * 0.19), Vector3(0.10, 0.48, 0.09))
	g.build(core, "EnergyCell")
	var caption := _label(prop, "+45 ЭНЕРГИИ", Vector3.UP * 1.37, Color("#68f8dc"), 0.0044)
	caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED

func _build_ring() -> void:
	var ring := _mount(self, "MainRing", Vector3(0, 0, center(4)))
	var white := _emitter(Color("#cfdfeb"), 0.62)
	var amber := _emitter(ACCENTS[4], 0.95)
	var g := Geometry.new()
	g.box(_metal(Color("#505b66"), true), Vector3(0, 0.007, 0), Vector3(13.6, 0.014, 12.5), 0.004)
	for side in [-1, 1]:
		g.box(white, Vector3(side * 6.7, 0.023, 0), Vector3(0.08, 0.021, 12.4), 0.006)
		g.box(white, Vector3(0, 0.023, side * 6.18), Vector3(13.45, 0.021, 0.08), 0.006)
		for end in [-1, 1]:
			var corner := Vector3(side * 6.72, 0, end * 6.22)
			_solid(ring, corner + Vector3.UP * 0.86, Vector3(0.39, 1.72, 0.39), null)
			g.box(frame, corner + Vector3.UP * 0.84, Vector3(0.38, 1.68, 0.38), 0.055)
			g.box(amber, corner + Vector3.UP * 1.73, Vector3(0.35, 0.08, 0.35), 0.017)
		for row in range(3):
			var y := 0.52 + row * 0.29
			g.rod(steel, Vector3(side * 6.72, y, -6.18), Vector3(side * 6.72, y, 6.18), 0.037)
		for n in range(6):
			g.box(amber, Vector3(side * 5.93, 0.023, (n - 2.5) * 0.32), Vector3(0.53, 0.020, 0.13),
				0.004, Vector3(0, side * 0.19, 0))
	g.build(ring, "DeckAndRopes")
	_ring_mark(ring, 2.53, Vector3(0, 0.027, 0), white)
	var truss := Geometry.new()
	for x in [-4.6, 4.6]:
		truss.rod(steel, Vector3(x, 5.83, -5.9), Vector3(x, 5.83, 5.9), 0.10)
		for z in [-4.1, 4.1]:
			truss.box(frame, Vector3(x, 5.70, z), Vector3(1.24, 0.34, 0.75), 0.08)
			truss.box(white, Vector3(x, 5.51, z), Vector3(1.08, 0.064, 0.48), 0.025)
			var color := Color("#ffe4c1") if z > 0 else Color("#bcdeff")
			var source := Vector3(x, 5.43, z)
			var focus := Vector3(x * 0.38, 0.1, z * 0.20)
			_spot(ring, source, focus, color, 3.7, 42.0, x < 0.0)
			_light_shaft(ring, source, focus, color, x < 0.0)
	truss.build(ring, "LightingRig")

func _build_reward() -> void:
	var gold := _emitter(ACCENTS[5], 0.84)
	reward = _solid(self, Vector3(0, 0, center(5) - 2.35), Vector3(1.95, 1.02, 1.10), null, Vector3.UP * 0.51)
	var g := Geometry.new()
	g.box(steel, Vector3(0, 0.23, 0), Vector3(1.91, 0.44, 1.10), 0.07)
	g.box(inset, Vector3(0, 0.49, 0), Vector3(1.79, 0.19, 1.05), 0.045)
	for side in [-1, 1]:
		g.box(paint, Vector3(side * 0.67, 0.32, 0.46), Vector3(0.21, 0.60, 0.18), 0.023)
	g.box(gold, Vector3(0, 0.41, 0.56), Vector3(0.45, 0.11, 0.039), 0.015)
	for n in range(9):
		g.drum(paint, Vector3(((n % 3) - 1) * 0.34, 0.59 + (n % 2) * 0.05,
			(floorf(n / 3.0) - 1) * 0.20), 0.12, 0.045, Vector3(0.13, 0.0, n * 0.053))
	g.build(reward, "CaseBase")
	reward_lid = _mount(reward, "Hinge", Vector3(0, 0.71, -0.52))
	var lid := Geometry.new()
	lid.box(frame, Vector3(0, 0.068, 0.53), Vector3(1.95, 0.29, 1.08), 0.072)
	lid.box(paint, Vector3(0, 0.21, 0.55), Vector3(1.65, 0.045, 0.72), 0.022)
	lid.build(reward_lid, "Lid")
	_label(reward, "КОНТЕЙНЕР НАГРАДЫ", Vector3(0, 1.49, 0), ACCENTS[5], 0.0056)
	for side in [-1, 1]:
		var vault := _solid(self, Vector3(side * 5.1, 1.20, center(5) - 4.8),
			Vector3(2.60, 2.40, 1.30), null)
		var g_vault := Geometry.new()
		g_vault.box(frame, Vector3.ZERO, Vector3(2.60, 2.40, 1.30), 0.13)
		for bay in range(3):
			var y := (bay - 1) * 0.70
			g_vault.box(steel, Vector3(0, y, 0.68), Vector3(2.27, 0.56, 0.13), 0.045)
			g_vault.box(inset, Vector3(0, y, 0.76), Vector3(0.74, 0.15, 0.076), 0.022)
			g_vault.box(gold, Vector3(0.92, y, 0.76), Vector3(0.095, 0.095, 0.055), 0.018)
		g_vault.build(vault, "StorageDrawers")

func _light_shaft(parent: Node3D, source: Vector3, focus: Vector3, color: Color, prominent: bool) -> void:
	var beam := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	var direction := focus - source
	cone.height = direction.length()
	cone.top_radius = 0.27
	cone.bottom_radius = 2.3
	cone.cap_top = false
	cone.cap_bottom = false
	beam.mesh = cone
	var haze := ShaderMaterial.new()
	haze.shader = LightShaft
	haze.set_shader_parameter("tint", Color(color, 0.13 if prominent else 0.08))
	beam.material_override = haze
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.transform = Transform3D(Basis(Quaternion(Vector3.UP, -direction.normalized())), source.lerp(focus, 0.5))
	parent.add_child(beam)

func _ring_mark(parent: Node3D, radius: float, at: Vector3, material: Material) -> void:
	var mark := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.028
	torus.outer_radius = radius + 0.028
	torus.rings = 64
	torus.ring_segments = 8
	mark.mesh = torus
	mark.material_override = material
	mark.position = at
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mark)

func _solid(parent: Node3D, at: Vector3, size: Vector3, material: Material,
		offset := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var hitbox := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	hitbox.shape = shape
	hitbox.position = offset
	body.add_child(hitbox)
	if material:
		var mesh := BoxMesh.new()
		mesh.size = size
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.material_override = material
		instance.position = offset
		body.add_child(instance)
	parent.add_child(body)
	return body

func _mount(parent: Node3D, node_name: String, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	node.position = at
	parent.add_child(node)
	return node

func _label(parent: Node3D, caption: String, at: Vector3, color: Color, pixels: float) -> Label3D:
	var label := Label3D.new()
	label.text = caption
	label.position = at
	label.modulate = color
	label.font_size = 44
	label.outline_size = 6
	label.pixel_size = pixels
	parent.add_child(label)
	return label

func _spot(parent: Node3D, at: Vector3, target: Vector3, color: Color,
		energy: float, angle: float, shadows := false) -> void:
	var light := SpotLight3D.new()
	parent.add_child(light)
	light.position = at
	light.look_at(parent.to_global(target))
	light.light_color = color
	light.light_energy = energy
	light.spot_range = 13.0
	light.spot_angle = angle
	light.spot_attenuation = 0.88
	light.spot_angle_attenuation = 1.2
	light.shadow_enabled = shadows
	light.shadow_bias = 0.07

func _emitter(color: Color, strength: float) -> StandardMaterial3D:
	var material := RobotVisual.metal(color, 0.10, 0.43)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = strength
	return material

func _metal(color: Color, is_deck: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Metal
	material.set_shader_parameter("base_color", color)
	material.set_shader_parameter("metalness", 0.28)
	material.set_shader_parameter("grid_size", 0.83 if is_deck else 0.96)
	material.set_shader_parameter("deck", is_deck)
	return material
