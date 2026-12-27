class_name Villagers
extends RefCounted
## Dân hai làng: mỗi người có một việc, đi từ cửa nhà ra chỗ làm, làm vài giây rồi mang đồ về; đạn rơi gần thì
## chạy vào nhà trốn, đất yên lại ra làm tiếp. Chỉ tính, không vẽ (xem VillagersView).
## Chỉ để xem: số ngẫu nhiên riêng, không ai chết, không đọc hay ghi dữ liệu trận.
##
## Không ai đâm vào ai vì mỗi đoạn đi được tính trọn trước lúc bước: ai định đi mà đường sẽ chạm người khác
## thì nán lại một chút rồi thử lại, lâu quá thì đổi chỗ; lúc chạy trốn thì đổi tốc độ hoặc đổi nhà.

enum Figure { FARMER, CRAFTSMAN, WOMAN, CHILD }
enum Mode { INSIDE, OUTWARD, WORK, HOMEWARD, RUN, COWER }

const SEED := 31
## Dân mỗi làng: dáng và loại chỗ làm.
const ROSTER := [
	[Figure.FARMER, &"field"], [Figure.WOMAN, &"well"], [Figure.CRAFTSMAN, &"forge"], [Figure.CHILD, &"fire"],
	[Figure.WOMAN, &"stall"], [Figure.CRAFTSMAN, &"woodpile"], [Figure.FARMER, &"field"], [Figure.FARMER, &"fire"],
	[Figure.CHILD, &"counter"], [Figure.WOMAN, &"well"], [Figure.FARMER, &"field"], [Figure.CHILD, &"fire"],
]
## Mấy người đầu danh sách đang ở chỗ làm lúc mở trận, còn lại ở trong nhà.
const AT_WORK := 9
## Việc trẻ con làm được khi mất việc của mình.
const LIGHT_WORK: Array[StringName] = [&"fire", &"counter", &"well"]
## Loại chỗ làm → các chỗ đứng: [đứng ở đâu, nhìn vào đâu, đi vào từ đâu], theo hệ của vật (ra trước, sang phải).
## "counter" là phía người mua của quầy chợ.
const PLACES := {
	&"woodpile": [[Vector2(1.2, 0.55), Vector2(0.42, 0.55), Vector2(2.0, 0.55)]],
	&"well": [[Vector2(1.12, 0.0), Vector2.ZERO, Vector2(1.95, 0.0)], [Vector2(-1.12, 0.0), Vector2.ZERO, Vector2(-1.95, 0.0)]],
	&"field": [[Vector2(1.3, -1.0), Vector2(0.5, -1.0), Vector2(2.1, -1.0)], [Vector2(1.3, 1.0), Vector2(0.5, 1.0), Vector2(2.1, 1.0)],
		[Vector2(-1.3, -1.0), Vector2(-0.5, -1.0), Vector2(-2.1, -1.0)], [Vector2(-1.3, 1.0), Vector2(-0.5, 1.0), Vector2(-2.1, 1.0)]],
	&"forge": [[Vector2(0.35, -1.24), Vector2(0.35, -0.55), Vector2(2.3, -0.7)]],
	&"stall": [[Vector2(-0.24, 0.025), Vector2(1.0, 0.025), Vector2(-1.7, 0.025)]],
	&"counter": [[Vector2(1.2, -0.5), Vector2(0.32, -0.5), Vector2(2.0, -0.5)], [Vector2(1.2, 0.6), Vector2(0.32, 0.6), Vector2(2.0, 0.6)]],
	&"fire": [[Vector2(1.62, 0.56), Vector2.ZERO, Vector2(2.35, 0.81)], [Vector2(-0.98, 1.39), Vector2.ZERO, Vector2(-1.42, 2.02)],
		[Vector2(-1.5, -0.8), Vector2.ZERO, Vector2(-2.15, -1.15)], [Vector2(-0.1, -1.7), Vector2.ZERO, Vector2(-0.15, -2.45)],
		[Vector2(1.3, -1.1), Vector2.ZERO, Vector2(1.9, -1.6)]],
}
## Loại chỗ làm → tên việc trong people(), thứ mang về, và làm từ mấy tới mấy giây.
const WORK := {
	&"woodpile": [&"chop", &"logs", 9.0, 15.0], &"well": [&"haul", &"yoke", 7.0, 10.0], &"field": [&"hoe", &"harvest", 9.0, 16.0],
	&"forge": [&"hammer", &"basket", 12.0, 20.0], &"stall": [&"sell", &"basket", 14.0, 24.0], &"counter": [&"buy", &"basket", 4.0, 7.0],
	&"fire": [&"sit", &"", 12.0, 22.0], &"": [&"stand", &"", 4.0, 9.0],
}
## Ở trong nhà giữa hai chuyến, giây.
const REST := Vector2(2.0, 7.0)

