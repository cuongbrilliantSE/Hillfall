class_name PropsLayout
## Chỗ mọc của cây và chỗ nằm của đá: từng cặp đối xứng qua tâm, để hai phe nhìn như nhau.
## Rừng mọc thành mảng kín ở sườn đồi, mép bàn và giữa các đường mòn; quanh máy, thành, làng là bãi trống.
## Số ngẫu nhiên lấy từ số gốc riêng, không đụng tới trận đấu.

## Ít cây hơn mức này là bố trí hỏng.
const TREES_MIN := 4000
const ROCKS := 350
const SEED := 21
## Khoảng trống quanh máy, quanh thành và quanh làng, mét.
const MACHINE_CLEAR := 18.0
const CASTLE_CLEAR := 18.0
## Tán thông rộng gần 2,3 m, nên cách mép làng thêm chừng đó.
const VILLAGE_CLEAR := BattleMap.VILLAGE_RADIUS + 2.5
const CASTLE_MODEL := "castle"
## Cách khung gỗ, và cách nhau ít nhất, mét.
const MARGIN := 3.0
const SPACING := 2.0
## Ô tra cứu có đường chéo ngắn hơn SPACING, nên mỗi ô có nhiều nhất một vật.
const CELL := SPACING * 0.7
## Khoảng trống tính từ giữa đường mòn, mét.
const PATH_CLEAR := 3.0
## Thử chừng này lần cho mỗi tảng đá mà chưa đủ thì thôi.
const TRIES_EACH := 200
## Mỗi ô vuông cạnh này có nhiều nhất một cây, và hai cây cách nhau ít nhất chừng này, mét.
const TREE_CELL := 2.8
const TREE_SPACING := 2.3
const TREE_SLOPE_DEG := 44.5
## Đá hay nằm trên dốc: dốc tới mức này thì chắc chắn được, đất phẳng thì hiếm.
const ROCK_SLOPE_DEG := 28.0
const ROCK_ON_FLAT := 0.06

## Độ rậm của rừng tính trên lưới thưa, mỗi điểm cách nhau chừng này mét.
const WOODS_STEP := 4
const WOODS_WIDE := (TerrainField.SIZE_X - 1) / WOODS_STEP + 1
const WOODS_HIGH := (TerrainField.SIZE_Z - 1) / WOODS_STEP + 1
## Sườn dốc từ mức đầu tới mức sau (độ) thì rừng rậm dần; mép bàn cũng vậy (mét).
const HILLSIDE := Vector2(9, 20)
const BORDER := Vector2(30, 9)
## Đỉnh đồi phẳng cũng có rừng: hết ở mức đầu, rậm hẳn ở mức sau, so với bán kính đồi.
const HILLTOP := Vector2(0.75, 0.4)
## Bãi trống: rừng bắt đầu ở mức đầu và rậm hẳn ở mức sau, mét tính từ giữa đường, từ máy, thành, làng.
const TRAIL_MEADOW := Vector2(3, 15)
## Bìa rừng dọc đường mòn lượn ra vào tới chừng này mét.
const TRAIL_WANDER := 16.0
const MACHINE_MEADOW := Vector2(15, 22)
const CASTLE_MEADOW := Vector2(17, 27)
const VILLAGE_MEADOW := Vector2(18, 30)
## Mảng nào thưa hơn mức này thì chỉ có bụi và cây con.
const THICK := 0.6
## Cây lẻ loi giữa bãi trống.
const LONE := 0.012

## Từ camera đầu lượt phải thấy trọn các máy: camera ngắm cao hơn chân máy chừng này, chúi xuống chừng này độ
## (như LOOK_HEIGHT và LOOK_PITCH của main.gd), và đường nhìn tới các độ cao này trên thân máy
## phải thoáng ra hai bên chừng này, mét. Máy phe mình đứng gần nên cũng tính.
const LOOK_HEIGHT := 8.0
const LOOK_PITCH := 18.0
const SIGHT_POINTS: Array[float] = [1.0, 7.0]
const SIGHT_SIDE := 6.0
## Bụi và cây con tán hẹp nên được đứng sát đường nhìn hơn.
const SIGHT_SIDE_SMALL := 3.6
## Đường nhìn sát đất hơn mức này (mét) thì coi như đất đã che, cây cỏ ở đó không làm xấu hơn mấy.
const GRAZE := 0.6
## Cây cao nhất cao chừng này, nên đường nhìn ở trên mức đó thì khỏi xét.
const TALLEST := 12.0

