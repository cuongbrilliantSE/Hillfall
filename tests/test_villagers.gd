extends RefCounted
## Dân hai làng: đứng trên đất, không xuyên nhà hay xuyên nhau, chạy trốn rồi quay lại, sống sót khi làng vỡ,
## và không đụng tới trận.

const BLUE := MachineState.Side.BLUE
const RED := MachineState.Side.RED
const FRAME := 1.0 / 60.0
const EACH := 12
const WORKS: Array[StringName] = [&"chop", &"haul", &"hoe", &"hammer", &"sell", &"sit"]
## Vật đặc trong khung của lò rèn và quầy chợ (x, z), để thử không ai đi xuyên: bếp, đe, bể nước; bàn, hai thùng.
const FORGE_SOLIDS: Array[Rect2] = [Rect2(-1.07, -0.07, 0.95, 1.24), Rect2(0.24, -0.82, 0.22, 0.54), Rect2(-1.0, -1.3, 0.9, 0.5)]
const STALL_SOLIDS: Array[Rect2] = [Rect2(0.02, -1.05, 0.6, 2.1), Rect2(-0.66, -0.71, 0.42, 0.42), Rect2(-0.66, 0.34, 0.42, 0.42)]

var c := Tuning.new()


## Hai làng với dân của nó, không có cảnh chính.
class Rig:
	var field: TerrainField
	var village := VillageView.new()
	var view := VillagersView.new()
	var settler: SoilSettler

	func _init(c: Tuning) -> void:
		field = BattleMap.build(c)
		village.build(field)
		view.setup(field, village.props)
		field.take_changed()
		settler = SoilSettler.new(field, c)

	func people() -> Array[Dictionary]:
		return view.villagers.people()

	func of(side: MachineState.Side) -> Array[Dictionary]:
		return people().filter(func(person: Dictionary) -> bool: return person.side == side)

	func run(seconds: float, seen := func() -> void: pass, delta := FRAME) -> void:
		for i in roundi(seconds / delta):
			view.villagers.step(delta)
			seen.call()

	## Đào hố rồi cho đất trượt dần, như BoardView làm trong trận. `seen` chạy sau mỗi khung.
	func hit(at: Vector2, c: Tuning, seen := func() -> void: pass) -> float:
		var radius := field.dig_crater(at, 190000.0, c)
		village.clear_crater(at, radius)
		view.alarm(at, radius)
		settler.begin()
		for i in 90:
			settler.step(50.0, 2)
			refresh()
			view.villagers.step(FRAME)
			seen.call()
		settler.finish(5000.0)
		refresh()
		return radius

	func refresh() -> void:
		var area := field.take_changed()
		village.refresh(area)
		view.ground_changed(area)

	func free_all() -> void:
		village.free()
		view.free()


func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _middle(side: MachineState.Side) -> Vector2:
	return BattleMap.VILLAGE if side == BLUE else BattleMap.mirror(BattleMap.VILLAGE)


## Chân móng thật của nhà trong mô hình (x, z), không kể mái chìa hay bậc cửa.
func _foot(mesh: Mesh) -> Rect2:
	var low := mesh.get_aabb().position.y + 0.05
	var foot := Rect2(Vector2.INF, Vector2.ZERO)
	for surface in mesh.get_surface_count():
		for point: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			if point.y < low:
				var at := Vector2(point.x, point.z)
				foot = foot.expand(at) if foot.position.is_finite() else Rect2(at, Vector2.ZERO)
	return foot


## Các khối đặc của những vật còn đứng: [vật, về hệ của vật, các ô chữ nhật, bán kính tròn].
func _solids(village: VillageView) -> Array[Array]:
	var found: Array[Array] = []
	for prop in village.props:
		if prop.state != PropsView.State.STANDING:
			continue
		var back := Transform3D(prop.upright, Vector3(prop.at.x, 0, prop.at.y)).affine_inverse()
		var boxes: Array[Rect2] = []
		var round := 0.0
		if prop.kind in VillageLayout.HOUSES or prop.kind == &"barn":
			boxes = [_foot(prop.mesh)]
		match prop.kind:
			&"well": round = 0.72
			&"fire": round = 0.74
			&"forge": boxes = FORGE_SOLIDS
			&"stall": boxes = STALL_SOLIDS
			&"woodpile": boxes = [Rect2(-0.6, -0.95, 0.75, 1.9)]
			&"cart": boxes = [Rect2(-0.7, -0.6, 1.4, 1.2)]
			&"field": boxes = [Rect2(-0.9, -1.8, 1.8, 3.6)]
		if round > 0.0 or not boxes.is_empty():
			found.append([prop, back, boxes, round])
	return found


