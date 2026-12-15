extends Node3D

var spark_mesh := BoxMesh.new()
var smoke_mesh := QuadMesh.new()
var chip_mesh := BoxMesh.new()
var flash_mesh := QuadMesh.new()
var ring_mesh := TorusMesh.new()
var smoke_sources: Dictionary[Node3D, CPUParticles3D] = {}

func _ready() -> void:
	spark_mesh.size = Vector3(0.020, 0.265, 0.020)
	var spark := StandardMaterial3D.new()
	spark.albedo_color = Color.WHITE
	spark.vertex_color_use_as_albedo = true
	spark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark.emission_enabled = true
	spark.emission = Color(1.0, 0.26, 0.045)
	spark.emission_energy_multiplier = 2.6
	spark_mesh.material = spark
	chip_mesh.size = Vector3(0.10, 0.055, 0.084)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.40, 0.47, 0.53)
	steel.metallic = 0.45
	steel.roughness = 0.58
	chip_mesh.material = steel

	flash_mesh.size = Vector2(1.44, 1.44)
	ring_mesh.inner_radius = 0.94
	ring_mesh.outer_radius = 1.0
	ring_mesh.rings = 32
	ring_mesh.ring_segments = 8

	smoke_mesh.size = Vector2(0.72, 0.72)
	var edge := Gradient.new()
	edge.offsets = PackedFloat32Array([0.0, 0.32, 0.73, 1.0])
	edge.colors = PackedColorArray([Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.34), Color(1, 1, 1, 0.08), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = edge
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var smoke := StandardMaterial3D.new()
	smoke.albedo_texture = texture
	smoke.vertex_color_use_as_albedo = true
	smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smoke_mesh.material = smoke

func impact(point: Vector3, direction: Vector3, count: int, dusty: bool,
		destroyed := false, forceful := false) -> void:
	var burst := Node3D.new()
	add_child(burst)
	burst.top_level = true
	burst.global_position = point
	burst.reset_physics_interpolation()
	_contact_glare(burst, direction, forceful or destroyed, destroyed)
	var sparks := _particles(spark_mesh, count, 0.65 if destroyed else 0.42)
	sparks.one_shot = true
	sparks.explosiveness = 0.96
	sparks.direction = (direction + Vector3.UP * 0.48).normalized()
	sparks.spread = 155.0 if destroyed else (95.0 if dusty else 65.0)
	sparks.gravity = Vector3.DOWN * 12.0
	sparks.initial_velocity_min = 2.6
	sparks.initial_velocity_max = 12.0 if destroyed else (9.5 if forceful else 7.2)
	sparks.particle_flag_align_y = true
	sparks.scale_amount_min = 0.45
	sparks.scale_amount_max = 1.22
	sparks.color_ramp = _colors(Color(1.0, 0.96, 0.74), Color(0.92, 0.18, 0.025))
	sparks.scale_amount_curve = _scale_curve(1.0, 0.04)
	burst.add_child(sparks)
	sparks.emitting = true
	if dusty:
		var smoke := _smoke(destroyed)
		smoke.one_shot = true
		smoke.explosiveness = 0.69
		burst.add_child(smoke)
		smoke.emitting = true
		_release_chips(burst, direction, destroyed)
	var cleanup := burst.create_tween()
	cleanup.tween_interval(2.8 if destroyed else (1.7 if dusty else 0.6))
	cleanup.tween_callback(burst.queue_free)

func _contact_glare(burst: Node3D, direction: Vector3, heavy: bool, destroyed: bool) -> void:
	var glow := MeshInstance3D.new()
	glow.mesh = flash_mesh
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.scale = Vector3.ONE * (0.50 if heavy else 0.26)
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.albedo_color = Color(1.0, 0.69, 0.36, 0.83)
	material.albedo_texture = smoke_mesh.material.albedo_texture
	glow.material_override = material
	burst.add_child(glow)
	var blip := glow.create_tween().set_parallel(true).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	blip.tween_property(glow, "scale", Vector3.ONE * (1.38 if heavy else 0.66), 0.15)
	blip.tween_property(material, "albedo_color:a", 0.0, 0.14)
	blip.finished.connect(glow.queue_free)
	if not heavy:
		return
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.56, 0.22)
	light.light_energy = 4.8 if destroyed else 2.8
	light.omni_range = 5.0 if destroyed else 3.2
	light.position = -direction * 0.13
	burst.add_child(light)
	var fade := light.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	fade.tween_property(light, "light_energy", 0.0, 0.30 if destroyed else 0.18)
	fade.finished.connect(light.queue_free)
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = -direction * 0.10
	var normal := direction.normalized() if not direction.is_zero_approx() else Vector3.UP
	var tangent := normal.cross(Vector3.RIGHT if absf(normal.x) < 0.8 else Vector3.UP).normalized()
	ring.basis = Basis(tangent, normal, tangent.cross(normal)).scaled(Vector3.ONE * 0.16)
	var shimmer := material.duplicate() as StandardMaterial3D
	shimmer.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	shimmer.albedo_texture = null
	shimmer.albedo_color.a = 0.51
	ring.material_override = shimmer
	burst.add_child(ring)
	var spread := ring.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	spread.tween_property(ring, "scale", Vector3.ONE * (1.75 if destroyed else 0.67), 0.25)
	spread.tween_property(shimmer, "albedo_color:a", 0.0, 0.20)
	spread.finished.connect(ring.queue_free)