## Phần thấp của mỗi vật chắn lối đi (x, z), theo hệ của nó, mét.
const SHAPES: Dictionary[StringName, Rect2] = {
	&"house_a": Rect2(-1.6, -2.1, 3.58, 4.2), &"house_b": Rect2(-1.95, -1.48, 4.02, 2.96), &"house_c": Rect2(-1.6, -2.1, 3.58, 4.2),
	&"cottage_a": Rect2(-1.55, -2.05, 3.2, 4.1), &"cottage_b": Rect2(-1.9, -1.45, 3.82, 3.05), &"cottage_c": Rect2(-1.55, -2.05, 3.2, 4.1),
	&"hut_a": Rect2(-1.9, -1.6, 3.8, 3.2), &"hut_b": Rect2(-1.75, -1.5, 3.5, 3.0),
	&"barn": Rect2(-2.0, -2.95, 4.05, 5.9), &"forge": Rect2(-1.35, -1.55, 2.7, 3.1), &"stall": Rect2(-0.77, -1.2, 1.64, 2.4),
	&"well": Rect2(-0.72, -0.8, 1.44, 1.6), &"woodpile": Rect2(-0.62, -0.98, 1.24, 1.96), &"cart": Rect2(-1.4, -0.78, 2.95, 1.56),
	&"field": Rect2(-0.95, -1.85, 1.9, 3.7), &"fire": Rect2(-0.8, -0.8, 1.6, 1.6), &"flag": Rect2(-0.1, -0.1, 0.2, 0.2),
	&"fence": Rect2(-0.08, -1.18, 0.14, 2.36),
}
## Vật nghiêng đi thì tính cả phần thân thấp hơn chừng này; cọc đổ nằm thì tính cả chiều dài.
const HEAD_HIGH := 2.2
const LENGTHS: Dictionary[StringName, float] = {&"fence": 1.2, &"flag": 8.7}

## Người cách vật ít nhất chừng này, và chỗ đang có người đứng làm thì người khác vòng qua.
const BODY := 0.42
const ROOM := 0.85
## Cắt góc đường đi từ chừng này trước mỗi chỗ rẽ.
const CORNER := 0.5

const WALK_SPEED := 1.3
const CARRY_SPEED := 1.1
const HURRY_SPEED := 1.9
const RUN_SPEED := 4.8
const RUN_STEP := 1.05
## Trẻ con nhỏ hơn chừng này, bước cũng ngắn và chậm theo.
const CHILD_SIZE := 0.72
const CHILD_PACE := 0.84
## Đường dài hơn mức này thì đi nhanh hơn.
const LONG_WAY := 22.0

## Đạn chạm cách giữa làng trong chừng này thì cả làng chạy.
const SCARE := 60.0
## Hết nhà thì chạy tới khi cách chỗ nổ chừng này.
const AWAY := 46.0
## Đất và tiếng nổ yên bấy lâu thì thôi trốn.
const QUIET := 6.0
## Yên rồi thì từng người ló ra sau chừng này giây.
const BACK := Vector2(2.1, 7.0)
## Nghe nổ rồi bao lâu mới chạy.
const STARTLE := Vector2(0.12, 0.8)
## Cửa cao chừng này; đất lấp quá nửa, hoặc tụt xuống quá một mét, thì không ra vào được.
const DOOR_HIGH := 1.7
const DOOR_DROP := 1.0
## Đất dốc hơn mức này thì không đứng làm được.
const WORK_SLOPE := 22.0

## Hai người đi lại cách nhau ít nhất chừng này; gánh nước thì rộng hơn.
const APART := 0.72
const YOKE_APART := 1.0
## Người vừa phải dời chỗ thì hiện ra cách mọi người, và cách đường họ sắp đi, ít nhất chừng này.
const SPARE := 0.8
## Lúc chạy trốn thì chen sát hơn một chút, để cả làng kịp qua một cửa.
const RUN_APART := 0.65
const TICK := 0.1
const RETRY := 0.35
## Vướng người bấy nhiêu lần liền thì chọn chỗ khác để tới.
const TRIES := 6
## Lúc chạy trốn mà vướng người thì thử chậm lại, nhân với tốc độ chạy; vẫn vướng thì sau RUN_RETRY giây thử một
## trong RUN_GOALS chỗ gần nhất. Chưa chạy được thì đi nốt đoạn cũ, vì mọi người đã tránh sẵn, hoặc ngồi thụp.
const SLOWER: Array[float] = [1.0, 0.82, 0.66]
const RUN_RETRY := 0.05
const RUN_GOALS := 4
const DUCK_AFTER := 6
const SIT_FEET: Array[Vector2] = [Vector2(-0.13, 0.30), Vector2(0.13, 0.25)]


## Một chỗ làm.
class Place:
	var kind: StringName
	## Vật nào trong items của làng; -1 là chỗ đứng tạm.
	var piece := -1
	var stand: Vector2
	var facing: float
	var gate: Vector2
	var taken := false


class Person:
	var side: MachineState.Side
	var figure: Figure
	## Việc riêng, và nhà riêng (số thứ tự trong doors() của phe).
	var job: StringName
	var home: int
	## Nhà đang ở trong hoặc đang chạy tới; -1 là không.
	var house := -1
	var mode := Mode.INSIDE
	var place: Place
	var timer := 0.0
	var steps: Footsteps
	## Nhịp chân mỗi giây.
	var pace := 1.0
	var pose := &"stand"
	## Đang mang gì, giây từ lúc đổi `pose`, và lệch nhịp với người khác.
	var load := &""
	var since := 0.0
	var rhythm := 0.0
	var hidden := false
	## Còn bao lâu nữa mới kịp phản ứng; âm là không hoảng.
	var startle := -1.0
	## Đoạn định đi mà còn đợi người khác tránh, và đã thử mấy lần.
	var wish := {}
	var tries := 0
	## Chỗ sẽ tới sau mỗi TICK giây kể từ `left`; đi hết thì đứng ở chỗ cuối, hoặc khuất trong nhà.
	var track := PackedVector2Array()
	var left := 0.0
	var vanishes := false
	var area := Rect2()

	func size() -> float:
		return CHILD_SIZE if figure == Figure.CHILD else 1.0


