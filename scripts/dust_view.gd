class_name DustView
extends Node3D
## Bụi bốc lên một lần ở chỗ đá rơi, trôi theo gió rồi tan.

const AMOUNT := 40
const LIFETIME := 1.4
const CLODS := 34
const COLOR := Color("5f4d3a")
## Gió kéo bụi nhanh dần: gia tốc trên mỗi m/s gió.
const WIND_PULL := 0.6

var wind := Vector3.ZERO

var _particles := CPUParticles3D.new()
var _clods := CPUParticles3D.new()


func _init() -> void:
	var fade := Gradient.new()
	fade.set_color(0, Color(COLOR, 0.45))
	fade.set_color(1, Color(COLOR, 0.0))
	_particles.mesh = puff_mesh()
	_particles.amount = AMOUNT
	_particles.lifetime = LIFETIME
	_particles.one_shot = true
	_particles.explosiveness = 0.9
	_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_particles.direction = Vector3.UP
	_particles.spread = 60.0
	_particles.color_ramp = fade
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_particles.emitting = false
	add_child(_particles)
	_build_clods()


## Một hạt bụi hay khói: đốm tròn mờ, luôn quay về camera, màu lấy theo hạt.
static func puff_mesh() -> QuadMesh:
	var puff := GradientTexture2D.new()
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)
	puff.gradient = Gradient.new()
	puff.gradient.set_color(0, Color.WHITE)
	puff.gradient.set_color(1, Color(1, 1, 1, 0))
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	# Không có dòng này thì mọi hạt đều chỉ rộng 1 m.
	material.billboard_keep_scale = true
	material.albedo_texture = puff
	var quad := QuadMesh.new()
	quad.material = material
	return quad


## Cỡ và tốc độ bụi theo bán kính hố.
func burst(at: Vector3, radius: float) -> void:
	_particles.position = at
	_particles.emission_sphere_radius = radius * 0.6
	_particles.initial_velocity_min = radius * 0.5
	_particles.initial_velocity_max = radius * 1.8
	_particles.scale_amount_min = radius * 0.4
	_particles.scale_amount_max = radius * 0.9
	_particles.gravity = wind * WIND_PULL + Vector3.DOWN * 2.0
	_particles.visible = true
	_particles.restart()
	_clods.position = at
	_clods.emission_sphere_radius = radius * 0.4
	_clods.initial_velocity_min = radius * 0.7
	_clods.initial_velocity_max = radius * 1.9
	_clods.scale_amount_min = radius * 0.03
	_clods.scale_amount_max = radius * 0.11
	_clods.visible = true
	_clods.restart()


## Cục đất bắn lên rồi rơi quanh hố, chìm vào đất là mất.
func _build_clods() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = COLOR.darkened(0.25)
	material.roughness = 1.0
	material.metallic_specular = 0.0
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 0.7, 0.85)
	box.material = material
	_clods.mesh = box
	_clods.amount = CLODS
	_clods.lifetime = 1.7
	_clods.one_shot = true
	_clods.explosiveness = 1.0
	_clods.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_clods.direction = Vector3.UP
	_clods.spread = 38.0
	_clods.gravity = Vector3.DOWN * 9.81
	_clods.particle_flag_rotate_y = true
	_clods.angle_max = 360.0
	_clods.angular_velocity_max = 300.0
	_clods.emitting = false
	add_child(_clods)


func clear() -> void:
	_particles.emitting = false
	_particles.visible = false
	_clods.emitting = false
	_clods.visible = false
