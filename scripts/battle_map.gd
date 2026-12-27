class_name BattleMap
## Bản đồ trận đấu: đối xứng qua tâm, mỗi phe năm máy. Cũng giữ công thức đồi dùng chung.

## Phe Xanh, máy 1 đến 5; phe Đỏ là điểm đối xứng qua tâm.
const BLUE_XZ: Array[Vector2] = [
	Vector2(63, 66), Vector2(40, 162), Vector2(67, 250), Vector2(128, 118), Vector2(122, 208)]
## Ba máy đầu mỗi phe là trebuchet, còn lại là ballista.
const TREBUCHETS := 3
## Chỗ của thành phe Xanh; thành Đỏ là điểm đối xứng qua tâm.
const CASTLE := Vector2(20, 110)
## Giữa làng phe Xanh, và mọi vật của làng nằm trong bán kính này (mét); làng Đỏ là điểm đối xứng qua tâm.
const VILLAGE := Vector2(80, 190)
const VILLAGE_RADIUS := 16.0

## Đường mòn nối cổng thành với các máy và hai phe với nhau, chỉ để tô màu đất. Có đủ cả bản đối xứng.
static var PATHS: Array[PackedVector2Array] = _trails([
	[Vector2(31, 110), Vector2(37, 113), Vector2(41, 136), Vector2(40, 162), Vector2(78, 184), Vector2(122, 208),
		Vector2(172, 198), Vector2(214, 172), Vector2(256, 160)],
	[Vector2(31, 110), Vector2(37, 107), Vector2(46, 88), Vector2(63, 66)],
	[Vector2(40, 162), Vector2(48, 198), Vector2(76, 222), Vector2(67, 250)],
	[Vector2(78, 184), Vector2(92, 158), Vector2(114, 144), Vector2(128, 118)],
	[Vector2(63, 66), Vector2(104, 58), Vector2(146, 36), Vector2(200, 20), Vector2(252, 26),
		Vector2(276, 68), Vector2(274, 116), Vector2(256, 160)],
	[Vector2(122, 208), Vector2(160, 228), Vector2(204, 230), Vector2(238, 204)],
])
## Mỗi đoạn giữa hai điểm của đường mòn chia làm mấy khúc cho cong đều.
const TRAIL_STEPS := 4

const NOISE_HEIGHT := 1.2

## x, z, cao, bán kính, bán kính đỉnh phẳng; mỗi đồi có thêm bản đối xứng.
const HILLS := [
	[52.0, 66.0, 22.0, 46.0, 10.0],
	[56.0, 250.0, 22.0, 46.0, 10.0],
	[118.0, 118.0, 14.0, 38.0, 10.0],
	[212.0, 84.0, 30.0, 54.0, 0.0],
	[186.0, 280.0, 20.0, 40.0, 0.0],
]


static func build(c: Tuning) -> TerrainField:
	var field := TerrainField.new()
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.01
	for z in TerrainField.SIZE_Z:
		for x in TerrainField.SIZE_X:
			var twin := mirror(Vector2(x, z))
			var height := (noise.get_noise_2d(x, z) + noise.get_noise_2d(twin.x, twin.y)) * NOISE_HEIGHT
			for hill: Array in HILLS:
				height += hill_height(hill, x, z) + hill_height(hill, twin.x, twin.y)
			field.heights[z * TerrainField.SIZE_X + x] = height
	field.set_bedrock(c.soil_depth)
	return field


## Mười máy đã đặt trên `field`: Xanh 1–5 quay về +x, rồi Đỏ 1–5 quay ngược lại.
static func machines(field: TerrainField, c: Tuning) -> Array[MachineState]:
	var result: Array[MachineState] = []
	for side: MachineState.Side in [MachineState.Side.BLUE, MachineState.Side.RED]:
		var red := side == MachineState.Side.RED
		for i in BLUE_XZ.size():
			var at := mirror(BLUE_XZ[i]) if red else BLUE_XZ[i]
			var kind := MachineState.Kind.TREBUCHET if i < TREBUCHETS else MachineState.Kind.BALLISTA
			result.append(MachineState.new(at, 180.0 if red else 0.0, field, c, kind, side, i + 1))
	return result


## Điểm đối xứng qua tâm bản đồ.
static func mirror(at: Vector2) -> Vector2:
	return Vector2(TerrainField.SIZE_X - 1, TerrainField.SIZE_Z - 1) - at


## Đồi tròn: đỉnh phẳng rồi thoải dần theo cosin về 0 ở mép.
static func hill_height(hill: Array, x: float, z: float) -> float:
	var distance := Vector2(x - hill[0], z - hill[1]).length()
	if distance >= hill[3]:
		return 0.0
	var s := maxf(0.0, (distance - hill[4]) / (hill[3] - hill[4]))
	return hill[2] * 0.5 * (1.0 + cos(PI * s))


## Uốn cong các đường rồi thêm bản đối xứng của từng đường.
static func _trails(routes: Array) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for route: Array in routes:
		var trail := PackedVector2Array()
		var last := route.size() - 1
		for i in last:
			for step in TRAIL_STEPS:
				trail.append(route[i].cubic_interpolate(route[i + 1], route[maxi(i - 1, 0)],
					route[mini(i + 2, last)], float(step) / TRAIL_STEPS))
		trail.append(route[last])
		var twin := PackedVector2Array()
		for at in trail:
			twin.append(mirror(at))
		result.append(trail)
		result.append(twin)
	return result
