class_name CastleState
extends RefCounted
## Thành của một phe: độ bền và các hộp va đạn. Mất thành là thua. Không vẽ gì.

## Hộp tường và hộp tháp chính so với giữa thành: hộp tường ôm cả bốn góc. Hộp ăn xuống đất cho khỏi hở.
const SINK := 3.0
const WALLS := AABB(Vector3(-11.75, -SINK, -11.75), Vector3(23.5, 8.0 + SINK, 23.5))
const KEEP := AABB(Vector3(-7.3, -SINK, -4.5), Vector3(9.4, 27.0 + SINK, 9.0))

# Ghi đủ tên lớp: Godot có sẵn một enum Side khác.
var side: MachineState.Side
var xz: Vector2
var health: float
## Còn mấy tấm màn chắn.
var screens_left: int

var _field: TerrainField
var _full: float


func _init(of_side: MachineState.Side, field: TerrainField, c: Tuning) -> void:
	side = of_side
	xz = BattleMap.CASTLE if side == MachineState.Side.BLUE else BattleMap.mirror(BattleMap.CASTLE)
	health = c.castle_health
	screens_left = c.castle_screens
	_full = c.castle_health
	_field = field


## Tên trong câu báo; đầu câu thì viết hoa bằng to_upper ở chữ đầu.
func label() -> String:
	return "thành %s" % ("Xanh" if side == MachineState.Side.BLUE else "Đỏ")


func standing() -> bool:
	return health > 0.0


## Phần độ bền còn lại, 0 tới 1.
func part() -> float:
	return health / _full


func take_damage(amount: float) -> void:
	health = maxf(0.0, health - amount)


## Thành Đỏ quay ngược lại thành Xanh.
func hit_boxes() -> Array[HitBox]:
	var turn := Basis.IDENTITY if side == MachineState.Side.BLUE else Basis(Vector3.UP, PI)
	var pose := Transform3D(turn, Vector3(xz.x, _field.height_at(xz.x, xz.y), xz.y))
	return [HitBox.new(pose, WALLS), HitBox.new(pose, KEEP)]
