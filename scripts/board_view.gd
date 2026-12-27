class_name BoardView
extends Node3D
## Mọi hình ảnh trên sa bàn: ánh sáng, đất, cỏ, cây đá, thành, làng và dân làng, khung bàn, máy, kíp người, đạn, vệt bay, bụi và khói.
## Chỉ đọc dữ liệu được đưa vào, không đổi luật chơi.

const PREVIEW_COLOR := Color("f4ead2")
const LAST_COLOR := Color("e8752a")
const PENNANTS: Dictionary[MachineState.Side, Color] = {
	MachineState.Side.BLUE: Color("2f62b5"),
	MachineState.Side.RED: Color("b5342a"),
}
## Bán kính vẽ, phóng to 3 lần so với thật để nhìn rõ. Mũi tên nằm sát đất.
const SHELL_RADIUS: Dictionary[Shell.Kind, float] = {
	Shell.Kind.STONE_100: 0.63, Shell.Kind.STONE_40: 0.46, Shell.Kind.LIGHT: 0.5, Shell.Kind.BOLT: 0.0, Shell.Kind.STONE_200: 0.8}
const BOLT_SIZE := Vector3(3.4, 0.25, 0.25)
const CLOTH := Color("e6d9b8")
## Độ dốc nhỏ hơn mức này coi là phẳng, máy ngã theo hướng bắn.
const FLAT_SLOPE := 0.05
## Vùng bấm quanh giữa thân máy: bề ngang nửa máy (mét), nhưng không nhỏ hơn mấy điểm ảnh.
const PICK_HEIGHT := 3.0
const PICK_REACH := 4.5
const PICK_MIN_PX := 24.0
## Máy đi thì dọn cây trong bán kính này; vệt bánh vẽ từng đoạn dài chừng này; mét.
const HAUL_CLEAR := 4.6
const TRACK_STEP := 0.7
## Vòng quanh máy bị nhắm, và khiên dựng trước máy chừng này, mét.
const ALARM_RING := 6.5
const SHIELD_AHEAD := 6.2
## Vòng báo động quanh thành, và màn chắn đứng trước thành bao xa.
const CASTLE_RING := 19.0
const SCREEN_AHEAD := 17.0
const SCREEN_PLANKS := 16
const SCREEN_PLANK := Vector3(0.4, 14.0, 1.7)
## Không ai kéo nữa trong chừng này giây thì coi như đã dừng.
const HAUL_REST := 0.15
## Mỗi phát trúng tường thành văng chừng này mảnh đá.
const STONES_PER_HIT := 14
## Người đi cách tảng đá, bụi cây cỡ thường chừng này, mét; cây có thân thì chỉ phải tránh cái thân.
const PROP_REACH := 0.9
const TRUNK_REACH := 0.4

## Một máy vừa bắt đầu ngã; một khối thành vừa bắt đầu đổ.
signal machine_fell
signal castle_crumbled

## Ánh sáng, trời, sương, mây và viền tối; đổi mức đồ họa bằng set_high().
var light := BoardLight.new()

var _c: Tuning = preload("res://config/tuning.tres")
var _field: TerrainField
var _wind := Vector3.ZERO
## Máy đã báo là đổ, để mỗi máy chỉ báo một lần.
var _dropped: Dictionary[MachineState, bool] = {}
var _terrain: TerrainView
var _grass := GrassView.new()
var _undergrowth := UndergrowthView.new()
var _views: Dictionary[MachineState, Machine] = {}
## Kíp người của từng trebuchet; ballista không có.
var _crews: Dictionary[MachineState, CrewView] = {}
## Mỗi loại đạn một hình, chỉ hiện hình đang dùng.
var _shells: Dictionary[Shell.Kind, MeshInstance3D] = {}
## Máy đang được kéo, chỗ nó đã để lại vệt, và còn bao lâu thì coi là đã dừng.
var _hauled: MachineState
var _track_from := Vector2.ZERO
var _haul_left := 0.0
var _reach := ReachView.new()
var _alarm := ReachView.new(ReachView.ALARM)
var _chosen := ReachView.new()
var _castle_alarm := ReachView.new(ReachView.ALARM)
var _shield := ShieldView.new()
var _screen := ShieldView.new(SCREEN_PLANKS, SCREEN_PLANK)
var _preview := TrailView.new()
var _last_trail := TrailView.new()
var _dust := DustView.new()
var _debris := DebrisView.new()
var _smoke := SmokeView.new()
var _props := PropsView.new()
var _castles := CastleView.new()
var _villages := VillageView.new()
var _villagers := VillagersView.new()