func _release_chips(burst: Node3D, direction: Vector3, destroyed: bool) -> void:
	var chips := _particles(chip_mesh, 21 if destroyed else 7, 0.65)
	chips.one_shot = true
	chips.explosiveness = 0.95
	chips.direction = (direction + Vector3.UP * 0.45).normalized()
	chips.spread = 155.0 if destroyed else 78.0
	chips.gravity = Vector3.DOWN * 14.0
	chips.initial_velocity_min = 1.8
	chips.initial_velocity_max = 6.0 if destroyed else 4.0
	chips.angle_min = -180.0
	chips.angle_max = 180.0
	chips.angular_velocity_min = -540.0
	chips.angular_velocity_max = 540.0
	chips.scale_amount_min = 0.40
	chips.scale_amount_max = 1.18
	chips.scale_amount_curve = _scale_curve(1.0, 0.26)
	burst.add_child(chips)
	chips.emitting = true

func start_smoke(source: MeshInstance3D) -> void:
	if smoke_sources.has(source):
		return
	var smoke := _smoke(false)
	smoke.position = Vector3.UP * source.get_aabb().size.y * 0.35
	source.add_child(smoke)
	smoke.emitting = true
	smoke_sources[source] = smoke

func stop_smoke(source: Node3D) -> void:
	if smoke_sources.has(source):
		var smoke := smoke_sources[source]
		smoke.hide()
		smoke.queue_free()
		smoke_sources.erase(source)

func clear() -> void:
	for source in smoke_sources.keys():
		stop_smoke(source)
	for burst in get_children():
		burst.hide()
		burst.queue_free()

func _smoke(large: bool) -> CPUParticles3D:
	var smoke := _particles(smoke_mesh, 23 if large else 9, 1.95 if large else 1.12)
	smoke.direction = Vector3.UP
	smoke.spread = 46.0 if large else 27.0
	smoke.gravity = Vector3.UP * 0.36
	smoke.initial_velocity_min = 0.25
	smoke.initial_velocity_max = 2.2 if large else 0.90
	smoke.angular_velocity_min = -48.0
	smoke.angular_velocity_max = 48.0
	smoke.scale_amount_min = 0.66 if large else 0.36
	smoke.scale_amount_max = 1.32 if large else 0.57
	smoke.scale_amount_curve = _scale_curve(0.42, 2.6)
	var fade := _colors(Color(0.20, 0.23, 0.28, 0.0), Color(0.43, 0.48, 0.55, 0.0))
	fade.add_point(0.20, Color(0.25, 0.29, 0.34, 0.95))
	smoke.color_ramp = fade
	return smoke

func _particles(mesh: Mesh, count: int, lifetime: float) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.emitting = false
	particles.amount = count
	particles.lifetime = lifetime
	particles.mesh = mesh
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles

func _colors(start: Color, end: Color) -> Gradient:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([start, end])
	return gradient

func _scale_curve(start: float, end: float) -> Curve:
	var curve := Curve.new()
	curve.max_value = maxf(1.0, maxf(start, end))
	curve.add_point(Vector2(0.0, start))
	curve.add_point(Vector2(1.0, end))
	return curve
