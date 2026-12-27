extends RefCounted
## Chất liệu, bụi cỏ và viền tối.

const FOLDER := "res://assets/textures/"
const NAMES: Array[StringName] = [&"wood", &"wood_pale", &"rope", &"iron", &"limestone", &"cloth",
	&"leather", &"thatch", &"planks", &"masonry", &"plaster", &"shingle"]
## Khoảng trống quanh tâm máy, mét.
const CLEAR := 6.0

var c := Tuning.new()


## [đất đã vẽ, mười máy].
func _ground() -> Array:
	var field := BattleMap.build(c)
	var terrain := TerrainView.new()
	terrain.setup(field)
	return [terrain, BattleMap.machines(field, c)]


func test_every_surface_loads(t: Checks) -> void:
	for name in NAMES:
		var material := Surfaces.material(name)
		t.ok(material.albedo_texture != null, "%s có ảnh" % name)
		t.ok(material.vertex_color_use_as_albedo, "%s nhận màu đỉnh" % name)
		for texture: Texture2D in [material.albedo_texture, material.normal_texture]:
			t.ok(texture.get_image().has_mipmaps(), "%s có mipmap" % texture.resource_path)
			t.ok(maxi(texture.get_width(), texture.get_height()) <= 1024, "%s không quá 1024" % texture.resource_path)
		t.ok(Surfaces.material(name) == material, "%s dùng chung một bản" % name)


func test_textures_tile(t: Checks) -> void:
	var files := Array(DirAccess.get_files_at(FOLDER)).filter(func(file: String) -> bool: return file.ends_with(".png"))
	t.ok(files.size() >= NAMES.size(), "%d ảnh" % files.size())
	var bytes := 0
	for file: String in files:
		bytes += FileAccess.get_file_as_bytes(FOLDER + file).size()
		var image: Image = (load(FOLDER + file) as Texture2D).get_image()
		if image.is_compressed():
			image.decompress()
		image.clear_mipmaps()
		image.convert(Image.FORMAT_RGB8)
		for turned: bool in [false, true]:
			if turned:
				image.rotate_90(CLOCKWISE)
			var steps := _row_steps(image)
			var seam := steps[-1]
			steps.remove_at(steps.size() - 1)
			t.ok(seam <= Array(steps).max(), "%s, quay %s: mép lệch %.2f, trong ảnh %.2f" % [file, turned, seam, Array(steps).max()])
	t.ok(bytes < 12 * 1024 * 1024, "tổng %.1f MB" % (bytes / 1048576.0))


## Độ lệch trung bình giữa mỗi hàng và hàng kế; phần tử cuối là giữa hàng cuối và hàng đầu.
func _row_steps(image: Image) -> PackedFloat32Array:
	var data := image.get_data()
	var row := image.get_width() * 3
	var high := image.get_height()
	var steps := PackedFloat32Array()
	for y in high:
		var here := y * row
		var next := (y + 1) % high * row
		var total := 0
		# Mỗi hàng lấy cách quãng cho nhanh.
		for i in range(0, row, 7):
			total += absi(data[here + i] - data[next + i])
		steps.append(float(total) / (row / 7))
	return steps


func test_grass_keeps_machines_clear(t: Checks) -> void:
	var made := _ground()
	var machines: Array[MachineState] = made[1]
	var grass := GrassView.new()
	grass.setup(made[0], machines)
	var spots := grass.spots()
	t.ok(spots.size() > 20000, "%d bụi" % spots.size())
	var closest := INF
	for spot in spots:
		for machine in machines:
			closest = minf(closest, spot.distance_to(machine.xz))
	t.ok(closest >= CLEAR, "bụi gần máy nhất cách %.2f m" % closest)
	var nodes := grass.get_child_count()
	grass.setup(made[0], machines)
	t.ok(grass.spots() == spots and grass.get_child_count() == nodes, "dựng lại ra cùng chỗ, không thừa nút")
	var other := GrassView.new()
	other.setup(made[0], machines)
	t.ok(other.spots() == spots, "bản khác cũng ra cùng chỗ")
	for node: Node in [grass, other, made[0]]:
		node.free()