## Mỗi loại: tỉ lệ ở rừng kín, tỉ lệ ở mép rừng, cỡ nhỏ nhất và lớn nhất so với mô hình, và chiều cao mô hình.
## Thông cao 5,2 tới 12 m.
const TREE_KINDS: Dictionary[StringName, Array] = {
	&"pine_a": [0.5, 0.13, 0.65, 1.5, 8.0],
	&"pine_b": [0.32, 0.12, 0.7, 1.5, 8.0],
	&"round_tree": [0.09, 0.13, 0.7, 1.2, 8.0],
	&"sapling": [0.06, 0.24, 0.6, 1.4, 2.4],
	&"bush": [0.03, 0.38, 0.7, 1.5, 1.4],
}
const ROCK_KINDS: Dictionary[StringName, Array] = {
	&"rock_a": [0.3, 0.6, 1.5],
	&"rock_b": [0.3, 0.7, 1.5],
	&"rock_c": [0.2, 0.7, 1.4],
	&"rock_d": [0.2, 0.7, 1.5],
}


## Bố trí của lần gọi gần nhất và những gì nó phụ thuộc: ván nào cũng cùng đất, cùng chỗ máy.
static var _kept: Array[Dictionary] = []
static var _kept_heights := PackedFloat32Array()
static var _kept_machines: Array = []


## Mỗi mục {kind: StringName, at: Vector2, yaw: float (độ), size: float (so với mô hình)}.
## Danh sách dùng chung nên chỉ để đọc.
static func build(field: TerrainField, machines: Array[MachineState]) -> Array[Dictionary]:
	var places := machines.map(func(machine: MachineState) -> Array: return [machine.xz, machine.facing, machine.ground_height()])
	if _kept.is_empty() or places != _kept_machines or field.heights != _kept_heights:
		_kept = _lay(field, machines)
		for item in _kept:
			item.make_read_only()
		_kept.make_read_only()
		_kept_heights = field.heights.duplicate()
		_kept_machines = places
	return _kept


static func _lay(field: TerrainField, machines: Array[MachineState]) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var items: Array[Dictionary] = []
	# Ô vuông cạnh CELL → chỗ đã có vật, để tìm vật gần đó cho nhanh.
	var taken: Dictionary[Vector2i, Vector2] = {}
	_plant(items, taken, rng, field, machines)
	if items.size() < TREES_MIN:
		push_error("Chỉ trồng được %d cây" % items.size())
	_scatter(items, taken, ROCKS, ROCK_KINDS, rng, machines, func(at: Vector2) -> bool:
		return rng.randf() < maxf(field.slope_deg_at(at.x, at.y) / ROCK_SLOPE_DEG, ROCK_ON_FLAT))
	return items


