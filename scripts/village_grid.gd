class_name VillageGrid
extends RefCounted
## Lưới tìm đường quanh một làng: ô nào bị chắn, ô nào nằm trong hố, và đường ngắn nhất giữa hai chỗ.
## Các ô trống thông nhau tạo thành vùng; chỗ nằm trong hốc kín thì biết ngay là không tới được, khỏi phải tìm.

## Ô nửa mét, đủ rộng để chạy khỏi chỗ nổ giữa làng.
const CELL := 0.5
const HALF := 104
const WIDE := HALF * 2 + 1
## Đi qua lòng hố mệt gấp mấy lần đi thường.
const PIT_WEIGHT := 1.4
## Chỗ cần tới cách ô trống nhiều nhất chừng này; người kẹt trong hốc thì trèo ra xa nhất chừng này, mét.
const REACH := 1.2
const CLIMB := 7.0
## Người đứng sát tường vẫn ở trong phần nới thêm của tường, sâu nhất chừng này.
const EDGE := 0.6

var origin: Vector2
## Mỗi ô: số vật chắn, và có nằm trong hố không.
var solid := PackedInt32Array()
var pit := PackedByteArray()
## Tăng mỗi khi nhà cửa đổ hay có hố mới; đường tìm từ lúc số này khác thì phải tìm lại.
var version := 0
## Số vật chắn mềm trong mỗi ô: vật đã đổ, chỗ có người đứng. Ai kẹt trong hốc thì trèo qua được.
var _soft := PackedInt32Array()
var _walls := PackedByteArray()
var _astar := AStarGrid2D.new()
## Các dải ô trống liền nhau trên từng hàng: từ ô nào, tới trước ô nào, thuộc vùng nào; và dải đầu của mỗi hàng.
var _from := PackedInt32Array()
var _to := PackedInt32Array()
var _area := PackedInt32Array()
var _rows := PackedInt32Array()
## Vùng rộng nhất, tức bên ngoài. `_stale` là các dải chưa tính lại theo lưới mới.
var _outside := -1
var _stale := true


func _init(middle: Vector2) -> void:
	origin = middle - Vector2.ONE * HALF * CELL
	solid.resize(WIDE * WIDE)
	pit.resize(WIDE * WIDE)
	_soft.resize(WIDE * WIDE)
	_walls.resize(WIDE * WIDE)
	_astar.region = Rect2i(0, 0, WIDE, WIDE)
	_astar.cell_size = Vector2.ONE * CELL
	_astar.offset = origin
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	# Ước lượng dư một chút: đường có thể dài hơn đường ngắn nhất chút ít, nhưng phải xem ít ô hơn nhiều.
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	_astar.update()


## Vùng đất lưới này phủ.
func bounds() -> Rect2:
	return Rect2(origin, Vector2.ONE * (WIDE - 1) * CELL)


func in_pit(at: Vector2) -> bool:
	return pit[index(cell(at))] > 0


## Trong lưới, không có vật chắn, không nằm trong hốc kín; `pits` là trong hố cũng được.
func is_open(at: Vector2, pits := false) -> bool:
	var spot := cell(at)
	return _astar.is_in_boundsv(spot) and (pits or pit[index(spot)] == 0) and _is_outside(spot)


## Từ bên ngoài đi tới sát `at` được không.
func reaches(at: Vector2) -> bool:
	return _way_out(at, REACH).x >= 0


func cell(at: Vector2) -> Vector2i:
	return Vector2i(((at - origin) / CELL).round())


static func index(spot: Vector2i) -> int:
	return spot.y * WIDE + spot.x


## Thêm (1) hoặc bớt (-1) một vật chắn hình `shape`; `soft` là vật trèo qua được khi kẹt.
func block(shape: PackedVector2Array, change: int, soft := false) -> void:
	if shape.is_empty():
		return
	var from := Vector2.INF
	var to := -Vector2.INF
	for corner in shape:
		from = from.min(corner)
		to = to.max(corner)
	var low := Vector2i(((from - origin) / CELL).ceil()).clampi(0, WIDE - 1)
	var high := Vector2i(((to - origin) / CELL).floor()).clampi(0, WIDE - 1)
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			if Geometry2D.is_point_in_polygon(origin + Vector2(x, z) * CELL, shape):
				var i := z * WIDE + x
				solid[i] += change
				if soft:
					_soft[i] += change
				_walls[i] = 1 if solid[i] > 0 else 0
				_astar.set_point_solid(Vector2i(x, z), solid[i] > 0)
	_stale = true


func mark_pit(at: Vector2, crater: float) -> void:
	version += 1
	# Miệng hố còn sụt rộng thêm một chút.
	var reach := crater + 0.5
	var low := cell(at - Vector2.ONE * reach).clampi(0, WIDE - 1)
	var high := cell(at + Vector2.ONE * reach).clampi(0, WIDE - 1)
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			if (origin + Vector2(x, z) * CELL).distance_to(at) <= reach:
				pit[z * WIDE + x] = 1
				_astar.set_point_weight_scale(Vector2i(x, z), PIT_WEIGHT)


