class_name TrainingMap
## Bản đồ tập cố định, chỉ còn dùng cho kiểm thử.

const MACHINE_XZ := Vector2(60, 160)
const ENEMY_XZ := Vector2(340, 185)

const NOISE_HEIGHT := 1.5

## x, z, cao, bán kính, bán kính đỉnh phẳng
const HILLS := [
	[60.0, 160.0, 14.0, 45.0, 10.0],
	[180.0, 110.0, 30.0, 55.0, 0.0],
	[240.0, 215.0, 26.0, 48.0, 0.0],
	[350.0, 185.0, 20.0, 45.0, 10.0],
	[430.0, 90.0, 34.0, 60.0, 0.0],
]


static func build(c: Tuning = Tuning.new()) -> TerrainField:
	var field := TerrainField.new()
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.01
	for z in TerrainField.SIZE_Z:
		for x in TerrainField.SIZE_X:
			var height := noise.get_noise_2d(x, z) * NOISE_HEIGHT
			for hill: Array in HILLS:
				height += BattleMap.hill_height(hill, x, z)
			field.heights[z * TerrainField.SIZE_X + x] = height
	field.set_bedrock(c.soil_depth)
	return field
