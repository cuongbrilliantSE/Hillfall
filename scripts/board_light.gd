class_name BoardLight
extends Node3D
## Nắng chiều dịu, trời hoàng hôn, sương nhẹ, mây ở mép bàn và viền tối bốn góc màn hình.
## Mức Thấp bỏ bóng, mây và viền tối.

const SUN := Color("ffe6c6")
const SUN_ENERGY := 1.5
## Nắng chiếu ngang bàn để hai phe được sáng như nhau: góc cao, rồi hướng.
const SUN_ANGLE := Vector3(-36, 172, 0)
const SHADOW_DISTANCE := 450.0
const AMBIENT := Color("9fb0bd")
const AMBIENT_ENERGY := 0.72
## Màu cả cảnh bớt rực, sáng tối tách nhau hơn một chút.
const SATURATION := 0.88
const CONTRAST := 1.05
## Trời đủ tối để chấm ngắm màu trắng vẫn nổi.
const SKY_TOP := Color("3c4a58")
const SKY_LOW := Color("877460")
const FOG := Color("726c5e")
## Sương dày hơn 0,0005 thì máy địch ở xa mờ hẳn.
const FOG_DENSITY := 0.00048

## Mây nằm giữa mặt bàn gỗ và mép khung, thấp hơn mọi thứ trên bàn, nên từ góc nào cũng không che được gì.
const CLOUD_TONE := Color("b5a78c")
const CLOUD_DENSITY := 0.24
const CLOUD_HEIGHTS: Array[float] = [-8.0, -5.0, -2.0]
## Cách bàn, mét: bắt đầu có mây, dày nhất, bắt đầu tan, hết hẳn.
const CLOUD_REACH := Vector4(13, 45, 80, 170)
const CLOUD_DRIFT := Vector2(1.6, 0.5)
const CLOUD_SHADER := preload("res://shaders/clouds.gdshader")

const VIGNETTE := Color("080806")
const VIGNETTE_STRENGTH := 0.6
const VIGNETTE_SPAN := Vector2(0.36, 0.85)
const VIGNETTE_SHADER := preload("res://shaders/vignette.gdshader")

var _sun := DirectionalLight3D.new()
var _clouds := Node3D.new()
var _vignette := CanvasLayer.new()


func _init() -> void:
	var world := WorldEnvironment.new()
	world.environment = _environment()
	add_child(world)
	_sun.light_color = SUN
	_sun.light_energy = SUN_ENERGY
	_sun.rotation_degrees = SUN_ANGLE
	_sun.directional_shadow_max_distance = SHADOW_DISTANCE
	add_child(_sun)
	_build_clouds()
	add_child(_clouds)
	_build_vignette()
	add_child(_vignette)


## Gọi lại lúc nào cũng được, kể cả giữa trận.
func setup(high: bool) -> void:
	_sun.shadow_enabled = high
	_clouds.visible = high
	_vignette.visible = high


func clouds_shown() -> bool:
	return _clouds.visible


func vignette_shown() -> bool:
	return _vignette.visible


## Hộp bao của từng tấm mây.
func cloud_boxes() -> Array[AABB]:
	var boxes: Array[AABB] = []
	for sheet: MeshInstance3D in _clouds.get_children():
		boxes.append(sheet.transform * sheet.mesh.get_aabb())
	return boxes


static func _environment() -> Environment:
	var environment := Environment.new()
	var paint := ProceduralSkyMaterial.new()
	paint.sky_top_color = SKY_TOP
	paint.sky_horizon_color = SKY_LOW
	paint.sky_curve = 0.12
	paint.ground_horizon_color = SKY_LOW
	# Mặt bàn tan dần vào đúng màu này ở xa, nên không thấy mép bàn.
	paint.ground_bottom_color = SKY_LOW
	var sky := Sky.new()
	sky.sky_material = paint
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = AMBIENT
	environment.ambient_light_energy = AMBIENT_ENERGY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.adjustment_enabled = true
	environment.adjustment_saturation = SATURATION
	environment.adjustment_contrast = CONTRAST
	environment.fog_enabled = true
	environment.fog_light_color = FOG
	environment.fog_density = FOG_DENSITY
	environment.fog_sky_affect = 0.0
	return environment


## Nằm dưới giao diện, trên cảnh 3D, và không chặn chuột.
func _build_vignette() -> void:
	var material := ShaderMaterial.new()
	material.shader = VIGNETTE_SHADER
	material.set_shader_parameter("shade", VIGNETTE)
	material.set_shader_parameter("strength", VIGNETTE_STRENGTH)
	material.set_shader_parameter("span", VIGNETTE_SPAN)
	var sheet := ColorRect.new()
	sheet.material = material
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.layer = -1
	_vignette.add_child(sheet)


## Mỗi tầng bốn tấm, ghép thành vòng quanh bàn.
func _build_clouds() -> void:
	var board := Rect2(0, 0, TerrainField.SIZE_X - 1, TerrainField.SIZE_Z - 1)
	var inner := board.grow(CLOUD_REACH.x)
	var outer := board.grow(CLOUD_REACH.w)
	var side := CLOUD_REACH.w - CLOUD_REACH.x
	var strips: Array[Rect2] = [
		Rect2(outer.position, Vector2(outer.size.x, side)),
		Rect2(outer.position.x, inner.end.y, outer.size.x, side),
		Rect2(outer.position.x, inner.position.y, side, inner.size.y),
		Rect2(inner.end.x, inner.position.y, side, inner.size.y),
	]
	var material := ShaderMaterial.new()
	material.shader = CLOUD_SHADER
	material.set_shader_parameter("detail", TerrainView.detail_texture())
	material.set_shader_parameter("tone", CLOUD_TONE)
	material.set_shader_parameter("density", CLOUD_DENSITY)
	material.set_shader_parameter("middle", board.get_center())
	material.set_shader_parameter("half_size", board.size * 0.5)
	material.set_shader_parameter("reach", CLOUD_REACH)
	material.set_shader_parameter("drift", CLOUD_DRIFT)
	for height in CLOUD_HEIGHTS:
		for strip in strips:
			var mesh := PlaneMesh.new()
			mesh.size = strip.size
			mesh.material = material
			var sheet := MeshInstance3D.new()
			sheet.mesh = mesh
			sheet.position = Vector3(strip.get_center().x, height, strip.get_center().y)
			sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_clouds.add_child(sheet)
