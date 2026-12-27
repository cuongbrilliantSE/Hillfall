class_name VillageLayout
## Chỗ đặt nhà cửa của hai làng. Chỉ là hình: không chắn đạn, không tính vào trận.
## Mỗi vật là một phần cùng tên trong mô hình; cửa và mặt làm việc của nó hướng theo `yaw`.

const MODEL := "village"
## Tám nhà thuộc ba kiểu (house, cottage, hut), không nhà nào giống hẳn nhà nào → từ giữa nhà tới điểm trước cửa, mét.
const HOUSES: Dictionary[StringName, float] = {
	&"house_a": 2.9, &"house_b": 3.1, &"house_c": 2.9, &"cottage_a": 2.6, &"cottage_b": 2.8, &"cottage_c": 2.6,
	&"hut_a": 2.8, &"hut_b": 2.6,
}
## Bậc cửa của mỗi nhà, so với giữa nhà (ra trước, sang phải), mét; ngay sát ngoài tường.
const THRESHOLDS: Dictionary[StringName, Vector2] = {
	&"house_a": Vector2(1.72, 0.75), &"house_b": Vector2(2.07, 0.45), &"house_c": Vector2(1.72, -0.75),
	&"cottage_a": Vector2(1.57, 0.0), &"cottage_b": Vector2(1.94, -0.45), &"cottage_c": Vector2(1.57, 0.0),
	&"hut_a": Vector2(1.72, 0.0), &"hut_b": Vector2(1.57, 0.0),
}
## Sân quanh lửa và lối đi rộng mỗi bên chừng này, mét.
const YARD := 4.5
const LANE := 0.9
## Nền trơ cỏ dưới và quanh mỗi vật, bán kính mét.
const FLOORS: Dictionary[StringName, float] = {
	&"house_a": 2.8, &"house_b": 2.7, &"house_c": 2.8, &"cottage_a": 2.5, &"cottage_b": 2.3, &"cottage_c": 2.5,
	&"hut_a": 2.3, &"hut_b": 2.2,
	&"barn": 3.6, &"forge": 2.4, &"stall": 1.8, &"well": 1.5, &"woodpile": 1.4, &"cart": 1.4, &"field": 1.6,
}
## Làng Xanh: loại, chỗ so với BattleMap.VILLAGE (mét), hướng (độ). Làng Đỏ là bản đối xứng qua tâm.
const PLAN := [
	[&"house_a", Vector2(-6.04, -0.6), 2.0],
	[&"house_b", Vector2(-5.8, 7.33), -62.0],
	[&"house_c", Vector2(-11.62, -4.11), -84.0],
	[&"cottage_c", Vector2(9.9, 8.24), -54.0],
	[&"cottage_b", Vector2(4.22, 12.19), -98.0],
	[&"cottage_a", Vector2(0.19, 6.2), -80.0],
	[&"hut_a", Vector2(-13.03, 1.27), -20.0],
	[&"hut_b", Vector2(-0.85, 12.77), -103.0],
	[&"barn", Vector2(9.52, -7.41), -137.0],
	[&"forge", Vector2(5.37, 5.33), -78.0],
	[&"stall", Vector2(4.64, -8.83), -108.0],
	[&"well", Vector2(-3.74, -13.58), -152.0],
	[&"woodpile", Vector2(-4.76, 13.21), -125.0],
	[&"cart", Vector2(6.5, -12.47), -57.0],
	[&"field", Vector2(-11.8, 5.18), 88.0],
	[&"field", Vector2(-10.57, 9.53), -48.0],
	[&"fire", Vector2(0.08, 1.28), 0.0],
	[&"flag", Vector2(-2.2, 2.9), 120.0],
	[&"fence", Vector2(11.29, 10.77), 43.6],
	[&"fence", Vector2(9.42, 12.43), 52.9],
	[&"fence", Vector2(-2.40, 15.41), 98.8],
	[&"fence", Vector2(-4.83, 14.83), 108.0],
	[&"fence", Vector2(-9.27, 12.55), 126.5],
	[&"fence", Vector2(-11.16, 10.91), 135.7],
	[&"fence", Vector2(-13.28, 8.19), 148.3],
	[&"fence", Vector2(-14.42, 5.96), 157.6],
	[&"fence", Vector2(-15.18, 3.58), 166.8],
	[&"fence", Vector2(11.04, -11.02), -45.0],
	[&"fence", Vector2(13.93, -7.02), -26.8],
	[&"fence", Vector2(14.87, -4.70), -17.6],
]


## Mỗi mục như ở PropsLayout.build(), thêm {side: MachineState.Side}; Xanh trước, Đỏ sau, cùng thứ tự.
## Chỗ đặt cố định nên không đọc `_field`; hình tự đứng theo đất.
static func build(_field: TerrainField) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for side: MachineState.Side in [MachineState.Side.BLUE, MachineState.Side.RED]:
		var red := side == MachineState.Side.RED
		for piece: Array in PLAN:
			var at: Vector2 = BattleMap.VILLAGE + piece[1]
			items.append({"kind": piece[0], "at": BattleMap.mirror(at) if red else at,
				"yaw": wrapf(piece[2] + 180.0, -180.0, 180.0) if red else piece[2], "size": 1.0, "side": side})
	return items


## Điểm trên đất trước cửa từng nhà của một phe, cùng thứ tự với các nhà trong build().
static func doors(side: MachineState.Side) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for item in build(null):
		if item.side == side and item.kind in HOUSES:
			result.append(item.at + Vector2.from_angle(deg_to_rad(item.yaw)) * HOUSES[item.kind])
	return result


## Bậc cửa từng nhà của một phe, cùng thứ tự với doors().
static func thresholds(side: MachineState.Side) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for item in build(null):
		if item.side == side and item.kind in HOUSES:
			result.append(item.at + THRESHOLDS[item.kind].rotated(deg_to_rad(item.yaw)))
	return result


## Chỗ đống lửa của một phe.
static func fire(side: MachineState.Side) -> Vector2:
	for item in build(null):
		if item.side == side and item.kind == &"fire":
			return item.at
	return Vector2.INF


## Chỗ đất bùn trơ cỏ của cả hai làng, mỗi mục [đầu, cuối, bề rộng nửa lối (mét)]: sân quanh lửa, nền nhà
## và lối từ mỗi cửa, mỗi chỗ làm ra lửa.
static func bare_ground() -> Array[Array]:
	var result: Array[Array] = []
	for side: MachineState.Side in [MachineState.Side.BLUE, MachineState.Side.RED]:
		var middle := fire(side)
		result.append([middle, middle, YARD])
		for door in doors(side):
			result.append([door, middle, LANE])
		for item in build(null):
			if item.side == side and item.kind in FLOORS:
				result.append([item.at, item.at, FLOORS[item.kind]])
				if item.kind not in HOUSES:
					result.append([item.at, middle, LANE])
	return result
