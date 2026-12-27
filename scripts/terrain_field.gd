class_name TerrainField
extends RefCounted
## Dữ liệu độ cao trên lưới 1 m. Không vẽ gì.

const SIZE_X := 513
const SIZE_Z := 321
## Đá gốc khi chưa gọi set_bedrock: sâu đến mức coi như không chạm tới.
const DEFAULT_BEDROCK := -1000.0
## Lớp đất mỏng hơn mức này coi là đá.
const MIN_SOIL := 0.1
## Chân máy, mét: dài theo hướng bắn, rộng ngang.
const FOOTPRINT_LENGTH := 8.4
const FOOTPRINT_WIDTH := 5.4
## Độ lún đổi một `sink` sau mỗi chừng này mét dọc theo hướng bắn.
const SINK_LEVER := 6.0

var heights := PackedFloat32Array()
var bedrock := PackedFloat32Array()
## 0 là đất nguyên, 1 là đất tơi hẳn.
var looseness := PackedFloat32Array()
## Vùng điểm lưới đã đổi, cần tính lại. Rỗng là không có gì.
var dirty := Rect2i()

## Vùng điểm lưới đã đổi mà hình ảnh chưa vẽ lại; tách khỏi `dirty` của việc sụt đất.
var _changed := Rect2i()


func _init() -> void:
	heights.resize(SIZE_X * SIZE_Z)
	bedrock.resize(SIZE_X * SIZE_Z)
	bedrock.fill(DEFAULT_BEDROCK)
	looseness.resize(SIZE_X * SIZE_Z)


## Chép toàn bộ dữ liệu từ bản đồ khác; ai đang giữ bản đồ này đều thấy đất mới.
func copy_from(other: TerrainField) -> void:
	heights = other.heights.duplicate()
	bedrock = other.bedrock.duplicate()
	looseness = other.looseness.duplicate()
	dirty = other.dirty
	mark_changed(Rect2i(0, 0, SIZE_X, SIZE_Z))


## Vùng đã đổi từ lần gọi trước, rồi xóa. Rỗng là không có gì đổi.
func take_changed() -> Rect2i:
	var area := _changed
	_changed = Rect2i()
	return area


## Ghi thêm một vùng cần vẽ lại.
func mark_changed(area: Rect2i) -> void:
	_changed = _merged(_changed, area)


func bounds() -> Rect2:
	return Rect2(0, 0, SIZE_X - 1, SIZE_Z - 1)


## Nội suy song tuyến; ngoài mép lấy giá trị ở mép.
func height_at(x: float, z: float) -> float:
	return _sample(heights, x, z)


func looseness_at(x: float, z: float) -> float:
	return _sample(looseness, x, z)


## Bề dày lớp đất trên đá gốc; 0 nghĩa là đá.
func soil_depth_at(x: float, z: float) -> float:
	var depth := height_at(x, z) - _sample(bedrock, x, z)
	return depth if depth >= MIN_SOIL else 0.0


## Đặt đá gốc nằm dưới mặt đất hiện tại `depth` mét.
func set_bedrock(depth: float) -> void:
	for i in heights.size():
		bedrock[i] = heights[i] - depth


## Tổng độ cao các điểm lưới, mỗi điểm ứng với 1 m2.
func volume() -> float:
	var total := 0.0
	for height in heights:
		total += height
	return total