class Yard:
	var side: MachineState.Side
	var middle: Vector2
	var grid: VillageGrid
	var items: Array[Dictionary] = []
	## Vật tương ứng của VillageView; rỗng thì coi như không gì đổ.
	var pieces: Array[PropsView.Prop] = []
	var states := PackedInt32Array()
	## Vùng chắn của từng vật, đã nới thêm BODY.
	var hulls: Array[PackedVector2Array] = []
	var houses := PackedInt32Array()
	var doors: Array[Vector2] = []
	var steps: Array[Vector2] = []
	var floors := PackedFloat32Array()
	var places: Array[Place] = []
	var people: Array[Person] = []
	var alarmed := false
	var calm := 0.0
	var source := Vector2.ZERO


## Cả 24 người, Xanh trước.
var everyone: Array[Person] = []

var _field: TerrainField
var _yards: Array[Yard] = []
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
## Mỗi lần step() chỉ tính nhiều nhất một đoạn đường mới, để không khung hình nào bị dồn việc.
var _planned := false


## Bắt đầu lại từ đầu trận. `items` là VillageLayout.build(), sau đó có thể thêm các vật khác phải tránh
## {at, reach (bán kính, mét)}; `pieces` là các vật của VillageView, cùng thứ tự, để biết vật nào đã đổ.
func setup(field: TerrainField, items: Array[Dictionary], pieces: Array[PropsView.Prop] = []) -> void:
	_field = field
	_rng.seed = SEED
	_clock = 0.0
	_yards.clear()
	everyone.clear()
	for side: MachineState.Side in [MachineState.Side.BLUE, MachineState.Side.RED]:
		_yards.append(_make_yard(side, items, pieces))
		_settle_people(_yards[-1])


## Tính tiếp `delta` giây.
func step(delta: float) -> void:
	_clock += delta
	_planned = false
	for yard in _yards:
		if yard.alarmed:
			yard.calm += delta
			if yard.calm >= QUIET:
				_call_back(yard)
		for person in yard.people:
			_live(yard, person, delta)


## Đạn vừa chạm ở `at`, đào hố bán kính `crater` (0 là không có hố). Gọi sau khi các vật trong hố đã mất.
func alarm(at: Vector2, crater := 0.0) -> void:
	for yard in _yards:
		if at.distance_to(yard.middle) > SCARE:
			continue
		yard.alarmed = true
		yard.calm = 0.0
		yard.source = at
		if crater > 0.0:
			yard.grid.mark_pit(at, crater)
			_look_at_pieces(yard)
		for person in yard.people:
			if person.hidden:
				continue
			if crater > 0.0 and person.steps.at.distance_to(at) < crater + 0.3:
				_put(yard, person, _edge_of(yard, person, at, crater), 0.2)
			elif person.mode != Mode.RUN or (crater > 0.0 and person.area.intersects(Rect2(at, Vector2.ZERO).grow(crater))) \
					or (person.house < 0 and person.track[-1].distance_to(at) < AWAY - 2.0):
				_scare(person)


## Đất trong vùng điểm lưới này vừa đổi; gọi sau khi VillageView đã theo đất mới.
func ground_changed(area: Rect2i) -> void:
	if not area.has_area():
		return
	var touched := Rect2(area).grow(1.0)
	for yard in _yards:
		if not touched.intersects(yard.grid.bounds()):
			continue
		if touched.intersects(Rect2(yard.middle, Vector2.ZERO).grow(SCARE)):
			yard.calm = 0.0
		_look_at_pieces(yard)
		for person in yard.people:
			if touched.intersects(person.area.grow(0.5)):
				person.steps.reground(_field)


## Mỗi người {at, yaw (radian, 0 nhìn về +z), pose, side, hidden}; Xanh trước, thứ tự không đổi.
## Người khuất trong nhà thì `at` là bậc cửa.
func people() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for person in everyone:
		result.append({"at": person.steps.spot().origin, "yaw": person.steps.yaw, "pose": person.pose, "side": person.side, "hidden": person.hidden})
	return result


## Có ai của phe này đang làm việc `pose` không.
func anyone(side: MachineState.Side, pose: StringName) -> bool:
	return _yards[side].people.any(func(person: Person) -> bool: return person.pose == pose)


# Dựng làng


func _make_yard(side: MachineState.Side, items: Array[Dictionary], pieces: Array[PropsView.Prop]) -> Yard:
	var yard := Yard.new()
	yard.side = side
	yard.middle = BattleMap.VILLAGE if side == MachineState.Side.BLUE else BattleMap.mirror(BattleMap.VILLAGE)
	yard.grid = VillageGrid.new(yard.middle)
	for i in items.size():
		var item := items[i]
		if item.has("reach"):
			if yard.middle.distance_to(item.at) < VillageGrid.HALF * VillageGrid.CELL:
				yard.grid.block(VillageGrid.circle(item.at, item.reach + BODY), 1)
		elif item.side == side:
			yard.items.append(item)
			if i < pieces.size():
				yard.pieces.append(pieces[i])
	for i in yard.items.size():
		var item := yard.items[i]
		yard.states.append(PropsView.State.STANDING)
		yard.hulls.append(_hull(item, null))
		yard.grid.block(yard.hulls[i], 1)
		if item.kind in VillageLayout.HOUSES:
			yard.houses.append(i)
			yard.floors.append(_field.height_at(item.at.x, item.at.y))
	yard.doors = VillageLayout.doors(side)
	yard.steps = VillageLayout.thresholds(side)
	for i in yard.items.size():
		for kind: StringName in [yard.items[i].kind, &"counter"] if yard.items[i].kind == &"stall" else [yard.items[i].kind]:
			for spot: Array in PLACES.get(kind, []):
				_add_place(yard, kind, i, spot)
	return yard