## Tên vật mà `at` nằm bên trong; không có thì rỗng.
func _inside(solids: Array[Array], at: Vector2) -> StringName:
	for solid in solids:
		if (solid[0] as PropsView.Prop).at.distance_squared_to(at) > 16.0:
			continue
		var p := (solid[1] as Transform3D) * Vector3(at.x, 0, at.y)
		if Vector2(p.x, p.z).length() < solid[3] or solid[2].any(func(box: Rect2) -> bool: return box.has_point(Vector2(p.x, p.z))):
			return solid[0].kind
	return &""


## Hai người đang hiện gần nhau nhất.
func _closest(people: Array[Dictionary]) -> float:
	var nearest := INF
	for i in people.size():
		for j in range(i + 1, people.size()):
			if not people[i].hidden and not people[j].hidden:
				nearest = minf(nearest, (people[i].at as Vector3).distance_to(people[j].at))
	return nearest


func test_people_stay_on_the_ground(t: Checks) -> void:
	var rig := Rig.new(c)
	t.ok(rig.of(BLUE).size() == EACH and rig.of(RED).size() == EACH, "mỗi làng 12 người")
	var solids := _solids(rig.village)
	var bounds := rig.field.bounds()
	# [đất lệch nhiều nhất]; ai đã làm việc gì; ai đã về nhà sau khi làm.
	var worst := [0.0]
	var wrong := {}
	var works := {}
	var worked := {}
	var back := {}
	rig.run(120.0, func() -> void:
		var people := rig.people()
		for i in people.size():
			var person := people[i]
			if person.pose in WORKS or person.pose == &"buy":
				works.get_or_add(person.pose, {})[person.side] = true
				worked[i] = true
			if person.hidden:
				if worked.has(i):
					back[i] = true
				continue
			var at := _flat(person.at)
			worst[0] = maxf(worst[0], absf(person.at.y - rig.field.height_at(at.x, at.y)))
			if not bounds.has_point(at):
				wrong["ra khỏi bản đồ"] = at
			var inside := _inside(solids, at)
			if inside != &"":
				wrong["người %d trong %s" % [i, inside]] = at)
	t.ok(worst[0] < 0.2, "chân lệch đất %.3f m" % worst[0])
	t.ok(wrong.is_empty(), "%s" % wrong)
	for work in WORKS:
		t.ok(works.get(work, {}).size() == 2, "hai làng đều có người làm việc %s" % work)
	t.ok(back.size() == 2 * EACH, "%d người đã làm xong một việc và về nhà" % back.size())
	rig.free_all()


## Nổ cách 30 m, từ nhiều phía và vào nhiều lúc.
func test_people_flee_and_return(t: Checks) -> void:
	for number in 6:
		var rig := Rig.new(c)
		rig.run(3.0 + number * 4.3)
		var side: MachineState.Side = BLUE if number % 2 == 0 else RED
		var at := _middle(side) + Vector2.from_angle(number * 1.1) * 30.0
		var name := "lần %d" % number
		rig.view.alarm(at, 0.0)
		var other := RED if side == BLUE else BLUE
		var busy := {}
		rig.run(8.0, func() -> void:
			for person in rig.of(other):
				busy[person.pose] = true)
		for person in rig.of(side):
			var away := _flat(person.at).distance_to(at)
			t.ok(person.hidden or away > 40.0, "%s: còn người ở ngoài, cách chỗ nổ %.1f m, %s" % [name, away, person.pose])
		t.ok(not (busy.has(&"run") or busy.has(&"cower")), "%s: làng kia không ai chạy" % name)
		t.ok(rig.of(other).any(func(person: Dictionary) -> bool: return person.pose in WORKS), "%s: làng kia vẫn làm việc" % name)
		var again := {}
		rig.run(25.0, func() -> void:
			var people := rig.of(side)
			for i in people.size():
				if people[i].pose in WORKS or people[i].pose == &"buy":
					again[i] = true)
		t.ok(again.size() >= 10, "%s: yên rồi thì %d người làm lại" % [name, again.size()])
		rig.free_all()


