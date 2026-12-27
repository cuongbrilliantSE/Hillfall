class_name SoilSettler
extends RefCounted
## Cho đất quá dốc trượt xuống tới khi yên, chia việc qua nhiều khung hình.

## Phần vượt giới hạn (m trên mỗi mét ngang) nhỏ hơn mức này thì để yên.
const SLACK := 0.012
## Cả vòng không chỗ nào vượt tới mức này thì coi là yên.
const REST := 0.018
## Lượng đất nhỏ hơn mức này không đáng chuyển.
const MIN_MOVE := 0.0005
## Bốn hàng xóm: phải, dưới, chéo phải, chéo trái.
const STEP_X: Array[int] = [1, 0, 1, -1]
const STEP_Z: Array[int] = [0, 1, 1, 1]

var settled := true
## Số vòng từ lần begin gần nhất.
var sweeps := 0

var _field: TerrainField
var _tan_grass: float
var _tan_loose: float
var _spread: float
## Vùng điểm lưới còn đang động.
var _active := Rect2i()


func _init(field: TerrainField, c: Tuning) -> void:
	_field = field
	_tan_grass = tan(deg_to_rad(c.angle_grass))
	_tan_loose = tan(deg_to_rad(c.angle_loose))
	_spread = c.loose_spread


## Nhận vùng vừa đổi của bản đồ; phần lần trước chưa yên được gộp vào.
func begin() -> void:
	var fresh := _field.dirty
	_field.dirty = Rect2i()
	sweeps = 0
	if not fresh.has_area():
		return
	_active = fresh if settled else _active.merge(fresh)
	settled = false


## Chạy ít nhất một vòng, rồi tiếp đến khi hết `budget_ms` hoặc đủ `max_sweeps` vòng
## (0 là không giới hạn). Trả true khi đã yên.
func step(budget_ms: float, max_sweeps := 0) -> bool:
	var until := Time.get_ticks_usec() + int(budget_ms * 1000.0)
	var done := 0
	while not settled:
		_sweep()
		done += 1
		if done == max_sweeps or Time.get_ticks_usec() >= until:
			break
	return settled


## Chạy liền một mạch, tối đa `max_ms`.
func finish(max_ms: float) -> bool:
	return step(max_ms)


func _sweep() -> void:
	# Gỡ tham chiếu ở bản đồ trong lúc ghi, nếu không Godot sao chép cả mảng.
	var heights := _field.heights
	var looseness := _field.looseness
	var bedrock := _field.bedrock
	_field.heights = PackedFloat32Array()
	_field.looseness = PackedFloat32Array()

	var width := TerrainField.SIZE_X
	var last_x := width - 1
	var last_z := TerrainField.SIZE_Z - 1
	var offsets: Array[int] = [1, width, width + 1, width - 1]
	var lengths: Array[float] = [1.0, 1.0, sqrt(2.0), sqrt(2.0)]
	var tan_grass := _tan_grass
	var tan_loose := _tan_loose
	var tan_min := minf(tan_grass, tan_loose)
	var spread := _spread
	var area := _active.grow(1).intersection(Rect2i(0, 0, width, TerrainField.SIZE_Z))
	# Đảo chiều quét mỗi vòng để đất không dồn lệch về một phía.
	var reverse := sweeps % 2 == 1
	var worst := 0.0
	var low := Vector2i(width, TerrainField.SIZE_Z)
	var high := Vector2i(-1, -1)

	for row in area.size.y:
		var z := area.end.y - 1 - row if reverse else area.position.y + row
		for column in area.size.x:
			var x := area.end.x - 1 - column if reverse else area.position.x + column
			var i := z * width + x
			var on_edge := x == 0 or x == last_x or z == last_z
			for k in 4:
				if on_edge and ((x == last_x and (k == 0 or k == 2)) \
						or (x == 0 and k == 3) or (z == last_z and k > 0)):
					continue
				var j := i + offsets[k]
				var difference := heights[i] - heights[j]
				var drop := absf(difference)
				var length := lengths[k]
				if drop <= tan_min * length:
					continue
				var top := i if difference > 0.0 else j
				var excess := drop - lerpf(tan_grass, tan_loose, looseness[top]) * length
				if excess <= SLACK * length:
					continue
				var amount := minf(excess * 0.5, heights[top] - bedrock[top])
				if amount <= MIN_MOVE:
					continue
				var bottom := j if top == i else i
				heights[top] -= amount
				heights[bottom] += amount
				var loose := maxf(looseness[i], looseness[j]) * spread
				looseness[i] = maxf(looseness[i], loose)
				looseness[j] = maxf(looseness[j], loose)
				worst = maxf(worst, excess / length)
				low = low.min(Vector2i(mini(x, x + STEP_X[k]), z))
				high = high.max(Vector2i(maxi(x, x + STEP_X[k]), z + STEP_Z[k]))

	_field.heights = heights
	_field.looseness = looseness
	sweeps += 1
	# Không chuyển gì thì worst vẫn là 0, cũng là yên.
	settled = worst < REST
	if worst > 0.0:
		_field.mark_changed(Rect2i(low, high - low + Vector2i.ONE))
	_active = Rect2i() if settled else Rect2i(low, high - low + Vector2i.ONE).grow(1)