## Thêm một chỗ làm, trừ khi có vật khác chắn.
func _add_place(yard: Yard, kind: StringName, piece: int, spot: Array) -> void:
	var item := yard.items[piece]
	var turn := deg_to_rad(item.yaw)
	var place := Place.new()
	place.kind = kind
	place.piece = piece
	place.stand = item.at + (spot[0] as Vector2).rotated(turn)
	place.facing = Footsteps.heading(((spot[1] - spot[0]) as Vector2).rotated(turn))
	place.gate = item.at + (spot[2] as Vector2).rotated(turn)
	for i in yard.hulls.size():
		if i != piece and (Geometry2D.is_point_in_polygon(place.stand, yard.hulls[i]) or Geometry2D.is_point_in_polygon(place.gate, yard.hulls[i])):
			return
	yard.places.append(place)
	yard.grid.block(VillageGrid.circle(place.stand, ROOM), 1, true)


func _settle_people(yard: Yard) -> void:
	for i in ROSTER.size():
		var person := Person.new()
		person.side = yard.side
		person.figure = ROSTER[i][0]
		person.job = ROSTER[i][1]
		person.home = i % yard.houses.size()
		person.rhythm = _rng.randf() * 10.0
		yard.people.append(person)
		everyone.append(person)
		if i < AT_WORK:
			person.place = _find_place(yard, person)
		if person.place != null:
			person.place.taken = true
			person.steps = _standing(person, person.place.stand, person.place.facing)
			_stay(person)
			_begin_work(person)
			person.timer *= _rng.randf_range(0.2, 1.0)
		else:
			_enter(person, person.home, yard)
			person.timer *= _rng.randf_range(0.1, 0.8)


# Một ngày của một người


func _live(yard: Yard, person: Person, delta: float) -> void:
	person.since += delta
	person.timer -= delta
	if person.startle >= 0.0:
		person.startle -= delta
		if person.startle < 0.0:
			if _planned:
				person.startle = 0.0
			else:
				_flee(yard, person)
				if person.mode == Mode.RUN and person.left == _clock:
					# Vừa chạy: bước từ lần tính sau, cho khớp với chỗ mọi người đã tính là mình sẽ ở.
					return
	if not person.steps.arrived():
		person.steps.seek(person.steps.phase + delta * person.pace)
		if person.steps.arrived():
			_arrive(yard, person)
	elif person.timer <= 0.0 and not yard.alarmed and not _planned and person.startle < 0.0:
		_set_out(yard, person)


## Tới nơi rồi thì làm gì.
func _arrive(yard: Yard, person: Person) -> void:
	match person.mode:
		Mode.OUTWARD:
			_begin_work(person)
		Mode.HOMEWARD, Mode.RUN:
			if person.house >= 0:
				_enter(person, person.house, yard)
				if not _shelters(yard, person.house):
					# Nhà vừa hỏng lúc đang tới.
					_leave_house(yard, person)
			else:
				person.mode = Mode.COWER
				_act(person, &"cower")
				person.timer = _rng.randf_range(BACK.x, BACK.y)


func _begin_work(person: Person) -> void:
	person.mode = Mode.WORK
	person.load = &""
	var work: Array = WORK[person.place.kind]
	_act(person, work[0])
	person.timer = _rng.randf_range(work[2], work[3])


## Khuất vào nhà `house`.
func _enter(person: Person, house: int, yard: Yard) -> void:
	person.mode = Mode.INSIDE
	person.house = house
	person.hidden = true
	person.startle = -1.0
	person.wish = {}
	person.load = &""
	_act(person, &"inside")
	person.timer = _rng.randf_range(REST.x, REST.y)
	var out := Footsteps.heading(yard.doors[house] - yard.items[yard.houses[house]].at)
	person.steps = _standing(person, yard.steps[house], out)
	_stay(person)


## Rời chỗ đang ở: từ nhà ra chỗ làm, hoặc làm xong thì mang đồ về nhà; không còn nhà thì sang chỗ làm khác.
## Đường đi đang vướng người khác thì nán lại; đoạn đã tính vẫn giữ để lần sau chỉ phải xem còn vướng không.
func _set_out(yard: Yard, person: Person) -> void:
	_planned = true
	person.timer = RETRY
	if person.mode == Mode.INSIDE and not yard.grid.reaches(yard.doors[person.house]):
		# Cửa bị đống đổ nát bịt kín thì chui ra chỗ trống gần đó.
		_leave_house(yard, person)
		return
	var wish := person.wish
	if wish.is_empty() or wish.version != yard.grid.version or (wish.next != null and wish.next.taken):
		person.wish = _choose(yard, person)
		return
	var gap := YOKE_APART if wish.load == &"yoke" else APART
	if _closest(yard, person, wish.planned, wish.house >= 0) < gap:
		person.tries += 1
		if person.tries % TRIES == 0:
			person.wish = {}
		return
	person.tries = 0
	person.wish = {}
	if person.place != null:
		_free(yard, person)
	var next: Place = wish.next
	if next != null:
		next.taken = true
		person.place = next
		if next.piece < 0:
			yard.grid.block(VillageGrid.circle(next.stand, ROOM), 1, true)
	person.house = wish.house
	person.load = wish.load
	person.mode = Mode.HOMEWARD if person.house >= 0 else Mode.OUTWARD
	person.hidden = false
	_depart(person, wish.planned, person.house >= 0)
	_act(person, &"carry" if _is_heavy(wish.load) else &"walk")