func _init() -> void:
	set_high(true)
	add_child(light)
	add_child(_grass)
	add_child(_undergrowth)
	for kind: Shell.Kind in [Shell.Kind.STONE_100, Shell.Kind.STONE_40, Shell.Kind.LIGHT, Shell.Kind.STONE_200]:
		_shells[kind] = Shapes.sphere(self, SHELL_RADIUS[kind], shell_color(kind))
	_shells[Shell.Kind.BOLT] = Shapes.box(self, BOLT_SIZE, MachineShape.STONE)
	hide_shell()
	add_child(_reach)
	add_child(_alarm)
	add_child(_chosen)
	add_child(_castle_alarm)
	add_child(_shield)
	add_child(_screen)
	add_child(_preview)
	add_child(_last_trail)
	add_child(_dust)
	add_child(_debris)
	add_child(_smoke)
	add_child(_props)
	add_child(_castles)
	_castles.crumbled.connect(func(at: Vector3, size: float) -> void:
		_dust.burst(at, size * 0.4)
		castle_crumbled.emit())
	add_child(_villages)
	add_child(_villagers)
	add_child(TableView.new())


## Mức đồ họa Cao hoặc Thấp; đổi lúc nào cũng được, kể cả giữa trận.
func set_high(high: bool) -> void:
	light.setup(high)
	_grass.set_high(high)
	_undergrowth.visible = high


## Dựng bàn cho một ván. Gọi lại thì đất và máy cũ mất ngay, đạn, vệt, bụi và khói được dọn.
func setup(field: TerrainField, machines: Array[MachineState]) -> void:
	if _terrain != null:
		_terrain.free()
	_field = field
	_terrain = TerrainView.new()
	add_child(_terrain)
	_terrain.setup(field)
	var props := PropsLayout.build(field, machines)
	_terrain.plant(props, machines)
	_grass.setup(_terrain, machines)
	_undergrowth.setup(_terrain, props, machines)
	_props.setup(field, props)
	_castles.build(field)
	_villages.build(field)
	_villagers.setup(field, _villages.props, _obstacles(props, machines))
	# Vừa dựng theo đất hiện tại, không còn gì phải vẽ lại.
	field.take_changed()
	for crew: CrewView in _crews.values():
		crew.free()
	_crews.clear()
	for view: Machine in _views.values():
		view.free()
	_views.clear()
	for state in machines:
		var view := Machine.new(state.kind, PENNANTS[state.side])
		add_child(view)
		_views[state] = view
	hide_shell()
	_hauled = null
	_reach.clear()
	clear_alarm()
	_shield.put_away()
	_screen.put_away()
	_preview.clear()
	_last_trail.clear()
	_dust.clear()
	_debris.setup(field)
	_dropped.clear()
	_smoke.setup(field, _c.smoke_radius)
	show_wind(_wind)
	show_machines()
	# Kíp đứng sau máy trong cây cảnh, nên mỗi khung hình máy chuyển động trước rồi người mới theo.
	for state in machines:
		if state.kind == MachineState.Kind.TREBUCHET:
			_crews[state] = CrewView.new()
			add_child(_crews[state])
			_crews[state].setup(_views[state], field)