## Đất chưa yên đủ 6 giây thì chưa ai ra.
func test_people_wait_for_quiet(t: Checks) -> void:
	var rig := Rig.new(c)
	rig.run(5.0)
	var at := BattleMap.VILLAGE + Vector2(30, 0)
	rig.view.alarm(at, 0.0)
	rig.run(5.0)
	rig.view.ground_changed(Rect2i(105, 185, 10, 10))
	rig.run(5.5)
	t.ok(rig.of(BLUE).all(func(person: Dictionary) -> bool: return person.hidden), "đất vừa sụt thêm nên còn trốn")
	rig.run(12.0)
	t.ok(rig.of(BLUE).any(func(person: Dictionary) -> bool: return not person.hidden), "rồi lại ra")
	rig.free_all()


## Năm hố vào giữa làng, rồi vỡ hết nhà.
func test_people_survive_a_broken_village(t: Checks) -> void:
	for number in 3:
		var rig := Rig.new(c)
		var rng := RandomNumberGenerator.new()
		rng.seed = 40 + number
		rig.run(4.0 + number * 3.0)
		var pits: Array[Array] = []
		var inside := {}
		var spots := [BattleMap.VILLAGE, BattleMap.VILLAGE + Vector2(-9, 0), BattleMap.VILLAGE + Vector2(6, 9),
			BattleMap.VILLAGE + Vector2(-3, 9), BattleMap.VILLAGE + Vector2(-9, 8)]
		for spot: Vector2 in spots:
			var at := spot + Vector2.from_angle(rng.randf() * TAU) * 1.5
			var radius := rig.hit(at, c)
			pits.append([at, radius])
			rig.run(rng.randf_range(0.5, 5.0))
		rig.run(8.0)
		for person in rig.of(BLUE):
			if person.hidden:
				continue
			for pit in pits:
				t.ok(_flat(person.at).distance_to(pit[0]) > pit[1], "loạt %d: người kẹt trong hố ở %s" % [number, person.at])
		# Không còn nhà nào: ai cũng ở ngoài, chạy xa.
		for prop in rig.village.props:
			if prop.kind in VillageLayout.HOUSES and prop.at.distance_to(BattleMap.VILLAGE) < 17.0 and prop.state == PropsView.State.STANDING:
				rig.hit(prop.at, c)
		var last := BattleMap.VILLAGE + Vector2(2, 2)
		rig.hit(last, c)
		rig.run(11.0)
		for person in rig.of(BLUE):
			t.ok(not person.hidden, "loạt %d: hết nhà thì không ai trốn trong nhà" % number)
			t.ok(_flat(person.at).distance_to(last) > 40.0, "loạt %d: chạy xa được %.1f m" % [number, _flat(person.at).distance_to(last)])
		var works := {}
		rig.run(60.0, func() -> void:
			for person in rig.of(BLUE):
				works[person.pose] = true
				t.ok(is_finite(person.at.y) and rig.field.bounds().has_point(_flat(person.at)), "loạt %d: còn trong bản đồ" % number))
		t.ok(works.has(&"walk"), "loạt %d: hết nhà vẫn quay về: %s" % [number, works.keys()])
		t.ok(rig.of(RED).all(func(person: Dictionary) -> bool: return person.pose != &"run"), "loạt %d: làng Đỏ không chạy" % number)
		rig.free_all()


## Làng trúng tới 15 phát, đổ dần: suốt lúc đó không ai xuyên vật còn đứng, không ai chồng lên ai, và không ai
## đợi mãi. Mỗi hàm vài hạt giống để chia được ra nhiều tiến trình.
func test_people_keep_apart_after_many_hits_1(t: Checks) -> void:
	for number in [1, 2]:
		_check_many_hits(t, number)