## Đường gần như ngắn nhất trên lưới, đã kéo thẳng; không gồm `from`. Không tới được thì rỗng.
func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	var start := _way_out(from, CLIMB)
	var end := _way_out(to, REACH)
	if start.x < 0 or end.x < 0:
		return PackedVector2Array()
	var points := PackedVector2Array([from])
	points.append_array(_astar.get_point_path(start, end))
	points.append(to)
	var result := PackedVector2Array()
	var i := 0
	var last := points.size() - 1
	while i < last:
		# Nhảy tới điểm xa nhất còn nhìn thấy.
		var j := i + 1
		var jump := 1
		while j + jump <= last and _clear(points[i], points[j + jump]):
			j += jump
			jump *= 2
		while jump > 1:
			jump /= 2
			if j + jump <= last and _clear(points[i], points[j + jump]):
				j += jump
		result.append(points[j])
		i = j
	return result


## Đi thẳng từ `a` tới `b` có vướng gì không; lòng hố cũng tính là vướng.
func _clear(a: Vector2, b: Vector2) -> bool:
	var from := (a - origin) / CELL + Vector2(0.5, 0.5)
	var way := (b - a) / CELL
	var pieces := ceili(way.length() * 2.0)
	var blocked := solid
	var deep := pit
	for k in range(1, pieces):
		var at := from + way * k / pieces
		var i := int(at.y) * WIDE + int(at.x)
		if blocked[i] > 0 or deep[i] > 0:
			return false
	return true


## Ô bên ngoài gần `at` nhất, cách không quá `reach` mét và đi thẳng tới được mà không xuyên vật còn đứng;
## không có thì x là -1.
func _way_out(at: Vector2, reach: float) -> Vector2i:
	var middle := cell(at)
	if _astar.is_in_boundsv(middle) and _is_outside(middle):
		return middle
	var best := Vector2i(-1, -1)
	var closest := reach * reach
	for ring in range(1, ceili(reach / CELL) + 1):
		for k in ring * 8:
			var along := k % (ring * 2) - ring
			var spot := middle + ([Vector2i(along, -ring), Vector2i(ring, along), Vector2i(-along, ring), Vector2i(-ring, -along)][k / (ring * 2)] as Vector2i)
			var way := origin + Vector2(spot) * CELL - at
			if way.length_squared() < closest and _astar.is_in_boundsv(spot) and _is_outside(spot) and _climbs(at, way):
				closest = way.length_squared()
				best = spot
		if best.x >= 0 and closest < ring * ring * CELL * CELL:
			break
	return best


## Đi thẳng một đoạn `way` từ `at` có chỉ vướng vật mềm không. Đang đứng sát tường thì được bước ra khỏi mép tường.
func _climbs(at: Vector2, way: Vector2) -> bool:
	var pieces := ceili(way.length() / 0.2)
	for k in range(pieces + 1):
		var spot := cell(at + way * k / pieces)
		if not _astar.is_in_boundsv(spot):
			return false
		if solid[index(spot)] > _soft[index(spot)] and way.length() * k / pieces > EDGE:
			return false
	return true


func _is_outside(spot: Vector2i) -> bool:
	if _stale:
		_find_areas()
	var i := index(spot)
	for run in range(_rows[spot.y], _rows[spot.y + 1]):
		if i < _to[run]:
			return i >= _from[run] and _area[run] == _outside
	return false


## Chia các ô trống thành vùng. Làm theo dải chứ không theo ô, vì cả lưới chỉ có vài trăm dải.
func _find_areas() -> void:
	_stale = false
	_from.clear()
	_to.clear()
	_area.clear()
	_rows.clear()
	var above := 0
	for z in WIDE:
		var first := _from.size()
		_rows.append(first)
		var end := (z + 1) * WIDE
		var i := _walls.find(0, z * WIDE)
		while i >= 0 and i < end:
			var stop := _walls.find(1, i)
			if stop < 0 or stop > end:
				stop = end
			var run := _from.size()
			_from.append(i)
			_to.append(stop)
			_area.append(run)
			# Nối với các dải chạm nó ở hàng trên.
			while above < first and _to[above] + WIDE <= i:
				above += 1
			var over := above
			while over < first and _from[over] + WIDE < stop:
				_area[_root(over)] = _root(run)
				over += 1
			i = _walls.find(0, stop) if stop < end else -1
		above = first
	_rows.append(_from.size())
	var sizes := {}
	var most := 0
	for run in _from.size():
		var area := _root(run)
		_area[run] = area
		sizes[area] = sizes.get(area, 0) + _to[run] - _from[run]
		if sizes[area] > most:
			most = sizes[area]
			_outside = area


func _root(run: int) -> int:
	while _area[run] != run:
		_area[run] = _area[_area[run]]
		run = _area[run]
	return run


static func circle(at: Vector2, reach: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for k in 12:
		points.append(at + Vector2.from_angle(TAU * k / 12.0) * reach)
	return points
