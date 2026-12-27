class_name TableView
extends Node3D
## Khung gỗ quanh bàn, mặt bàn và đồ vật ở bốn góc. Không vật nào cao tới đường nhìn vào bàn.

const WOOD_SHADER := preload("res://shaders/wood.gdshader")
## Bề ngang một tấm ván mặt bàn, mét.
const PLANK := 17.0
## Cách mép bàn từng này mét thì mặt bàn bắt đầu tan vào chân trời, rồi tan hết.
const FADE := Vector2(350, 1250)


func _init() -> void:
	var board := Rect2(0, 0, TerrainField.SIZE_X - 1, TerrainField.SIZE_Z - 1)
	var model := ModelLibrary.instance("table")
	model.position = Vector3(board.get_center().x, 0, board.get_center().y)
	add_child(model)
	_part("Frame").material_override = _wood(board, 0.0)
	_part("Top").material_override = _wood(board, PLANK)
	# Mặt bàn không có gì ở dưới để đổ bóng lên.
	_part("Top").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flame := Shapes.paint(Color.WHITE, true)
	flame.vertex_color_use_as_albedo = true
	_part("Flames").material_override = flame
	_part("Flames").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _part(part: String) -> MeshInstance3D:
	return find_child(part, true, false)


static func _wood(board: Rect2, plank: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = WOOD_SHADER
	material.set_shader_parameter("grain", Surfaces.texture(&"wood"))
	material.set_shader_parameter("plank", plank)
	material.set_shader_parameter("middle", board.get_center())
	material.set_shader_parameter("half_size", board.size * 0.5)
	material.set_shader_parameter("fade", FADE)
	material.set_shader_parameter("horizon", BoardLight.SKY_LOW)
	return material
