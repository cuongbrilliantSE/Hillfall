class_name DriveRules
extends RefCounted
## Máy kéo đi được tới đâu và tốn bao nhiêu: dốc, đất tơi, rừng, đường mòn và những thứ chắn lối. Không vẽ gì.

## Cách mép bàn ít nhất chừng này, mét.
const EDGE := 6.0
## Mỗi lần xét chừng này mét.
const STEP := 0.25
## Lưới tìm vùng tới được, mét.
const CELL := 2.0
## Dốc lên hơn mức này theo hướng đi thì tính là lên dốc.
const UPHILL := 0.07
const LOOSE := 0.5
## Cách cây có thân chừng này là đang đi trong rừng; cách giữa đường mòn chừng này là đang đi trên đường.
const TREE_REACH := 4.0
const TRAIL_REACH := 2.6
## Nửa thân máy khi xét vật chắn, mét.
const BODY := 2.6
## Tảng đá từ cỡ này trở lên thì chắn lối; nhỏ hơn thì bị gạt đi.
const BIG_ROCK := 1.1
const ROCK_REACH := 0.9
## Nửa cạnh ô vuông của thành.
const CASTLE_HALF := 12.0
const SMALL_PIECE := 1.2
const WIDE := (TerrainField.SIZE_X - 1) / 2 + 1
const HIGH := (TerrainField.SIZE_Z - 1) / 2 + 1

enum Land { GRASS, TRAIL, WOODS }

## Bảng loại đất và vật chắn của một bố trí cây cảnh; ván nào cũng như nhau nên giữ lại dùng chung.
static var _kept_props: Array[Dictionary] = []
static var _kept_land := PackedByteArray()
static var _kept_blocked := PackedByteArray()

var _field: TerrainField
var _machines: Array[MachineState]
var _c: Tuning
var _land: PackedByteArray
var _blocked: PackedByteArray


## `props` là PropsLayout.build(); rỗng thì coi như bàn trống, không cả làng lẫn thành.
func _init(field: TerrainField, machines: Array[MachineState], props: Array[Dictionary], c: Tuning) -> void:
	_field = field
	_machines = machines
	_c = c
	if _kept_land.is_empty() or not is_same(props, _kept_props):
		_kept_props = props
		_survey(props)
	_land = _kept_land
	_blocked = _kept_blocked


## Quãng một máy đi được mỗi lượt, mét trên cỏ phẳng.
func metres_of(machine: MachineState) -> float:
	return _c.drive_metres_hurt if machine.is_hurt() else _c.drive_metres


## Máy có được đứng ở `at` không. Đang ở chỗ quá dốc hay quá gần máy khác thì vẫn được ra chỗ đỡ hơn.
func can_stand(machine: MachineState, at: Vector2) -> bool:
	if not passable(machine, at):
		return false
	for other in _machines:
		if other != machine:
			var gap := other.xz.distance_to(at)
			if gap < _c.machine_gap and gap <= other.xz.distance_to(machine.xz):
				return false
	return true


## Như can_stand() nhưng không kể các máy khác.
func passable(machine: MachineState, at: Vector2) -> bool:
	if not _field.bounds().grow(-EDGE).has_point(at) or _blocked[_index(at)] == 1:
		return false
	var slope := machine.gradient_at(at).length()
	return slope <= tan(deg_to_rad(_c.level_max_deg)) or slope <= machine.ground_gradient().length()


## Một mét đi qua `at` về phía `way` tốn bằng mấy mét trên cỏ phẳng.
func cost_at(at: Vector2, way: Vector2) -> float:
	var land := _land[_index(at)]
	if land == Land.WOODS or _field.looseness_at(at.x, at.y) > LOOSE:
		return _c.drive_hard
	if not way.is_zero_approx():
		var rise := _field.height_at(at.x + way.x, at.y + way.y) - _field.height_at(at.x - way.x, at.y - way.y)
		if rise * 0.5 > UPHILL:
			return _c.drive_hard
	return _c.drive_trail if land == Land.TRAIL else 1.0