static func _is_heavy(load: StringName) -> bool:
	return load != &"" and load != &"hoe"


## Đoạn người này muốn đi tiếp: {version, house (-1 là không về nhà), next (chỗ làm), load, planned}; không có thì rỗng.
func _choose(yard: Yard, person: Person) -> Dictionary:
	var house := -1
	if person.mode == Mode.WORK:
		# Lối về nhà mình vướng mãi thì sang nhà khác.
		house = _nearest_usable(yard, person, person.home if person.tries == 0 else -1, person.tries / TRIES)
	var load := &""
	var facing := 0.0
	var next: Place = null
	var route := PackedVector2Array()
	if house >= 0:
		load = WORK[person.place.kind][1]
		facing = Footsteps.heading(yard.items[yard.houses[house]].at - yard.doors[house])
		route = _between(yard, person, yard.doors[house], yard.steps[house])
	else:
		next = _find_place(yard, person)
		if next == null:
			return {}
		# Đồ nghề mang theo từ nhà; rìu và búa thì để sẵn ở chỗ làm.
		load = &"yoke" if next.kind == &"well" else &"hoe" if next.kind == &"field" else &""
		facing = next.facing
		route = _between(yard, person, next.gate, next.stand)
	if route.is_empty():
		return {}
	var heavy := _is_heavy(load)
	var speed := CARRY_SPEED if heavy else WALK_SPEED
	var path := _rounded(person.steps.at, route)
	if not heavy and _length(person.steps.at, path) > LONG_WAY:
		speed = HURRY_SPEED
	var stride := PersonView.STEP * (0.85 if heavy else 1.15 if speed == HURRY_SPEED else 1.0)
	var offsets := SIT_FEET if next != null and next.kind == &"fire" else Footsteps.EASY
	return {"version": yard.grid.version, "house": house, "next": next, "load": load,
		"planned": _plan(person, person.steps.at, path, facing, speed, stride, offsets)}


func _act(person: Person, pose: StringName) -> void:
	person.pose = pose
	person.since = 0.0


func _free(yard: Yard, person: Person) -> void:
	person.place.taken = false
	if person.place.piece < 0:
		yard.grid.block(VillageGrid.circle(person.place.stand, ROOM), -1, true)
	person.place = null


# Chạy trốn


func _scare(person: Person, wait := -1.0) -> void:
	person.tries = 0
	person.wish = {}
	person.startle = wait if wait >= 0.0 else _rng.randf_range(STARTLE.x, STARTLE.y)


## Vào nhà còn dùng được gần nhất; hết nhà thì chạy ra xa chỗ nổ. Mỗi lần chỉ thử một chỗ, không bao giờ chạy
## vào người khác.
func _flee(yard: Yard, person: Person) -> void:
	_planned = true
	person.startle = RUN_RETRY
	person.tries += 1
	var from := person.steps.at
	var goals: Array[Array] = []
	for house in yard.houses.size():
		if _usable(yard, house):
			goals.append([from.distance_squared_to(yard.doors[house]), house])
	goals.sort()
	if goals.is_empty():
		goals = _far_spots(yard, person)
	if not goals.is_empty():
		var goal: Variant = goals[(person.tries - 1) % mini(goals.size(), RUN_GOALS)][1]
		for planned in _ways_to(yard, person, goal):
			if _closest(yard, person, planned, goal is int) < RUN_APART:
				continue
			if person.place != null:
				_free(yard, person)
			person.startle = -1.0
			person.wish = {}
			person.load = &""
			person.house = goal if goal is int else -1
			person.mode = Mode.RUN
			_depart(person, planned, person.house >= 0)
			_act(person, &"run")
			return
	if person.steps.arrived() and person.mode != Mode.COWER and (goals.is_empty() or person.tries >= DUCK_AFTER):
		person.mode = Mode.COWER
		person.load = &""
		_act(person, &"cower")


## Các cách chạy tới `goal` (số nhà, hoặc một chỗ trống), nhanh nhất trước. Đang đứng yên thì nhớ lại cho lần sau.
func _ways_to(yard: Yard, person: Person, goal: Variant) -> Array:
	var from := person.steps.at
	if person.wish.get("version") != yard.grid.version or person.wish.get("from") != from:
		person.wish = {"version": yard.grid.version, "from": from}
	if goal in person.wish:
		return person.wish[goal]
	var ways := []
	var route: PackedVector2Array
	var facing: float
	if goal is int:
		route = _between(yard, person, yard.doors[goal], yard.steps[goal])
		facing = Footsteps.heading(yard.items[yard.houses[goal]].at - yard.doors[goal])
	else:
		route = _between(yard, person, goal, goal)
		facing = Footsteps.heading(yard.source - (goal as Vector2))
	if not route.is_empty():
		var path := _rounded(from, route)
		for slower in SLOWER:
			ways.append(_plan(person, from, path, facing, RUN_SPEED * slower, RUN_STEP * lerpf(1.0, slower, 0.6), Footsteps.EASY, 1.0))
	person.wish[goal] = ways
	return ways