func test_people_keep_apart_after_many_hits_2(t: Checks) -> void:
	for number in [3, 4]:
		_check_many_hits(t, number)


func test_people_keep_apart_after_many_hits_3(t: Checks) -> void:
	for number in [5, 6]:
		_check_many_hits(t, number)


func _check_many_hits(t: Checks, number: int) -> void:
	const STEP := 1.0 / 30.0
	var rig := Rig.new(c)
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	var state := {"solids": _solids(rig.village), "hits": 0, "frame": 0}
	var close := {}
	var through := {}
	# Trong lúc yên, ai muốn đi mà bị vướng được bao lâu; lâu nhất bao nhiêu giây.
	var blocked := {}
	var waited := [0.0]
	# Người đi lệch chỗ đã tính trước (chỗ mọi người dựa vào để tránh) nhiều nhất bao nhiêu mét.
	var astray := [0.0]
	var look := func() -> void:
		state.frame += 1
		var everyone := rig.view.villagers.everyone
		for person in everyone:
			var ready: bool = person.steps.arrived() and person.timer <= Villagers.RETRY and not rig.view.villagers._yards[person.side].alarmed
			blocked[person] = blocked.get(person, 0.0) + STEP if ready else 0.0
			waited[0] = maxf(waited[0], blocked[person])
			if not person.hidden:
				var ticks: float = (rig.view.villagers._clock - person.left) / Villagers.TICK
				astray[0] = maxf(astray[0], person.steps.at.distance_to(Villagers._along(person.track, int(ticks), ticks - int(ticks))))
		if state.frame % 3 != 0:
			return
		var people := rig.of(BLUE)
		var gap := _closest(people)
		if gap < 0.45:
			close[state.hits] = minf(gap, close.get(state.hits, INF))
		for i in EACH:
			if not people[i].hidden:
				var inside := _inside(state.solids, _flat(people[i].at))
				if inside != &"":
					through["phát %d, người %d trong %s" % [state.hits, i, inside]] = _flat(people[i].at)
	rig.run(5.0, look, STEP)
	for hit in 15:
		state.hits += 1
		var at := BattleMap.VILLAGE + Vector2.from_angle(rng.randf() * TAU) * 14.0 * sqrt(rng.randf())
		rig.hit(at, c, func() -> void:
			state.solids = _solids(rig.village)
			look.call())
		state.solids = _solids(rig.village)
		# Có lúc bắn dồn, có lúc đủ lâu để dân ra làm lại.
		rig.run(rng.randf_range(3.0, 24.0), look, STEP)
	rig.run(100.0, look, STEP)
	t.ok(close.is_empty(), "hạt %d: hai người chồng lên nhau, phát → khoảng cách: %s" % [number, close])
	t.ok(through.is_empty(), "hạt %d: đi xuyên: %s" % [number, through])
	t.ok(astray[0] < 0.25, "hạt %d: đi lệch chỗ đã tính %.2f m" % [number, astray[0]])
	t.ok(waited[0] < 45.0, "hạt %d: có người đợi %.0f giây" % [number, waited[0]])
	rig.free_all()


