class_name Surfaces
## Chất liệu dùng chung, ảnh từ tools/make_textures.py. Màu đỉnh (tuyến tính) nhân vào ảnh.

const FOLDER := "res://assets/textures/"
## Độ sáng trung bình (sRGB) của ảnh dùng để phủ lên màu có sẵn; chia đi thì màu cũ không bị tối.
const LEVELS: Dictionary[StringName, float] = {&"crag": 0.66, &"turf": 0.5, &"limestone": 0.6}
## Vải và da mỏng, nhìn thấy cả hai mặt.
const THIN: Array[StringName] = [&"cloth", &"leather"]

static var _materials: Dictionary[StringName, StandardMaterial3D] = {}
static var _wrapped: Dictionary[Array, StandardMaterial3D] = {}


## Vật liệu cho lưới có tọa độ ảnh. Mỗi tên một bản dùng chung; muốn sửa thì nhân bản trước.
static func material(name: StringName) -> StandardMaterial3D:
	if name not in _materials:
		_materials[name] = _make(name)
	return _materials[name]


## Vật liệu cho lưới không có tọa độ ảnh: phủ theo ba trục của vật, ảnh lặp mỗi `metres` mét.
## Giữ độ sáng của màu đỉnh, chỉ nhân thêm `tint`. Tên phải có trong LEVELS.
static func wrapped(name: StringName, metres: float, tint := Color.WHITE) -> StandardMaterial3D:
	var key := [name, metres, tint]
	if key not in _wrapped:
		var made := _make(name)
		made.uv1_triplanar = true
		made.uv1_triplanar_sharpness = 4.0
		made.uv1_scale = Vector3.ONE / metres
		made.albedo_color = Color(tint.r, tint.g, tint.b) / LEVELS[name]
		made.albedo_color.a = 1.0
		_wrapped[key] = made
	return _wrapped[key]


## Ảnh màu của một chất liệu, hoặc ảnh nổi nếu `relief`; không có thì là null.
static func texture(name: StringName, relief := false) -> Texture2D:
	var path := FOLDER + name + ("_n.png" if relief else ".png")
	return load(path) if ResourceLoader.exists(path) else null


static func _make(name: StringName) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	made.albedo_texture = texture(name)
	made.normal_texture = texture(name, true)
	made.normal_enabled = made.normal_texture != null
	made.vertex_color_use_as_albedo = true
	made.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	made.roughness = 1.0
	made.metallic_specular = 0.0
	if name == &"iron":
		made.roughness = 0.6
		made.metallic_specular = 0.4
	if name in THIN:
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
	return made