## Các chỗ trống cách chỗ nổ AWAY mét, chỗ ít phải ngoặt nhất đứng trước: [thứ tự, chỗ].
func _far_spots(yard: Yard, person: Person) -> Array[Array]:
	var found: Array[Array] = []
	var from := person.steps.at
	var out := (from - yard.source).normalized()
	if out.is_zero_approx():
		out = Vector2.from_angle(_rng.randf() * TAU)
	var reach := maxf(AWAY + _rng.randf_range(0.0, 4.0), from.distance_to(yard.source) + 1.5)
	var inside := _field.bounds().grow(-3.0)
	for k in 17:
		var turn := deg_to_rad(11.0) * ((k + 1) / 2) * (1 if k % 2 == 0 else -1)
		var spot := yard.source + out.rotated(turn) * reach
		if not inside.has_point(spot) or not yard.grid.is_open(spot, true):
			continue
		if yard.people.any(func(other: Person) -> bool: return other != person and not other.vanishes and other.track[-1].distance_to(spot) < 1.6):
			continue
		found.append([k, spot])
	return found


## Đất đã yên: ai trốn, ai chạy xa đều lần lượt quay lại.
func _call_back(yard: Yard) -> void:
	yard.alarmed = false
	for i in yard.states.size():
		# Vật đổ đã nằm yên thì chắn đúng chỗ nó nằm.
		if yard.states[i] == PropsView.State.FALLEN:
			_reshape(yard, i, _hull(yard.items[i], yard.pieces[i]), true)
	for person in yard.people:
		person.startle = -1.0
		person.wish = {}
		person.tries = 0
		person.timer = _rng.randf_range(BACK.x, BACK.y)


## Vật nào vừa đổ hay vừa mất thì sửa lưới đường; ai ở trong nhà không còn trốn được thì ra ngoài.
func _look_at_pieces(yard: Yard) -> void:
	for i in yard.pieces.size():
		var state := yard.pieces[i].state
		if state == yard.states[i]:
			continue
		_reshape(yard, i, _hull(yard.items[i], yard.pieces[i]) if state == PropsView.State.FALLEN else PackedVector2Array(), yard.states[i] == PropsView.State.FALLEN)
		yard.states[i] = state
	for person in yard.people:
		if person.house < 0 or _shelters(yard, person.house):
			continue
		if person.hidden:
			_leave_house(yard, person)
		elif person.mode == Mode.RUN and person.startle < 0.0:
			_scare(person, 0.05)


## Nhà không ở được nữa: hiện ra ở chỗ trống gần cửa. Đang có đạn rơi thì chạy tiếp.
func _leave_house(yard: Yard, person: Person) -> void:
	var door := yard.doors[person.house]
	var spots := PackedVector2Array()
	for k in 1200:
		# Vòng xoắn ra ngoài.
		spots.append(door + Vector2.from_angle(k * 2.4) * 0.45 * sqrt(k))
	_put(yard, person, _first_free(yard, person, spots), 0.15)


## Hiện ra ở `spot` rồi chạy sau `wait` giây, hoặc khi đất đã yên thì chỉ đứng dậy đi tiếp.
func _put(yard: Yard, person: Person, spot: Vector2, wait: float) -> void:
	if person.place != null:
		_free(yard, person)
	person.house = -1
	person.hidden = false
	person.mode = Mode.COWER
	person.load = &""
	person.wish = {}
	person.steps = _standing(person, spot, Footsteps.heading(spot - yard.source) if spot != yard.source else 0.0)
	_stay(person)
	_act(person, &"cower")
	if yard.alarmed:
		_scare(person, wait + _rng.randf() * 0.3)
	else:
		person.timer = 1.0


## Chỗ trống ở mép hố, gần chỗ `from` nhất.
func _edge_of(yard: Yard, person: Person, at: Vector2, crater: float) -> Vector2:
	var out := (person.steps.at - at).angle()
	var spots := PackedVector2Array()
	for ring in 30:
		for k in 36:
			var turn := TAU / 36.0 * ((k + 1) / 2) * (1 if k % 2 == 0 else -1)
			spots.append(at + Vector2.from_angle(out + turn) * (crater + 0.7 + ring * 0.9))
	return _first_free(yard, person, spots)


## Chỗ đầu tiên trong `spots` không có vật chắn, không ai đang đứng hay sắp đi qua. Thà ở trong hố cũ còn hơn
## chồng lên người khác.
func _first_free(yard: Yard, person: Person, spots: PackedVector2Array) -> Vector2:
	for pits: bool in [false, true]:
		for spot in spots:
			if _is_free(yard, person, spot, pits):
				return spot
	push_error("Không còn chỗ trống nào quanh làng")
	return spots[-1]


func _is_free(yard: Yard, person: Person, spot: Vector2, pits := false) -> bool:
	return yard.grid.is_open(spot, pits) and _field.bounds().grow(-1.0).has_point(spot) \
		and _closest(yard, person, {"track": PackedVector2Array([spot])}, false) >= SPARE