## Kéo máy về phía `way` (dài 1) tối đa `metres` mét và `budget` mét cỏ; gặp chỗ cấm thì dừng.
## Trả (quãng đã đi, quãng đã tốn).
func move(machine: MachineState, way: Vector2, metres: float, budget: float) -> Vector2:
	var went := 0.0
	var spent := 0.0
	while went < metres - 1e-6 and spent < budget - 1e-6:
		var step := minf(STEP, metres - went)
		var cost := cost_at(machine.xz, way)
		step = minf(step, (budget - spent) / cost)
		var next := machine.xz + way * step
		if not can_stand(machine, next):
			break
		machine.move_to(next)
		went += step
		spent += step * cost
	return Vector2(went, spent)


## Các ô (cạnh CELL) máy tới được với `budget`, kèm quãng đã tốn.
func reach(machine: MachineState, budget: float) -> Dictionary[Vector2i, float]:
	var start := Vector2i((machine.xz / CELL).round())
	var best: Dictionary[Vector2i, float] = {start: 0.0}
	# Xếp các ô theo quãng đã tốn, mỗi ngăn nửa mét; đủ đúng để vẽ.
	var bins: Array[Array] = []
	bins.resize(int(budget * 2.0) + 1)
	bins[0] = [start]
	for bin in bins:
		var i := 0
		while i < bin.size():
			var cell: Vector2i = bin[i]
			i += 1
			for z in range(-1, 2):
				for x in range(-1, 2):
					var next := cell + Vector2i(x, z)
					if next == cell:
						continue
					var way := Vector2(x, z)
					var spent := best[cell] + way.length() * CELL * cost_at(Vector2(cell) * CELL, way.normalized())
					if spent > budget or spent >= best.get(next, INF) or not can_stand(machine, Vector2(next) * CELL):
						continue
					best[next] = spent
					bins[int(spent * 2.0)].append(next)
	return best


static func _index(at: Vector2) -> int:
	return clampi(roundi(at.y / CELL), 0, HIGH - 1) * WIDE + clampi(roundi(at.x / CELL), 0, WIDE - 1)


static func _survey(props: Array[Dictionary]) -> void:
	_kept_land = PackedByteArray()
	_kept_land.resize(WIDE * HIGH)
	_kept_blocked = PackedByteArray()
	_kept_blocked.resize(WIDE * HIGH)
	if props.is_empty():
		return
	for item in props:
		if item.kind in PropsLayout.ROCK_KINDS:
			if item.size >= BIG_ROCK:
				_stamp(_kept_blocked, item.at, item.size * ROCK_REACH + BODY, 1)
		elif item.kind != &"bush" and item.kind != &"sapling":
			_stamp(_kept_land, item.at, TREE_REACH, Land.WOODS)
	for path in BattleMap.PATHS:
		for i in path.size() - 1:
			var steps := ceili(path[i].distance_to(path[i + 1]))
			for step in steps + 1:
				_stamp(_kept_land, path[i].lerp(path[i + 1], float(step) / steps), TRAIL_REACH, Land.TRAIL)
	for item in VillageLayout.build(null):
		_stamp(_kept_blocked, item.at, VillageLayout.FLOORS.get(item.kind, SMALL_PIECE) + BODY, 1)
	for castle: Vector2 in [BattleMap.CASTLE, BattleMap.mirror(BattleMap.CASTLE)]:
		var box := Rect2(castle, Vector2.ZERO).grow(CASTLE_HALF + BODY)
		for z in HIGH:
			for x in WIDE:
				if box.has_point(Vector2(x, z) * CELL):
					_kept_blocked[z * WIDE + x] = 1


static func _stamp(table: PackedByteArray, at: Vector2, radius: float, value: int) -> void:
	for z in range(maxi(ceili((at.y - radius) / CELL), 0), mini(floori((at.y + radius) / CELL), HIGH - 1) + 1):
		for x in range(maxi(ceili((at.x - radius) / CELL), 0), mini(floori((at.x + radius) / CELL), WIDE - 1) + 1):
			if (Vector2(x, z) * CELL).distance_to(at) <= radius:
				table[z * WIDE + x] = value
