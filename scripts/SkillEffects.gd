extends Node3D

var ring_mesh := TorusMesh.new()

func _init() -> void:
	ring_mesh.inner_radius = 0.94
	ring_mesh.outer_radius = 1.0
	ring_mesh.rings = 40
	ring_mesh.ring_segments = 8

func clear() -> void:
	for effect in get_children():
		effect.hide()
		effect.queue_free()

func attack(kind: String, color: Color, index: int, reach: float) -> void:
	match kind:
		"power_strike":
			_ring(color, Vector3(-0.35, 1.36, -0.75), Vector3(0.0, 1.36, -reach),
				0.27, 0.94, 0.30, true)
			_ring(color.lightened(0.55), Vector3(-0.35, 1.36, -0.95), Vector3(0.0, 1.36, -reach * 0.75),
				0.15, 0.58, 0.21, true)
		"rapid_strikes":
			var side := -0.40 if index % 2 == 0 else 0.40
			_ring(color, Vector3(side, 1.37, -0.90), Vector3(side * 0.25, 1.42, -reach),
				0.18, 0.49, 0.20, true)
		"spin_strike":
			var center := Vector3.UP * 0.95
			_ring(color, center, center, 0.60, reach, 0.34)
			_ring(color.lightened(0.6), center + Vector3.UP * 0.16, center + Vector3.UP * 0.24,
				0.73, reach * 0.9, 0.28)

func reinforce(color: Color, duration: float) -> void:
	var shell := SphereMesh.new()
	shell.radius = 1.26
	shell.height = 2.85
	var shield := _effect(shell, color, 0.14, Vector3.UP * 1.25)
	shield.scale = Vector3(0.72, 0.9, 0.72)
	var tween := shield.create_tween()
	tween.tween_property(shield, "scale", Vector3.ONE, 0.18)
	tween.tween_interval(duration - 0.50)
	tween.tween_property(shield.material_override, "albedo_color:a", 0.0, 0.32)
	tween.finished.connect(shield.queue_free)
	_ring(color, Vector3.UP * 0.28, Vector3.UP * 1.85, 0.69, 1.31, 0.57)

func recharge(color: Color) -> void:
	for i in range(3):
		var height := 0.16 + 0.35 * i
		_ring(color.lightened(0.15 * i), Vector3(0.0, height, -0.23),
			Vector3(0.0, height + 1.24, -0.23), 1.18, 0.57, 0.54 + 0.07 * i)

func _ring(color: Color, from: Vector3, to: Vector3, start_radius: float, end_radius: float,
		duration: float, forward := false) -> void:
	var ring := _effect(ring_mesh, color, 0.88, from)
	if forward:
		ring.rotation.x = PI * 0.5
	ring.scale = Vector3.ONE * start_radius
	var tween := ring.create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3.ONE * end_radius, duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(ring, "position", to, duration)
	tween.tween_property(ring.material_override, "albedo_color:a", 0.0, duration).set_delay(0.035)
	tween.finished.connect(ring.queue_free)

func _effect(mesh: Mesh, color: Color, opacity: float, at: Vector3) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color, opacity)
	var effect := MeshInstance3D.new()
	effect.mesh = mesh
	effect.material_override = material
	effect.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	effect.position = at
	add_child(effect)
	return effect