# Nhà và chỗ làm còn dùng được không


## Tới được và trốn được.
func _usable(yard: Yard, house: int) -> bool:
	return _shelters(yard, house) and yard.grid.reaches(yard.doors[house])


## R21: nhà chỉ trốn được khi còn đứng và cửa chưa bị lấp quá nửa.
func _shelters(yard: Yard, house: int) -> bool:
	var piece := yard.houses[house]
	if yard.states[piece] != PropsView.State.STANDING:
		return false
	var level := yard.pieces[piece].pose.origin.y if not yard.pieces.is_empty() else yard.floors[house]
	for spot: Vector2 in [yard.steps[house], yard.doors[house]]:
		var high := _field.height_at(spot.x, spot.y) - level
		if high > DOOR_HIGH * 0.5 or high < -DOOR_DROP:
			return false
	return not _covered(yard, yard.doors[house], piece)


## Nhà `own` nếu còn dùng được, không thì nhà gần nhất, bỏ qua `skip` nhà gần hơn; hết nhà thì -1.
func _nearest_usable(yard: Yard, person: Person, own: int, skip: int) -> int:
	if own >= 0 and _usable(yard, own):
		return own
	var found: Array[Array] = []
	for house in yard.houses.size():
		if _usable(yard, house):
			found.append([yard.doors[house].distance_squared_to(person.steps.at), house])
	found.sort()
	return -1 if found.is_empty() else found[skip % found.size()][1]


## Chỗ làm trống đúng việc của người này; không còn thì việc khác; hết việc thì một chỗ đứng quanh làng.
func _find_place(yard: Yard, person: Person) -> Place:
	var same: Array[Place] = []
	var others: Array[Place] = []
	for place in yard.places:
		if place.taken or place == person.place or not _workable(yard, place):
			continue
		if place.kind == person.job:
			same.append(place)
		elif person.figure != Figure.CHILD or place.kind in LIGHT_WORK:
			others.append(place)
	if not same.is_empty():
		return same[_rng.randi() % same.size()]
	# Chỗ của mình đang có người hoặc đã mất thì làm việc khác.
	if not others.is_empty():
		return others[_rng.randi() % others.size()]
	# Mỗi lần thử vài chỗ thôi, không được thì lần sau; quanh làng toàn hố thì đứng trong hố cũng được, miễn không dốc.
	for i in 8:
		var spot := yard.middle + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(4.0, 17.0 if i < 4 else 24.0)
		if _field.slope_deg_at(spot.x, spot.y) < WORK_SLOPE and _is_free(yard, person, spot, i >= 4):
			var place := Place.new()
			place.stand = spot
			place.gate = spot
			place.facing = Footsteps.heading(yard.middle - spot)
			return place
	return null


func _workable(yard: Yard, place: Place) -> bool:
	if yard.states[place.piece] != PropsView.State.STANDING:
		return false
	return not yard.grid.in_pit(place.stand) and yard.grid.reaches(place.gate) and _field.slope_deg_at(place.stand.x, place.stand.y) < WORK_SLOPE \
		and not _covered(yard, place.stand, place.piece) and not _covered(yard, place.gate, place.piece)


## Có vật đã đổ nào khác nằm đè lên `spot` không.
func _covered(yard: Yard, spot: Vector2, own: int) -> bool:
	for i in yard.states.size():
		if i != own and yard.states[i] == PropsView.State.FALLEN and Geometry2D.is_point_in_polygon(spot, yard.hulls[i]):
			return true
	return false


# Đường đi


## Từ chỗ đang đứng tới `goal` rồi bước vào `end`: ra khỏi chỗ làm hoặc bậc cửa trước, rồi vòng qua các vật.
## Không tới được thì rỗng.
func _between(yard: Yard, person: Person, goal: Vector2, end: Vector2) -> PackedVector2Array:
	var from := person.steps.at
	var route := PackedVector2Array()
	var way_out := Vector2.INF
	if person.place != null and _near_leg(from, person.place.stand, person.place.gate):
		way_out = person.place.gate
	for house in yard.doors.size():
		if _near_leg(from, yard.steps[house], yard.doors[house]):
			way_out = yard.doors[house]
	if way_out.is_finite():
		if way_out.distance_to(from) > 0.05:
			route.append(way_out)
		from = way_out
	var way := yard.grid.route(from, goal)
	if way.is_empty():
		return way
	route.append_array(way)
	if end != goal:
		route.append(end)
	return route


func _near_leg(at: Vector2, a: Vector2, b: Vector2) -> bool:
	return Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at) < 0.25