## Ai đứng trong hố lúc nó hiện ra thì hiện ở mép hố rồi chạy.
func test_people_in_a_crater_start_at_its_edge(t: Checks) -> void:
	var tried := 0
	for number in 8:
		var rig := Rig.new(c)
		rig.run(2.0 + number * 2.7)
		var victim := -1
		var people := rig.people()
		for i in EACH:
			if not people[i].hidden and _flat(people[i].at).distance_to(BattleMap.VILLAGE) < 16.0:
				victim = i
				break
		if victim < 0:
			rig.free_all()
			continue
		tried += 1
		var at := _flat(people[victim].at) + Vector2(0.4, 0.3)
		var radius := rig.field.dig_crater(at, 190000.0, c)
		rig.village.clear_crater(at, radius)
		rig.view.alarm(at, radius)
		for person in rig.of(BLUE):
			var away := _flat(person.at).distance_to(at)
			t.ok(person.hidden or away > radius, "lần %d: còn người trong hố, cách tâm %.1f m" % [number, away])
		var start := _flat(rig.people()[victim].at)
		t.ok(start.distance_to(at) < radius + 3.0, "lần %d: hiện ra ở mép hố, cách tâm %.1f m" % [number, start.distance_to(at)])
		t.ok(_closest(rig.of(BLUE)) > 0.45, "lần %d: ở mép hố không ai chồng lên ai" % number)
		rig.refresh()
		var ran := [false]
		rig.run(2.5, func() -> void: ran[0] = ran[0] or rig.people()[victim].pose == &"run")
		t.ok(ran[0], "lần %d: rồi chạy" % number)
		rig.free_all()
	t.ok(tried >= 5, "đã thử %d lần" % tried)


## R21: nhà đã đổ, và nhà còn đứng mà cửa bị lấp quá nửa, đều không phải chỗ trốn.
func test_only_usable_houses_hide_people(t: Checks) -> void:
	for how: StringName in [&"đổ", &"lấp cửa"]:
		var rig := Rig.new(c)
		rig.run(9.0)
		var homes: Array[PropsView.Prop] = rig.village.props.slice(0, rig.village.props.size() / 2).filter(
			func(prop: PropsView.Prop) -> bool: return prop.kind in VillageLayout.HOUSES)
		var spots := VillageLayout.thresholds(BLUE)
		var good := 0
		for i in homes.size():
			if i == good:
				continue
			if how == &"đổ":
				homes[i].state = PropsView.State.FALLEN
			else:
				# Nâng đất ngay trước cửa, không đụng tới giữa nhà.
				for z in range(int(spots[i].y) - 1, int(spots[i].y) + 3):
					for x in range(int(spots[i].x) - 1, int(spots[i].x) + 3):
						if Vector2(x, z).distance_to(homes[i].at) > 1.0:
							rig.field.heights[z * TerrainField.SIZE_X + x] += 1.4
		rig.view.ground_changed(Rect2i(60, 170, 40, 40))
		rig.view.alarm(BattleMap.VILLAGE + Vector2(25, 0), 0.0)
		var hid := {}
		var wrong := {}
		rig.run(8.0, func() -> void:
			var people := rig.of(BLUE)
			for i in people.size():
				if people[i].hidden:
					hid[i] = true
					if _flat(people[i].at).distance_to(spots[good]) > 1.0:
						wrong[i] = _flat(people[i].at))
		t.ok(hid.size() == EACH, "%s: %d người vào được căn nhà còn tốt" % [how, hid.size()])
		t.ok(wrong.is_empty(), "%s: trốn vào nhà không dùng được: %s" % [how, wrong])
		rig.free_all()


func _balls(person: PersonView) -> Array[Vector3]:
	var under := Vector3(0, PersonView.BALL, PersonView.ANKLE)
	var found: Array[Vector3] = []
	for bone: StringName in [&"FootR", &"FootL"]:
		found.append(person.transform * (person.skeleton.get_bone_pose(person.skeleton.find_bone(bone)) * under))
	return found


## Đi, làm, chạy, có hố hay không: chân trụ không trượt, không ai lao đi, không ai xuyên vật hay xuyên nhau.
func test_people_move_like_people(t: Checks) -> void:
	for number in 4:
		await _check_moves(t, number)


func test_people_move_like_people_near_craters(t: Checks) -> void:
	for number in 4:
		await _check_moves(t, 10 + number)