## Trồng rừng: đi qua từng ô của nửa bàn, mỗi ô thử một chỗ, mọc hay không tùy độ rậm ở đó.
static func _plant(items: Array[Dictionary], taken: Dictionary[Vector2i, Vector2], rng: RandomNumberGenerator,
		field: TerrainField, machines: Array[MachineState]) -> void:
	var trails := _trail_distances()
	var woods := _woods(field, machines, trails)
	var ceiling := _sight_ceiling(field, machines, SIGHT_SIDE)
	var ceiling_small := _sight_ceiling(field, machines, SIGHT_SIDE_SMALL)
	var groves := FastNoiseLite.new()
	groves.seed = SEED + 1
	groves.frequency = 0.03
	var wide := ceili(TerrainField.SIZE_X / TREE_CELL)
	var high := ceili(TerrainField.SIZE_Z / TREE_CELL * 0.5)
	for i in wide * high:
		var at := Vector2(i % wide + rng.randf(), i / wide + rng.randf()) * TREE_CELL
		var chance := rng.randf()
		var pick := rng.randf()
		var grown := rng.randf()
		var yaw := rng.randf_range(-180.0, 180.0)
		var spot := Vector2i((at / WOODS_STEP).round())
		if spot.x >= WOODS_WIDE or spot.y >= WOODS_HIGH:
			continue
		var node := spot.y * WOODS_WIDE + spot.x
		var density := woods[node]
		if chance > maxf(density, LONE):
			continue
		var ground := field.height_at(at.x, at.y)
		var room := ceiling[node] - ground
		var room_small := ceiling_small[node] - ground
		if room_small <= 0.6:
			continue
		var twin := BattleMap.mirror(at)
		if at.x < MARGIN or at.y < MARGIN or twin.x < MARGIN or at.y > twin.y or at.distance_to(twin) < TREE_SPACING \
				or field.slope_deg_at(at.x, at.y) >= TREE_SLOPE_DEG or _crowded(at, taken, TREE_SPACING) \
				or not _allowed(at, machines, trails[node] < PATH_CLEAR + WOODS_STEP):
			continue
		# Cây lá tròn mọc thành cụm riêng; mép rừng thì cây thấp hơn trong rừng.
		var kind := _pick(TREE_KINDS, pick, 0 if density > THICK else 1)
		if density > THICK and kind == &"pine_b" and groves.get_noise_2dv(at) > 0.32:
			kind = &"round_tree"
		var limits := TREE_KINDS[kind]
		if limits[2] * limits[4] > room:
			kind = &"sapling" if room_small > 1.8 else &"bush"
			limits = TREE_KINDS[kind]
		if kind == &"sapling" or kind == &"bush":
			room = room_small
		var size := lerpf(limits[2], limits[3], grown * lerpf(0.55, 1.0, density))
		size = maxf(minf(size, room / limits[4]), minf(limits[2], 0.45))
		items.append({"kind": kind, "at": at, "yaw": yaw, "size": size})
		items.append({"kind": kind, "at": twin, "yaw": wrapf(yaw + 180.0, -180.0, 180.0), "size": size})
		taken[Vector2i(at / CELL)] = at
		taken[Vector2i(twin / CELL)] = twin


## Độ rậm của rừng, 0 tới 1, ở từng điểm của lưới thưa.
static func _woods(field: TerrainField, machines: Array[MachineState], trails: PackedFloat32Array) -> PackedFloat32Array:
	var noise := FastNoiseLite.new()
	noise.seed = SEED
	noise.frequency = 0.022
	var far := Vector2(TerrainField.SIZE_X - 1, TerrainField.SIZE_Z - 1)
	var woods := PackedFloat32Array()
	woods.resize(WOODS_WIDE * WOODS_HIGH)
	for i in (woods.size() + 1) / 2:
		var at := Vector2(i % WOODS_WIDE, i / WOODS_WIDE) * WOODS_STEP
		var twin := far - at
		var wander := noise.get_noise_2dv(at) + noise.get_noise_2dv(twin)
		var want := 0.58 + wander * 1.1
		want += 0.75 * smoothstep(HILLSIDE.x, HILLSIDE.y, field.slope_deg_at(at.x, at.y))
		for hill: Array in BattleMap.HILLS:
			var top := Vector2(hill[0], hill[1])
			want += 0.6 * smoothstep(HILLTOP.x, HILLTOP.y, minf(at.distance_to(top), twin.distance_to(top)) / hill[3])
		want += 0.5 * smoothstep(BORDER.x, BORDER.y, minf(minf(at.x, at.y), minf(twin.x, twin.y)))
		want = minf(want, 1.1)
		want -= 1.1 * (1.0 - smoothstep(TRAIL_MEADOW.x, TRAIL_MEADOW.y, trails[i] + (noise.get_noise_2dv(at * 2.0) + noise.get_noise_2dv(twin * 2.0)) * TRAIL_WANDER))
		var open := maxf(_meadow(at, BattleMap.CASTLE, CASTLE_MEADOW), _meadow(twin, BattleMap.CASTLE, CASTLE_MEADOW))
		open = maxf(open, maxf(_meadow(at, BattleMap.VILLAGE, VILLAGE_MEADOW), _meadow(twin, BattleMap.VILLAGE, VILLAGE_MEADOW)))
		for machine in machines:
			open = maxf(open, _meadow(at, machine.xz, MACHINE_MEADOW))
		woods[i] = smoothstep(0.18, 1.0, want - 1.1 * open)
		woods[-1 - i] = woods[i]
	return woods