## Tầng cây thấp: rậm ở mép rừng, thưa ở bãi trống, dựng lại ra cùng chỗ, và không thừa nút.
func test_undergrowth_thickens_at_the_forest_edge(t: Checks) -> void:
	var made := _ground()
	var machines: Array[MachineState] = made[1]
	var items := PropsLayout.build(BattleMap.build(c), machines)
	var terrain: TerrainView = made[0]
	terrain.plant(items, machines)
	var view := UndergrowthView.new()
	view.setup(terrain, items, machines)
	var woods := TerrainView.forest_image(items, machines)
	var area := [0, 0]
	for z in woods.get_height():
		for x in woods.get_width():
			var shade := woods.get_pixel(x, z).r
			if shade < 0.02 or (shade > 0.1 and shade < 0.6):
				area[0 if shade < 0.02 else 1] += 1
	var plants := [0, 0]
	var inside := 0
	for kind in UndergrowthView.SIZES:
		var spots := view.spots(kind)
		t.ok(spots.size() > 50, "%d %s" % [spots.size(), kind])
		for spot in spots:
			for castle: Vector2 in [BattleMap.CASTLE, BattleMap.mirror(BattleMap.CASTLE)]:
				if spot.distance_to(castle) < TerrainView.CASTLE_YARD:
					inside += 1
			var shade := woods.get_pixelv(Vector2i((spot / PropsLayout.WOODS_STEP).round())).r
			if shade < 0.02 or (shade > 0.1 and shade < 0.6):
				plants[0 if shade < 0.02 else 1] += 1
	t.ok(inside == 0, "%d cây mọc trong thành" % inside)
	var open: float = plants[0] / float(area[0])
	var edge: float = plants[1] / float(area[1])
	t.ok(edge > open * 1.8, "mỗi ô đất: mép rừng %.2f cây, bãi trống %.2f cây" % [edge, open])
	var nodes := view.get_child_count()
	var ferns := view.spots(&"fern")
	view.setup(terrain, items, machines)
	t.ok(view.get_child_count() == nodes and view.spots(&"fern") == ferns, "dựng lại ra cùng chỗ")
	for node: Node in [view, terrain]:
		node.free()


## Hố phải nhận ra ngay: đất tơi sáng hơn nền rừng, và khác màu mọi thứ hay nằm quanh hố.
func test_fresh_soil_stands_out(t: Checks) -> void:
	var soil := _lab(TerrainView.DIRT)
	# Nâu đất tự nhiên: cùng sắc với bùn, không ngả cam.
	for tone: Color in [TerrainView.DIRT, TerrainView.DAMP, TerrainView.RIM]:
		t.ok(tone.s <= TerrainView.MUD.s + 0.02, "đất tơi %s không rực hơn bùn (%.2f)" % [tone.to_html(false), tone.s])
		t.ok(absf(tone.h - TerrainView.MUD.h) < 0.03, "đất tơi %s cùng sắc với bùn" % tone.to_html(false))
	t.ok(soil.x - _lab(TerrainView.FOREST_FLOOR).x > 16.0, "đất tơi sáng hơn hẳn nền rừng")
	t.ok(soil.x - _lab(TerrainView.GRASS).x > 5.0, "đất tơi sáng hơn cỏ")
	t.ok(_lab(TerrainView.PATH).x - soil.x > 8.0, "đất tơi sẫm hơn đường mòn")
	t.ok(soil.x - _lab(TerrainView.DAMP).x > 6.0, "lòng hố ẩm, sẫm hơn")
	t.ok(_lab(TerrainView.RIM).x - soil.x > 4.0 and _lab(TerrainView.RIM).x < _lab(TerrainView.PATH).x - 4.0, "vành hố hơi nhạt, không như cát")
	for other: Array in [["nền rừng", TerrainView.FOREST_FLOOR], ["cỏ", TerrainView.GRASS], ["cỏ khô", TerrainView.DRY_GRASS],
			["rêu", TerrainView.MOSS], ["đường mòn", TerrainView.PATH], ["đá", TerrainView.ROCK]]:
		var away := soil.distance_to(_lab(other[1]))
		t.ok(away > 11.0, "đất tơi cách %s %.0f" % [other[0], away])