func _check_moves(t: Checks, number: int) -> void:
	var rig := Rig.new(c)
	var rng := RandomNumberGenerator.new()
	rng.seed = 70 + number
	var craters := number >= 10
	var before: Array[Vector3] = []
	var feet: Array[Array] = []
	var shown: Array[bool] = []
	# [nhanh nhất, trượt nhiều nhất, gần nhau nhất, chân hở hay chìm nhiều nhất]
	var worst := [0.0, 0.0, INF, 0.0]
	var through := {}
	var state := {"solids": _solids(rig.village), "fresh": true}
	var look := func() -> void:
		rig.view.show_people()
		var people := rig.people()
		worst[2] = minf(worst[2], minf(_closest(people.slice(0, EACH)), _closest(people.slice(EACH))))
		for i in people.size():
			var person := rig.view.people()[i]
			var balls := _balls(person)
			var visible: bool = not people[i].hidden
			if visible and not state.fresh and shown[i]:
				worst[0] = maxf(worst[0], _flat(before[i]).distance_to(_flat(people[i].at)) / FRAME)
				var moved := INF
				var lift := INF
				for k in 2:
					lift = minf(lift, balls[k].y - rig.field.height_at(balls[k].x, balls[k].z))
					moved = minf(moved, balls[k].distance_to(feet[i][k]))
				worst[1] = maxf(worst[1], moved)
				worst[3] = maxf(worst[3], absf(lift))
			if visible:
				var inside := _inside(state.solids, _flat(people[i].at))
				if inside != &"":
					through["%d %s %s" % [i, inside, people[i].pose]] = _flat(people[i].at)
		before.assign(people.map(func(p: Dictionary) -> Vector3: return p.at))
		feet.assign(rig.view.people().map(_balls))
		shown.assign(people.map(func(p: Dictionary) -> bool: return not p.hidden))
		state.fresh = false
	rig.run(3.0 + 5.0 * rng.randf(), look)
	for round in 3:
		var at := BattleMap.VILLAGE + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(5.0, 45.0)
		if craters:
			# Người bị dời ra mép hố, và đất đang tụt, thì không so với khung trước.
			state.fresh = true
			rig.hit(at, c, func() -> void:
				state.fresh = true
				state.solids = _solids(rig.village))
			state.fresh = true
		else:
			rig.view.alarm(at, 0.0)
		rig.run(rng.randf_range(4.0, 24.0), look)
	t.ok(worst[0] > 3.5 and worst[0] <= Villagers.RUN_SPEED * 1.02 and Villagers.RUN_SPEED <= 5.0, "loạt %d: chạy nhanh nhất %.2f m/s" % [number, worst[0]])
	t.ok(worst[1] < 0.02, "loạt %d: chân trụ trượt %.3f m một khung" % [number, worst[1]])
	t.ok(worst[2] >= 0.45, "loạt %d: hai người cách nhau %.2f m" % [number, worst[2]])
	t.ok(worst[3] < 0.15, "loạt %d: chân trụ cách đất %.3f m" % [number, worst[3]])
	t.ok(through.is_empty(), "loạt %d: đi xuyên: %s" % [number, through])
	rig.free_all()


## Bốn dáng, và trẻ con thấp hẳn hơn người lớn.
func test_four_figures(t: Checks) -> void:
	var rig := Rig.new(c)
	rig.run(1.0)
	rig.view.show_people()
	for side: MachineState.Side in [BLUE, RED]:
		var heights := {}
		for i in EACH:
			var view := rig.view.people()[i + side * EACH]
			var mesh := (view.find_children("Near*", "MeshInstance3D", true, false)[0] as MeshInstance3D)
			heights.get_or_add(mesh.name, []).append(mesh.mesh.get_aabb().end.y * view.scale.y)
		t.ok(heights.size() == 4, "phe %d có %d dáng" % [side, heights.size()])
		var tops := heights.values().map(func(all: Array) -> float: return all[0])
		tops.sort()
		t.ok(tops[0] < 1.4 and tops[1] > 1.65, "phe %d: trẻ con cao %.2f m, người lớn thấp nhất %.2f m" % [side, tops[0], tops[1]])
	rig.free_all()