## Cây, đá và máy, để dân làng chạy xa thì vòng qua.
static func _obstacles(props: Array[Dictionary], machines: Array[MachineState]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in props:
		var trunk: bool = item.kind in PropsLayout.TREE_KINDS and item.kind != &"bush"
		result.append({"at": item.at, "reach": item.size * (TRUNK_REACH if trunk else PROP_REACH)})
	for state in machines:
		result.append({"at": state.xz, "reach": CrewView.RING_BACK})
	return result


static func shell_color(kind: Shell.Kind) -> Color:
	return CLOTH if kind == Shell.Kind.LIGHT else MachineShape.STONE


## Máy còn đứng của `side` mà điểm (trên màn hình) chạm vào; nhiều máy thì lấy máy có tâm gần điểm nhất.
func machine_at(camera: Camera3D, point: Vector2, side: MachineState.Side) -> MachineState:
	var found: MachineState = null
	var closest := INF
	for state in _views:
		var middle := _views[state].position + Vector3.UP * PICK_HEIGHT
		if state.side != side or not state.standing or camera.is_position_behind(middle):
			continue
		var centre := camera.unproject_position(middle)
		var edge := camera.unproject_position(middle + camera.global_basis.x * PICK_REACH)
		var distance := centre.distance_to(point)
		if distance <= maxf(PICK_MIN_PX, centre.distance_to(edge)) and distance < closest:
			closest = distance
			found = state
	return found


## Các mục cho MachineLabels. Máy đã đổ và máy trong khói không có nhãn, của phe nào cũng vậy.
func labels(state: MatchState) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for machine in state.machines:
		if machine.standing and not state.in_smoke(machine.xz):
			items.append({"machine": machine, "name": machine.label(), "side": machine.side, "health": machine.health / _c.health_max,
				"at": _views[machine].top(), "selected": machine == state.selected,
				"shield": machine.shield_left, "tag": _tag(machine, state.round_number)})
	for castle in state.castles:
		if castle.standing():
			items.append({"machine": null, "name": "Thành", "side": castle.side, "health": castle.part(),
				"at": _castles.top_of(castle.side), "selected": false, "screens": castle.screens_left})
	return items


static func _tag(machine: MachineState, round_number: int) -> String:
	if machine.is_hurt():
		return "gãy bánh"
	return "mệt" if round_number <= machine.tired_until else ""


func machine_view(state: MachineState) -> Machine:
	return _views[state]


## Vẽ lại đất đã đổi, và cây đá, thành, làng, máy đứng trên đó.
func show_ground() -> void:
	# Chỉ chỗ này nhận vùng đổi, rồi đưa cho mọi hình cần nó.
	var area := _field.take_changed()
	_terrain.refresh()
	_props.refresh(area)
	_castles.refresh(area)
	_villages.refresh(area)
	_villagers.ground_changed(area)
	_debris.ground_changed(area)
	show_machines()
	for crew: CrewView in _crews.values():
		crew.ground_changed()


func show_machines() -> void:
	for state in _views:
		_views[state].apply(state, _field)


## Máy vừa được kéo từ `from` tới chỗ hiện tại trong `delta` giây.
func show_haul(state: MachineState, from: Vector2, delta: float) -> void:
	var step := state.xz - from
	if _hauled != state:
		end_haul()
		_hauled = state
		_track_from = from
	_haul_left = HAUL_REST
	_views[state].haul(state, _field, step)
	_props.push_over(state.xz, HAUL_CLEAR, step.normalized())
	if _crews.has(state):
		_crews[state].haul(step / maxf(delta, 0.001))
	if _track_from.distance_to(state.xz) >= TRACK_STEP:
		_terrain.mark_track(_track_from, state.xz)
		_track_from = state.xz


## Máy đang kéo đã dừng.
func end_haul() -> void:
	if _hauled == null:
		return
	if _track_from != _hauled.xz:
		_terrain.mark_track(_track_from, _hauled.xz)
	_views[_hauled].rest()
	_hauled = null


func _process(delta: float) -> void:
	if _hauled != null:
		_haul_left -= delta
		if _haul_left <= 0.0:
			end_haul()


## Vòng đất máy còn tới được, như DriveRules.reach(); rỗng thì ẩn.
func show_reach(cells: Dictionary[Vector2i, float], middle: Vector2) -> void:
	_reach.show_cells(cells, middle, _field)


## Khoanh các máy và thành đang bị nhắm; chỗ sẽ phản ứng thì khoanh vàng.
func show_alarm(reaction: Reaction) -> void:
	var spots: Array[Vector2] = []
	for state in reaction.threatened:
		spots.append(state.xz)
	_alarm.show_circles(spots, ALARM_RING, 0.3, _field)
	spots.clear()
	if reaction.castle != null:
		spots.append(reaction.castle.xz)
	_castle_alarm.show_circles(spots, CASTLE_RING, 0.5, _field)
	if reaction.guarding:
		_chosen.show_circles(spots, CASTLE_RING - 1.5, 0.35, _field)
		return
	spots.clear()
	if reaction.machine != null:
		spots.append(reaction.machine.xz)
	_chosen.show_circles(spots, ALARM_RING - 0.9, 0.2, _field)


func clear_alarm() -> void:
	_alarm.clear()
	_castle_alarm.clear()
	_chosen.clear()


## Kíp chạy vào vị trí để kéo máy về phía `way`, máy chưa đi.
func show_readying(state: MachineState, way: Vector2) -> void:
	if _crews.has(state):
		_crews[state].haul(way * _c.dodge_speed)


## Dựng khiên cho `state` che về phía `from`; `part` từ 0 tới 1.
func show_shield(state: MachineState, from: Vector2, part: float) -> void:
	var way := (from - state.xz).normalized()
	_shield.raise(state.xz + way * SHIELD_AHEAD, way, part, _field)
	if _crews.has(state):
		_crews[state].brace(state.xz + way * SHIELD_AHEAD, way)


## Đạn đã chạm: khiên vỡ, hoặc được cất đi nếu không trúng.
func end_shield(broken: bool) -> void:
	if broken:
		_shield.shatter()
	else:
		_shield.put_away()


## Căng màn chắn che `castle` về phía `from`; `part` từ 0 tới 1.
func show_screen(castle: CastleState, from: Vector2, part: float) -> void:
	var way := (from - castle.xz).normalized()
	_screen.raise(castle.xz + way * SCREEN_AHEAD, way, part, _field)


func end_screen(broken: bool) -> void:
	if broken:
		_screen.shatter()
	else:
		_screen.put_away()


## Chỗ camera nhìn vào khi thành bị đạn từ `from` nhắm: giữa thành và màn chắn.
func castle_middle(castle: CastleState, from: Vector2) -> Vector3:
	var at := castle.xz + (from - castle.xz).normalized() * SCREEN_AHEAD * 0.5
	return Vector3(at.x, _field.height_at(castle.xz.x, castle.xz.y) + 8.0, at.y)


func show_wind(wind: Vector3) -> void:
	_wind = wind
	_smoke.show_wind(wind)
	_castles.show_wind(wind)
	_villages.show_wind(wind)
	for view: Machine in _views.values():
		view.show_wind(wind)


## Danh sách như MatchState.smokes; gọi lại với danh sách cũ thì không đổi gì.
func show_smokes(smokes: Array[Dictionary]) -> void:
	_smoke.show_smokes(smokes)
	for state in _views:
		_views[state].set_in_smoke(smokes.any(func(smoke: Dictionary) -> bool:
			return state.xz.distance_to(smoke.at) <= _c.smoke_radius))
	for crew: CrewView in _crews.values():
		crew.show_smokes(smokes, _c.smoke_radius)


## Đất đã yên sau khi đổi: khói hạ hoặc nâng theo.
func settle_smokes() -> void:
	_smoke.refresh_ground()


## Máy vừa đổ thì ngã về phía dốc xuống; đất phẳng thì ngã theo hướng bắn. Kíp của nó bỏ chạy.
func drop_fallen(shot_direction: Vector2) -> void:
	for state in _views:
		if state.standing:
			continue
		if state not in _dropped:
			_dropped[state] = true
			machine_fell.emit()
		var downhill := -state.ground_gradient()
		_views[state].apply(state, _field)
		_views[state].fall(downhill.normalized() if downhill.length() > FLAT_SLOPE else shot_direction)
		if _crews.has(state):
			_crews[state].flee()


## Không có điểm nào thì xóa vệt.
func show_preview(points: PackedVector3Array) -> void:
	_show_trail(_preview, points, PREVIEW_COLOR)


func show_last_trail(points: PackedVector3Array) -> void:
	_show_trail(_last_trail, points, LAST_COLOR)


## Mũi tên quay theo `direction`; hướng bằng 0 thì giữ hướng cũ. `size` là cỡ so với bình thường.
func show_shell(at: Vector3, kind: Shell.Kind, direction: Vector3, size := 1.0) -> void:
	hide_shell()
	var shell := _shells[kind]
	shell.visible = true
	shell.position = at
	shell.scale = Vector3.ONE * size
	if kind == Shell.Kind.BOLT and not direction.is_zero_approx():
		shell.quaternion = Quaternion(Vector3.RIGHT, direction.normalized())


## Đạn đang bay, `since` giây sau khi rời `shooter`. Đá đi từ túi ra, lớn dần tới cỡ dễ nhìn.
func show_flying(shooter: MachineState, at: Vector3, shell: Shell.Kind, direction: Vector3, flight: FlightResult, since: float) -> void:
	var start := flight.points[0]
	var velocity := (flight.points[1] - start) / _c.time_step
	var size := 1.0 if shell == Shell.Kind.BOLT else lerpf(TrebuchetShape.STONE_SHARE, 1.0, minf(since / Machine.JOIN_TIME, 1.0))
	show_shell(at + _views[shooter].throw_offset(start, velocity, since), shell, direction, size)


func hide_shell() -> void:
	for shell: MeshInstance3D in _shells.values():
		shell.visible = false


## Độ bền của hai thành vừa đổi hoặc vừa bắt đầu trận.
func show_castles(castles: Array[CastleState]) -> void:
	for castle in castles:
		_castles.show_health(castle.side, castle.part())


## Đá vỡ trên tường thành.
func burst_wall(at: Vector3, wind: Vector3) -> void:
	_dust.wind = wind
	_dust.burst(at, 5.0)
	_debris.burst(at, Vector3.ZERO, STONES_PER_HIT, true)


## Máy vừa trúng thẳng: gỗ văng theo hướng đạn; bị phá hẳn thì văng nhiều.
func splinter(state: MachineState, velocity: Vector3) -> void:
	_debris.burst(_views[state].position + Vector3.UP * PICK_HEIGHT, velocity,
		DebrisView.PER_MACHINE if not state.standing else DebrisView.PER_MACHINE / 3)


## Đạn vừa chạm: bụi ở chỗ rơi và dọn cây đá, nhà cửa trong hố, theo bán kính hố; người ở gần thì
## cúi xuống. Không có hố (đạn nhẹ, mũi tên) thì chỉ dân làng ở gần sợ chạy.
func burst(at: Vector3, radius: float, wind: Vector3) -> void:
	var spot := Vector2(at.x, at.z)
	if radius > 0.0:
		_dust.wind = wind
		_dust.burst(at, radius)
		_props.clear_crater(spot, radius)
		_villages.clear_crater(spot, radius)
		for crew: CrewView in _crews.values():
			crew.duck(spot)
	_villagers.alarm(spot, radius)


func _show_trail(trail: TrailView, points: PackedVector3Array, color: Color) -> void:
	if points.is_empty():
		trail.clear()
	else:
		trail.show_path(points, color)