static func _meadow(at: Vector2, middle: Vector2, reach: Vector2) -> float:
	return 1.0 - smoothstep(reach.x, reach.y, at.distance_to(middle))


## Khoảng cách tới đường mòn gần nhất ở từng điểm của lưới thưa, sai không quá WOODS_STEP; xa thì coi như 100 m.
static func _trail_distances() -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.resize(WOODS_WIDE * WOODS_HIGH)
	result.fill(100.0)
	var reach := ceili((TRAIL_MEADOW.y + TRAIL_WANDER * 0.5) / WOODS_STEP)
	for path in BattleMap.PATHS:
		for i in path.size() - 1:
			var steps := ceili(path[i].distance_to(path[i + 1]) / WOODS_STEP)
			for step in steps:
				var at := path[i].lerp(path[i + 1], float(step) / steps) / WOODS_STEP
				var middle := Vector2i(at.round())
				for z in range(maxi(middle.y - reach, 0), mini(middle.y + reach + 1, WOODS_HIGH)):
					for x in range(maxi(middle.x - reach, 0), mini(middle.x + reach + 1, WOODS_WIDE)):
						var node := z * WOODS_WIDE + x
						result[node] = minf(result[node], at.distance_to(Vector2(x, z)) * WOODS_STEP)
	return result


## Ngọn cây ở từng điểm của lưới thưa được lên tới độ cao nào mà không che máy nào, nhìn từ camera đầu lượt.
## `side` là khoảng thoáng hai bên đường nhìn, mét.
static func _sight_ceiling(field: TerrainField, machines: Array[MachineState], side: float) -> PackedFloat32Array:
	var ceiling := PackedFloat32Array()
	ceiling.resize(WOODS_WIDE * WOODS_HIGH)
	ceiling.fill(INF)
	for viewer in machines:
		var rig := CameraRig.new()
		rig.pivot = Vector3(viewer.xz.x, viewer.ground_height() + LOOK_HEIGHT, viewer.xz.y)
		rig.yaw = viewer.facing
		rig.pitch = LOOK_PITCH
		rig.setup(field)
		var eye := (rig.get_child(0) as Camera3D).position
		rig.free()
		for target in machines:
			for up in SIGHT_POINTS:
				_clear_line(ceiling, field, eye, Vector3(target.xz.x, target.ground_height() + up, target.xz.y), side)
	for i in ceiling.size() / 2:
		var both := minf(ceiling[i], ceiling[-1 - i])
		ceiling[i] = both
		ceiling[-1 - i] = both
	return ceiling


## Hạ mức cây dọc đường nhìn từ `eye` tới `target`.
static func _clear_line(ceiling: PackedFloat32Array, field: TerrainField, eye: Vector3, target: Vector3, side: float) -> void:
	var length := Vector2(target.x - eye.x, target.z - eye.z).length()
	var steps := int(length / WOODS_STEP)
	var reach := side + WOODS_STEP * 0.5
	for i in range(1, steps):
		var at := target.lerp(eye, float(i) / steps)
		if field.height_at(at.x, at.z) > at.y - GRAZE:
			return
	for i in range(1, steps):
		var at := target.lerp(eye, float(i) / steps)
		# Hai bên đường nhìn đất có thể cao hơn ngay dưới nó.
		if at.y - field.height_at(at.x, at.z) > TALLEST + side:
			continue
		var from := Vector2i(((Vector2(at.x, at.z) - Vector2.ONE * reach) / WOODS_STEP).ceil())
		var to := Vector2i(((Vector2(at.x, at.z) + Vector2.ONE * reach) / WOODS_STEP).floor())
		for z in range(maxi(from.y, 0), mini(to.y + 1, WOODS_HIGH)):
			for x in range(maxi(from.x, 0), mini(to.x + 1, WOODS_WIDE)):
				var node := z * WOODS_WIDE + x
				ceiling[node] = minf(ceiling[node], at.y - 0.5)