## Mọi thứ chạm đất hay chạm máy đều làm dân sợ, kể cả đạn nhẹ và mũi tên không đào hố; quá 60 m thì không.
func test_every_impact_scares_people(t: Checks) -> void:
	var main := await GameDriver.open()
	for radius: float in [0.0, 3.0]:
		for far: bool in [false, true]:
			for i in 2: GameDriver.press(main, KEY_F5)
			var view: VillagersView = main._board._villagers
			for i in 60: view.step(FRAME)
			var at := BattleMap.VILLAGE + Vector2(0, 62.0 if far else 50.0)
			main._board.burst(Vector3(at.x, 0, at.y), radius, Vector3.ZERO)
			var ran := false
			for i in 120:
				view.step(FRAME)
				ran = ran or view.villagers.people().any(func(person: Dictionary) -> bool: return person.pose == &"run")
			t.ok(ran != far, "bán kính hố %.0f, cách làng %.0f m" % [radius, at.distance_to(BattleMap.VILLAGE)])
	main.free()


func test_restart_resets_people(t: Checks) -> void:
	var main := await GameDriver.open()
	for i in 2: GameDriver.press(main, KEY_F5)
	var view: VillagersView = main._board._villagers
	var first := view.villagers.people().duplicate(true)
	for i in 300: view.step(FRAME)
	var later := view.villagers.people().duplicate(true)
	t.ok(later != first, "sau 5 giây thì khác")
	var at := BattleMap.VILLAGE + Vector2(4, 3)
	main._board.burst(Vector3(at.x, 0, at.y), main.flow.field.dig_crater(at, 190000.0, c), Vector3.ZERO)
	main._board.show_ground()
	for i in 60: view.step(FRAME)
	t.ok(view.villagers.people().any(func(person: Dictionary) -> bool: return person.pose == &"run"), "đang chạy trốn")
	for i in 2: GameDriver.press(main, KEY_F5)
	view = main._board._villagers
	t.ok(view.villagers.people() == first, "chơi lại thì về như đầu trận")
	t.ok(view.people().size() == 2 * EACH and view.get_children().filter(func(node: Node) -> bool: return node is PersonView).size() == 2 * EACH, "không còn người của ván trước")
	for i in 300: view.step(FRAME)
	t.ok(view.villagers.people() == later, "rồi làm đúng những việc cũ")
	main.free()


## Đánh bốn lượt, có một phát vào giữa làng; trả dữ liệu trận và số bước từ lúc chạm tới lúc Kết thúc lượt được.
func _play(with_people: bool) -> Array:
	var main := await GameDriver.open()
	main.next_seed = 11
	for i in 2: GameDriver.press(main, KEY_F5)
	if not with_people:
		main._board._villagers.free()
		main._board._villagers = VillagersView.new()
	var waits := PackedInt32Array()
	for turn in 4:
		main.flow.state.selected.aim.nudge(0.1 * turn, 0, 8.0 * turn - 10.0)
		GameDriver.press(main, KEY_SPACE)
		var impact := -1
		for i in 4000:
			main._process(FRAME)
			# Ván đối chứng không chạy chút mã nào của dân làng.
			if with_people:
				main._board._villagers.step(FRAME)
			if impact < 0 and main.flow.director.phase == ShotDirector.Phase.SETTLING:
				impact = i
				if turn == 1 and with_people:
					# Dân đang chạy hoảng cũng không làm trận chậm lại.
					main._board._villagers.alarm(BattleMap.VILLAGE, 0.0)
			if main.flow.at_rest():
				waits.append(i - impact)
				break
		GameDriver.press(main, KEY_ENTER)
		for i in 40: main._process(FRAME)
	var state: MatchState = main.flow.state
	var result := [state.side, state.round_number, state.wind.current, main.flow.field.heights.duplicate(), main.flow.field.looseness.duplicate(), waits]
	for machine in state.machines:
		result.append([machine.health, machine.standing, machine.shots, machine.aim.yaw, machine.tilt()])
	if not with_people:
		main._board._villagers.free()
	main.free()
	return result


func test_people_do_not_touch_the_match(t: Checks) -> void:
	seed(5)
	var with_people := await _play(true)
	var drawn := randi()
	seed(5)
	var without := await _play(false)
	t.ok(randi() == drawn, "không lấy số ngẫu nhiên chung")
	t.ok(with_people[1] > 1 and with_people[5].size() == 4, "đã đánh qua một vòng, chờ %s bước" % with_people[5])
	for i in with_people.size():
		t.ok(with_people[i] == without[i], "mục %d giống nhau" % i)