## Bo tròn các chỗ rẽ.
func _rounded(from: Vector2, route: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	var before := from
	for i in route.size() - 1:
		var corner := route[i]
		var back := (before - corner)
		var on := (route[i + 1] - corner)
		var cut := minf(CORNER, minf(back.length(), on.length()) * 0.45)
		if cut < 0.05:
			continue
		var a := corner + back.normalized() * cut
		var b := corner + on.normalized() * cut
		for part: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			result.append(a.lerp(corner, part).lerp(corner.lerp(b, part), part))
		before = corner
	result.append(route[-1])
	return result


static func _length(from: Vector2, route: PackedVector2Array) -> float:
	var total := 0.0
	for point in route:
		total += from.distance_to(point)
		from = point
	return total


func _reshape(yard: Yard, i: int, shape: PackedVector2Array, fallen_before: bool) -> void:
	yard.grid.block(yard.hulls[i], -1, fallen_before)
	yard.hulls[i] = shape
	yard.grid.block(shape, 1, true)
	yard.grid.version += 1


## Vùng một vật chắn trên mặt đất, nới thêm BODY. Vật đã đổ thì lấy theo thế nằm của nó.
static func _hull(item: Dictionary, fallen: PropsView.Prop) -> PackedVector2Array:
	var shape: Rect2 = SHAPES[item.kind]
	var pose := Transform3D(Basis(Vector3.UP, -deg_to_rad(item.yaw)), Vector3(item.at.x, 0, item.at.y))
	var tall := 0.0
	if fallen != null:
		pose = fallen.pose
		tall = 0.0 if fallen.kind in VillageView.LOW else LENGTHS.get(fallen.kind, HEAD_HIGH)
	var points := PackedVector2Array()
	for high: float in [0.0, tall]:
		for corner: Vector2 in [shape.position, Vector2(shape.end.x, shape.position.y), shape.end, Vector2(shape.position.x, shape.end.y)]:
			var at := pose * Vector3(corner.x, high, corner.y)
			points.append(Vector2(at.x, at.z))
	return Geometry2D.offset_polygon(Geometry2D.convex_hull(points), BODY, Geometry2D.JOIN_ROUND)[0]


# Bước chân, và tránh nhau


func _standing(person: Person, spot: Vector2, facing: float) -> Footsteps:
	var offsets := SIT_FEET if person.place != null and person.place.kind == &"fire" else Footsteps.EASY
	return Footsteps.standing(_field, spot, facing, _sized(person, offsets))


func _sized(person: Person, offsets: Array[Vector2]) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for offset in offsets:
		result.append(offset * person.size())
	return result


## Một đoạn đi tính trọn: mọi thứ _depart() cần, và chỗ của người đó sau mỗi TICK giây.
func _plan(person: Person, from: Vector2, path: PackedVector2Array, facing: float, speed: float, stride: float,
		offsets: Array[Vector2], running := 0.0) -> Dictionary:
	stride *= person.size()
	if person.figure == Figure.CHILD:
		speed *= CHILD_PACE
	var length := _length(from, path)
	var count := Footsteps.stride_count(length, stride)
	var pace := speed / maxf(length / count, 0.3)
	var track := PackedVector2Array([from])
	var i := 0
	var passed := 0.0
	var a := from
	var ticks := ceili((count + 1) / pace / TICK)
	for k in range(1, ticks + 1):
		var gone := Footsteps.strides_gone(minf(k * TICK * pace, count + 1), count + 1) * length / count
		while i < path.size() - 1 and passed + a.distance_to(path[i]) < gone:
			passed += a.distance_to(path[i])
			a = path[i]
			i += 1
		track.append(a.move_toward(path[i], gone - passed))
	return {"path": path, "facing": facing, "stride": stride, "pace": pace, "running": running, "offsets": offsets, "track": track}


func _depart(person: Person, planned: Dictionary, vanishes: bool) -> void:
	person.steps = Footsteps.walk(_field, person.steps, planned.path, planned.facing, planned.stride, true,
		_sized(person, planned.offsets), Footsteps.EASY_TURN, planned.running)
	person.pace = planned.pace
	person.track = planned.track
	person.left = _clock
	person.vanishes = vanishes
	person.area = _frame(person.track)


func _stay(person: Person) -> void:
	person.track = PackedVector2Array([person.steps.at])
	person.left = _clock
	person.vanishes = person.hidden
	person.area = Rect2(person.steps.at, Vector2.ZERO)


static func _frame(track: PackedVector2Array) -> Rect2:
	var result := Rect2(track[0], Vector2.ZERO)
	for point in track:
		result = result.expand(point)
	return result


## Đi theo `planned` ngay bây giờ thì có lúc cách người khác gần nhất bao nhiêu; xa hơn YOKE_APART thì khỏi đo kỹ.
func _closest(yard: Yard, person: Person, planned: Dictionary, vanishes: bool) -> float:
	var mine: PackedVector2Array = planned.track
	var near := _frame(mine).grow(YOKE_APART)
	var smallest := INF
	for other in yard.people:
		if other == person or not near.intersects(other.area.grow(0.01)):
			continue
		var theirs := other.track
		var since := (_clock - other.left) / TICK
		var last := theirs.size() - 1
		if other.vanishes and since >= last:
			continue
		var whole := int(since)
		var part := since - whole
		var end := maxi(mine.size() - 1, last - whole)
		if vanishes:
			end = mini(end, mine.size() - 1)
		if other.vanishes:
			end = mini(end, last - whole)
		var gap := mine[0] - _along(theirs, whole, part)
		smallest = minf(smallest, gap.length_squared())
		for k in range(1, end + 1):
			var next := mine[mini(k, mine.size() - 1)] - _along(theirs, whole + k, part)
			# Gần nhất trên cả quãng giữa hai mốc.
			var way := next - gap
			var share := clampf(-gap.dot(way) / maxf(way.length_squared(), 0.0001), 0.0, 1.0)
			smallest = minf(smallest, (gap + way * share).length_squared())
			gap = next
	return sqrt(smallest)


static func _along(track: PackedVector2Array, i: int, part: float) -> Vector2:
	var last := track.size() - 1
	return track[last] if i >= last else track[i].lerp(track[i + 1], part)