## Các khối của hai thành, Xanh trước; danh sách riêng, không tính vào số cây đá.
## Mỗi mục như ở build(), thêm {side: MachineState.Side}.
static func castles() -> Array[Dictionary]:
	var blocks := ModelLibrary.places(CASTLE_MODEL)
	var items: Array[Dictionary] = []
	for side: MachineState.Side in [MachineState.Side.BLUE, MachineState.Side.RED]:
		var red := side == MachineState.Side.RED
		for kind in blocks:
			var at := BattleMap.CASTLE + Vector2(blocks[kind].x, blocks[kind].z)
			items.append({"kind": kind, "at": BattleMap.mirror(at) if red else at,
				"yaw": 180.0 if red else 0.0, "size": 1.0, "side": side})
	return items


## Thêm `count` vật, mỗi lần một cặp, ở những chỗ mà `suits` nhận.
static func _scatter(items: Array[Dictionary], taken: Dictionary[Vector2i, Vector2], count: int,
		kinds: Dictionary[StringName, Array], rng: RandomNumberGenerator, machines: Array[MachineState], suits: Callable) -> void:
	var placed := 0
	for attempt in count * TRIES_EACH:
		if placed >= count:
			return
		var at := Vector2(rng.randf_range(MARGIN, TerrainField.SIZE_X - 1 - MARGIN),
			rng.randf_range(MARGIN, TerrainField.SIZE_Z - 1 - MARGIN))
		var twin := BattleMap.mirror(at)
		if not suits.call(at) or at.distance_to(twin) < SPACING or _crowded(at, taken, SPACING) \
				or not _allowed(at, machines) or not _allowed(twin, machines):
			continue
		var kind := _pick(kinds, rng.randf())
		var size := rng.randf_range(kinds[kind][1], kinds[kind][2])
		var yaw := rng.randf_range(-180.0, 180.0)
		items.append({"kind": kind, "at": at, "yaw": yaw, "size": size})
		items.append({"kind": kind, "at": twin, "yaw": wrapf(yaw + 180.0, -180.0, 180.0), "size": size})
		taken[Vector2i(at / CELL)] = at
		taken[Vector2i(twin / CELL)] = twin
		placed += 2
	if placed < count:
		push_error("Chỉ đặt được %d trên %d vật" % [placed, count])


## Nơi duy nhất quyết định một chỗ có được đặt vật hay không.
## `by_trail` là có phải xét đường mòn không, vì xét khá lâu.
static func _allowed(at: Vector2, machines: Array[MachineState], by_trail := true) -> bool:
	for spot: Vector2 in [at, BattleMap.mirror(at)]:
		if spot.distance_to(BattleMap.CASTLE) < CASTLE_CLEAR or spot.distance_to(BattleMap.VILLAGE) < VILLAGE_CLEAR:
			return false
	for machine in machines:
		if at.distance_to(machine.xz) < MACHINE_CLEAR:
			return false
	if not by_trail:
		return true
	for path in BattleMap.PATHS:
		for i in path.size() - 1:
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, path[i], path[i + 1])) < PATH_CLEAR:
				return false
	return true


static func _crowded(at: Vector2, taken: Dictionary[Vector2i, Vector2], spacing: float) -> bool:
	var cell := Vector2i(at / CELL)
	for z in range(cell.y - 2, cell.y + 3):
		for x in range(cell.x - 2, cell.x + 3):
			if taken.get(Vector2i(x, z), Vector2.INF).distance_to(at) < spacing:
				return true
	return false


## `column` là cột chứa tỉ lệ trong bảng các loại.
static func _pick(kinds: Dictionary[StringName, Array], chance: float, column := 0) -> StringName:
	for kind in kinds:
		chance -= kinds[kind][column]
		if chance < 0.0:
			return kind
	return kinds.keys().back()