## CIELAB, để khoảng cách giữa hai màu gần với mức mắt thấy khác nhau.
func _lab(color: Color) -> Vector3:
	var line := color.srgb_to_linear()
	var bend := func(v: float) -> float: return pow(v, 1.0 / 3.0) if v > 0.008856 else 7.787 * v + 16.0 / 116.0
	var x: float = bend.call((0.4124 * line.r + 0.3576 * line.g + 0.1805 * line.b) / 0.9505)
	var y: float = bend.call(0.2126 * line.r + 0.7152 * line.g + 0.0722 * line.b)
	var z: float = bend.call((0.0193 * line.r + 0.1192 * line.g + 0.9505 * line.b) / 1.089)
	return Vector3(116.0 * y - 16.0, 500.0 * (x - y), 200.0 * (y - z))


## Nền rừng: tối dưới các mảng cây, bằng 0 ở đường mòn giữa bãi trống; bãi quanh máy được đánh dấu.
func test_forest_map_follows_the_trees(t: Checks) -> void:
	var field := BattleMap.build(c)
	var machines := BattleMap.machines(field, c)
	var items := PropsLayout.build(field, machines)
	var woods := TerrainView.forest_image(items, machines)
	var deep := 0
	for z in woods.get_height():
		for x in woods.get_width():
			deep += 1 if woods.get_pixel(x, z).r > 0.7 else 0
	var share := float(deep) / (woods.get_width() * woods.get_height())
	t.ok(share > 0.25 and share < 0.75, "rừng kín phủ %.0f%% bàn" % (share * 100.0))
	for machine in machines:
		var pixel := woods.get_pixelv(Vector2i((machine.xz / PropsLayout.WOODS_STEP).round()))
		t.ok(pixel.r == 0.0 and pixel.g == 1.0, "%s đứng ở bãi trống" % machine.label())
	t.ok(TerrainView.forest_image([], []).get_pixel(5, 5) == Color(0, 0, 0), "chưa trồng thì trống")


## Đổi mức qua lại giữa trận, có phát bắn làm đổi đất ở giữa.
func test_low_turns_grass_off(t: Checks) -> void:
	var main := await GameDriver.open()
	var board: BoardView = main._board
	var grass: GrassView = board.find_children("*", "GrassView", true, false)[0]
	var low_plants: UndergrowthView = board.find_children("*", "UndergrowthView", true, false)[0]
	t.ok(grass.visible and low_plants.visible and board.light.vignette_shown(), "mức Cao có cỏ và viền tối")
	for high: bool in [false, true, true, false]:
		board.set_high(high)
		t.ok(grass.visible == high and low_plants.visible == high, "cỏ khi mức cao là %s" % high)
		t.ok(board.light.vignette_shown() == high, "viền tối khi mức cao là %s" % high)
		GameDriver.press(main, KEY_SPACE)
		GameDriver.press(main, KEY_SPACE)
		main._process(0.05)
	board.set_high(true)
	t.ok(grass.visible and board.light.vignette_shown(), "bật lại được")
	main.free()


## Đá và thành mang chất liệu phủ theo ba trục vì mô hình không có tọa độ ảnh; cây thì có, và mang tấm ảnh lá.
func test_props_wear_triplanar_surfaces(t: Checks) -> void:
	var field := BattleMap.build(c)
	var props := PropsView.new()
	props.setup(field, PropsLayout.build(field, BattleMap.machines(field, c)))
	var rocks := 0
	var trees := 0
	for batch: MultiMeshInstance3D in props.get_children():
		if batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var leaves := batch.material_override as ShaderMaterial
		if leaves == null:
			rocks += 1
			_check_wrapped(t, batch.material_override, "đá")
		else:
			trees += 1
			t.ok(leaves.get_shader_parameter("sheet") == Surfaces.texture(&"foliage"), "cây mang tấm ảnh lá")
	t.ok(rocks > 0 and trees > 0, "%d lô đá, %d lô cây" % [rocks, trees])
	props.free()
	var castles := CastleView.new()
	castles.build(field)
	for block in castles.props:
		_check_wrapped(t, block.mesh.surface_get_material(0), str(block.kind))
	castles.free()


func _check_wrapped(t: Checks, material: Material, label: String) -> void:
	var paint := material as StandardMaterial3D
	t.ok(paint != null and paint.uv1_triplanar and paint.albedo_texture != null and paint.vertex_color_use_as_albedo,
		"%s: phủ ba trục, giữ màu đỉnh" % label)
