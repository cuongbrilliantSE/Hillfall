class_name DebrisView
extends Node3D
## Mảnh gỗ và mảnh đá văng ra khi máy hay thành trúng đạn. Bay theo trọng lực, nảy một lần rồi nằm lại trên đất.
## Chỉ là hình: không va vào gì khác, không làm lượt chơi dài thêm.

## Cả trận giữ nhiều nhất chừng này mảnh, mảnh cũ mất trước.
const MOST := 200
const PER_MACHINE := 24
const GRAVITY := 9.81
## Nảy lên giữ lại phần này của tốc độ; chậm hơn mức này thì nằm luôn, m/s.
const BOUNCE := 0.3
const REST_SPEED := 2.5
## Không mảnh nào bay quá chừng này giây.
const LONGEST := 3.8
## Mảnh bay khỏi bàn thì rơi tới độ cao này rồi mất, mét.
const OFF_BOARD := -30.0
const WOODS: Array[Color] = [Color("8a745a"), Color("6e5a44"), Color("4f4030"), Color("a08a68")]
const STONES: Array[Color] = [Color("8d8b84"), Color("747168"), Color("a29d90")]


class Piece:
	var pose: Transform3D
	var size: Vector3
	var speed: Vector3
	var axis: Vector3
	var spin: float
	var color: Color
	var stone: bool
	var time := 0.0
	var bounced := false
	var resting := false


var pieces: Array[Piece] = []

var _field: TerrainField
var _rng := RandomNumberGenerator.new()
var _batch := MultiMesh.new()
var _moving := 0


func _init() -> void:
	var box := BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.albedo_texture = Surfaces.texture(&"wood_pale")
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	material.metallic_specular = 0.0
	box.material = material
	_batch.transform_format = MultiMesh.TRANSFORM_3D
	_batch.use_colors = true
	_batch.mesh = box
	_batch.instance_count = MOST
	_batch.visible_instance_count = 0
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = _batch
	add_child(shown)


func setup(field: TerrainField) -> void:
	_field = field
	clear()


func clear() -> void:
	pieces.clear()
	_moving = 0
	_batch.visible_instance_count = 0


func moving() -> bool:
	return _moving > 0


## Văng `count` mảnh ở `at`. `direction` là vận tốc của viên đạn; mảnh bay dạt theo nó.
func burst(at: Vector3, direction: Vector3, count := PER_MACHINE, stone := false) -> void:
	var push := Vector3(direction.x, 0, direction.z).limit_length(5.0)
	for i in count:
		var piece := Piece.new()
		piece.stone = stone
		var way := Vector2.from_angle(_rng.randf_range(-PI, PI))
		var out := _rng.randf_range(1.5, 7.0)
		piece.speed = Vector3(way.x * out, _rng.randf_range(3.0, 10.0), way.y * out) + push * _rng.randf_range(0.2, 1.0)
		if stone:
			piece.size = Vector3(_rng.randf_range(0.4, 1.1), _rng.randf_range(0.35, 0.8), _rng.randf_range(0.4, 0.9))
			piece.color = STONES[i % STONES.size()]
		else:
			piece.size = Vector3(_rng.randf_range(0.7, 3.2), _rng.randf_range(0.1, 0.26), _rng.randf_range(0.14, 0.42))
			piece.color = WOODS[i % WOODS.size()]
		piece.axis = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.4, 0.4), _rng.randf_range(-1, 1)).normalized()
		piece.spin = _rng.randf_range(4.0, 13.0)
		piece.pose = Transform3D(Basis(Vector3.UP, _rng.randf_range(-PI, PI)),
			at + Vector3(way.x, _rng.randf_range(-0.6, 1.6), way.y) * _rng.randf_range(0.2, 1.6))
		pieces.append(piece)
	if pieces.size() > MOST:
		pieces = pieces.slice(pieces.size() - MOST)
	_moving = pieces.filter(func(piece: Piece) -> bool: return not piece.resting).size()
	_batch.visible_instance_count = pieces.size()
	for i in pieces.size():
		_batch.set_instance_color(i, pieces[i].color)
		_draw_piece(i)


## Đất vừa đổi trong vùng `area` (điểm lưới): mảnh nằm trên đó hạ hoặc nâng theo.
func ground_changed(area: Rect2i) -> void:
	if not area.has_area():
		return
	var box := Rect2(area).grow(2.0)
	for i in pieces.size():
		var piece := pieces[i]
		if piece.resting and piece.size != Vector3.ZERO and box.has_point(Vector2(piece.pose.origin.x, piece.pose.origin.z)):
			_lay(piece)
			_draw_piece(i)


func _process(delta: float) -> void:
	if _moving == 0:
		return
	for i in pieces.size():
		var piece := pieces[i]
		if piece.resting:
			continue
		_move(piece, delta)
		if piece.resting:
			_moving -= 1
		_draw_piece(i)


func _move(piece: Piece, delta: float) -> void:
	piece.time += delta
	piece.speed.y -= GRAVITY * delta
	piece.pose.origin += piece.speed * delta
	piece.pose.basis = Basis(piece.axis, piece.spin * delta) * piece.pose.basis
	var at := piece.pose.origin
	if not _field.bounds().has_point(Vector2(at.x, at.z)):
		# Ngoài bàn không có đất để nằm: rơi khuất mép rồi mất.
		if at.y < OFF_BOARD or piece.time >= LONGEST:
			piece.size = Vector3.ZERO
			piece.resting = true
		return
	if at.y > _field.height_at(at.x, at.z) and piece.time < LONGEST:
		return
	if not piece.bounced and piece.speed.length() > REST_SPEED and piece.time < LONGEST:
		piece.bounced = true
		piece.pose.origin.y = _field.height_at(at.x, at.z) + 0.02
		piece.speed = piece.speed.bounce(_field.normal_at(at.x, at.z)) * BOUNCE
		piece.spin *= 0.5
		return
	piece.resting = true
	_lay(piece)


## Nằm bẹt theo dốc, giữ hướng đang quay, chìm một chút vào đất.
func _lay(piece: Piece) -> void:
	var at := piece.pose.origin
	var up := _field.normal_at(at.x, at.z)
	var along := piece.pose.basis.x.normalized().slide(up)
	along = along.normalized() if along.length() > 0.1 else up.cross(Vector3.BACK).normalized()
	piece.pose = Transform3D(Basis(along, up, along.cross(up)).orthonormalized(),
		Vector3(at.x, _field.height_at(at.x, at.z) + piece.size.y * 0.25, at.z))


func _draw_piece(i: int) -> void:
	var piece := pieces[i]
	_batch.set_instance_transform(i, Transform3D(piece.pose.basis * Basis.from_scale(piece.size), piece.pose.origin))