## Đào hố paraboloid và đắp đất đào ra thành vành. Trả bán kính hố.
func dig_crater(at: Vector2, energy: float, c: Tuning) -> float:
	var radius := maxf(c.crater_radius_min,
		c.crater_radius_ref * pow(energy / c.crater_energy_ref, 1.0 / 3.0))
	var rim := radius * c.crater_rim
	var loose := radius * c.crater_loose
	var area := _span(at, maxf(rim, loose))
	var rim_points := PackedInt32Array()
	var rim_shares := PackedFloat32Array()
	var all_shares := 0.0
	var dug := 0.0
	for z in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var i := z * SIZE_X + x
			var distance := Vector2(x, z).distance_to(at)
			if distance <= radius:
				var depth := c.crater_depth_ratio * radius * (1.0 - pow(distance / radius, 2.0))
				var floor_height := maxf(heights[i] - depth, minf(heights[i], bedrock[i]))
				dug += heights[i] - floor_height
				heights[i] = floor_height
			elif distance <= rim:
				# Vành cao nhất ở miệng hố, thấp dần về 0 ở mép ngoài.
				var share := (rim - distance) / (rim - radius)
				rim_points.append(i)
				rim_shares.append(share)
				all_shares += share
			if distance <= loose:
				looseness[i] = 1.0
	# Chỉ chia cho các điểm vành có trên lưới, nên sát mép vẫn giữ thể tích.
	for k in rim_points.size():
		heights[rim_points[k]] += dug * rim_shares[k] / all_shares
	_mark(area)
	return radius


## Chân máy nén đất xuống: phía sau theo hướng bắn lún nhiều hơn phía trước.
func press(at: Vector2, yaw_deg: float, sink: float) -> void:
	var forward := Vector2.from_angle(deg_to_rad(yaw_deg))
	var area := _span(at, Vector2(FOOTPRINT_LENGTH, FOOTPRINT_WIDTH).length() * 0.5)
	for z in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var offset := Vector2(x, z) - at
			var along := offset.dot(forward)
			if absf(along) > FOOTPRINT_LENGTH * 0.5 or absf(offset.cross(forward)) > FOOTPRINT_WIDTH * 0.5:
				continue
			var i := z * SIZE_X + x
			heights[i] = maxf(heights[i] - sink * (1.0 - along / SINK_LEVER), minf(heights[i], bedrock[i]))
	_mark(area)


## Rung làm đất quanh máy tơi thêm.
func shake(at: Vector2, amount: float, radius: float) -> void:
	var area := _span(at, radius)
	for z in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if Vector2(x, z).distance_to(at) <= radius:
				var i := z * SIZE_X + x
				looseness[i] = minf(looseness[i] + amount, 1.0)
	_mark(area)


## Ô chữ nhật điểm lưới phủ hình tròn, đã cắt theo lưới.
func _span(at: Vector2, radius: float) -> Rect2i:
	var from := Vector2i(maxi(ceili(at.x - radius), 0), maxi(ceili(at.y - radius), 0))
	var to := Vector2i(mini(floori(at.x + radius), SIZE_X - 1), mini(floori(at.y + radius), SIZE_Z - 1))
	if to.x < from.x or to.y < from.y:
		return Rect2i()
	return Rect2i(from, to - from + Vector2i.ONE)


func _mark(area: Rect2i) -> void:
	dirty = _merged(dirty, area)
	mark_changed(area)


## Gộp hai vùng; vùng rỗng thì bỏ qua, không kéo về góc bản đồ.
static func _merged(first: Rect2i, second: Rect2i) -> Rect2i:
	if not first.has_area():
		return second
	return first.merge(second) if second.has_area() else first


func _sample(data: PackedFloat32Array, x: float, z: float) -> float:
	x = clampf(x, 0.0, SIZE_X - 1)
	z = clampf(z, 0.0, SIZE_Z - 1)
	var x0 := mini(int(x), SIZE_X - 2)
	var z0 := mini(int(z), SIZE_Z - 2)
	var i := z0 * SIZE_X + x0
	var near_row := lerpf(data[i], data[i + 1], x - x0)
	var far_row := lerpf(data[i + SIZE_X], data[i + SIZE_X + 1], x - x0)
	return lerpf(near_row, far_row, z - z0)


func normal_at(x: float, z: float) -> Vector3:
	return Vector3(
		height_at(x - 1.0, z) - height_at(x + 1.0, z),
		2.0,
		height_at(x, z - 1.0) - height_at(x, z + 1.0)).normalized()


func slope_deg_at(x: float, z: float) -> float:
	return rad_to_deg(acos(clampf(normal_at(x, z).y, -1.0, 1.0)))
