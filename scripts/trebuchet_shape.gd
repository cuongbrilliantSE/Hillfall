class_name TrebuchetShape
extends MachineShape
## Khung cao, tay đòn dài với đối trọng, dây văng thật và hai tời kéo tay đòn.

const PIVOT_HEIGHT := 5.0
const LONG_ARM := 5.0
const SHORT_ARM := 1.8
const REST_ANGLE_DEG := 125.0
## Mấu giữ dây văng, tính từ trục quay.
const TIP := 5.2
## Túi đá nằm trong máng lúc đã lên đạn (dọc, cao).
const POUCH_REST := Vector2(-1.35, 0.86)
## Góc tay đòn lúc thả đá: túi vừa vượt lên, đang bay về trước.
const RELEASE_ANGLE_DEG := 22.0
## Sau khi thả, tay đòn đung đưa quanh thế đứng: nhịp và độ tắt; thùng đá cũng lắc theo.
const SWAY_SPEED := 3.6
const SWAY_FADE := 1.25
const WEIGHT_SWAY := 0.35
const WEIGHT_SPEED := 4.5
const CALM_TIME := 0.5
## Các chặng lên đạn, theo reload_progress(): kéo tời; kéo túi về đuôi máng cho người đặt đá vào;
## đẩy túi có đá trượt theo máng tới chỗ nằm; dây về yên. Kíp người làm theo đúng các mốc này.
const WIND_FROM := 0.12
const WIND_TO := 0.58
const FETCH_FROM := 0.40
const FETCH_TO := 0.6
const STONE_AT := 0.62
const SLIDE_FROM := 0.71
const SLIDE_TO := 0.92
## Túi ở đuôi máng (dọc, cao), vừa tầm tay người đứng sau máy.
const POUCH_FETCHED := Vector2(-4.6, 0.86)
## Tời quay nhanh hơn tay đòn mấy lần; vừa sức hai tay thay nhau bắt nan.
const WHEEL_RATIO := 3.0
## Phần đầu và phần cuối của việc kéo tời dành để tăng tốc và giảm tốc.
const WIND_EASE := 0.15
## Dây tời: chỗ móc trên tay đòn, và chỗ quấn vào trục tời bên phải.
const HOOK := Vector3(-0.45, 2.65, 0.05)
const DRUM := Vector3(-3.77, 1.4, 1.15)
## Dây tời căng bao nhiêu lúc đã lên đạn và lúc vừa bắn; 1 là thẳng.
const TAUT_LOADED := 0.3
const TAUT_SHOT := 0.8
const ROPE_RADIUS := 0.033
## Đá trong túi vẽ gần đúng cỡ thật, nhỏ hơn đạn đang bay.
const STONE_SHARE := 0.38
## Bề dài nhất của một bước khi tính cú vung, giây.
const PIECE := 1.0 / 60.0
## Hộp bao thùng đá, tính từ chốt treo ở đầu ngắn.
const WEIGHT_BOX := AABB(Vector3(-0.78, -2.5, -1.2), Vector3(1.56, 2.6, 2.4))

static var _stone_materials: Dictionary[Shell.Kind, StandardMaterial3D] = {}

var _arm: Node3D
var _weight: Node3D
var _stone: MeshInstance3D
var _ropes := RopeView.new()
var _sling := Sling.new()
var _wheel_angle := 0.0
var _stone_size := 1.0
## Giây kể từ lúc thả đá, và cú vung vừa rồi nhanh hơn thường mấy lần.
var _since_shot := 0.0
var _haste := 1.0
## Đã đứng im được mấy giây.
var _calm := 0.0
## Độ mở của túi da (1 là đang ôm đá) và độ căng của dây tời.
var _open := 1.0
var _taut := TAUT_LOADED
## Túi ở đâu khi bắt đầu kéo về đuôi máng; INF là chưa bắt đầu.
var _fetch_from := Vector2.INF
## Viên đá sắp nạp có đang trong tay người không, và chỗ của nó theo tọa độ của máy.
var _carried := false
var _carried_at := Vector3.ZERO


func _init() -> void:
	base_along = 4.0
	base_across = 1.9
	mass_center = Vector3(0, 3.0, 0)
	pole_top = Vector3(0, 11.5, -1.6)
	_add_model("trebuchet", {^"Frame": ^"Far", ^"Gear": ^"Far", ^"WheelLeft": ^"Far", ^"WheelRight": ^"Far",
		^"Arm": ^"Arm/FarArm", ^"Arm/Weight": ^"Arm/Weight/FarWeight", ^"Stones": ^"Stones/FarStones"})
	_arm = get_node(^"Model/Arm")
	_weight = _arm.get_node(^"Weight")
	pile = get_node(^"Model/Stones")
	wheels = [get_node(^"Model/WheelLeft"), get_node(^"Model/WheelRight")]
	_add_road_wheels([3.0, -1.5], 2.2, 0.75)
	add_child(_ropes)
	_stone = Shapes.sphere(self, 1.0, STONE)
	load_now()
	set_shell(Shell.Kind.STONE_100)


## Góc tay đòn ở mốc `progress` của cú vung, độ; 0 là dựng đứng.
static func swing_angle(progress: float) -> float:
	return lerpf(REST_ANGLE_DEG, RELEASE_ANGLE_DEG, progress * progress)


## Góc tay đòn khi đung đưa, `seconds` giây sau lúc thả; nối liền góc và tốc độ của cú vung.
static func free_angle(seconds: float, haste := 1.0) -> float:
	var speed := 2.0 * (RELEASE_ANGLE_DEG - REST_ANGLE_DEG) / ShotDirector.RELEASE_TIME * haste
	return exp(-SWAY_FADE * seconds) * (RELEASE_ANGLE_DEG * cos(SWAY_SPEED * seconds) \
		+ (speed + SWAY_FADE * RELEASE_ANGLE_DEG) / SWAY_SPEED * sin(SWAY_SPEED * seconds))


## Đầu tay đòn (dọc, cao) khi tay đòn ở góc này.
static func tip_at(deg: float) -> Vector2:
	return Vector2(0, PIVOT_HEIGHT) + Vector2(0, TIP).rotated(deg_to_rad(deg))


func set_shell(kind: Shell.Kind) -> void:
	_stone_size = BoardView.SHELL_RADIUS[kind] * STONE_SHARE
	if kind not in _stone_materials:
		var cover := Surfaces.material(&"cloth" if kind == Shell.Kind.LIGHT else &"limestone").duplicate() as StandardMaterial3D
		# Đá để nguyên màu ảnh, cho giống các viên trong đống mà người vừa nhặt.
		cover.albedo_color = BoardView.shell_color(kind) if kind == Shell.Kind.LIGHT else Color.WHITE
		_stone_materials[kind] = cover
	(_stone.mesh as PrimitiveMesh).material = _stone_materials[kind]
	_place_stone()


func moving() -> bool:
	return super() or (_stage == Stage.SHOT and _calm < CALM_TIME)


func step(delta: float) -> void:
	super(delta)
	if _stage == Stage.SHOT:
		var pieces := ceili(delta / PIECE)
		for i in pieces:
			_since_shot += delta / pieces
			_sling.step(tip_at(free_angle(_since_shot, _haste)), delta / pieces)
		var angle := free_angle(_since_shot, _haste)
		# Dây dừng một thoáng ở hai đầu nhịp đung đưa, nên phải đứng im đủ lâu mới tính là yên.
		_calm = _calm + delta if absf(angle) < 0.1 and _sling.is_still() else 0.0
		_open = move_toward(_open, 0.0, delta * 5.0)
		_pose_arm(angle, _weight_sway())


func pouch() -> Vector3:
	var at := _sling.points()[-1]
	return Vector3(at.x, at.y, 0)


func carry_stone(at: Vector3, shown: bool) -> void:
	_carried = shown and _stage == Stage.RELOADING and _reload < STONE_AT
	_carried_at = at
	if _stage == Stage.RELOADING and _reload < STONE_AT:
		_stone.visible = _carried
		_place_stone()


func stone_radius() -> float:
	return _stone_size


func pouch_velocity() -> Vector3:
	var speed := _sling.velocity()
	return Vector3(speed.x, speed.y, 0)


func collapse() -> void:
	super()
	_ropes.visible = false
	_carried = false
	_stone.visible = false


func _show_loaded() -> void:
	_sling.setup(tip_at(REST_ANGLE_DEG), POUCH_REST)
	_open = 1.0
	_taut = TAUT_LOADED
	_carried = false
	_stone.visible = true
	_place_stone()
	_pose_arm(REST_ANGLE_DEG, 0.0)


func _swing(from: float, to: float, seconds: float) -> void:
	var pieces := ceili(seconds / PIECE)
	for i in pieces:
		_sling.step(tip_at(swing_angle(lerpf(from, to, float(i + 1) / pieces))), seconds / pieces)
	_taut = lerpf(TAUT_LOADED, TAUT_SHOT, to)
	_place_stone()
	_pose_arm(swing_angle(to), 0.0)


func _let_go() -> void:
	_sling.release()
	_since_shot = 0.0
	_calm = 0.0
	_haste = ShotDirector.RELEASE_TIME / swing_time()
	_stone.visible = false


func _start_winding() -> void:
	_fetch_from = Vector2.INF


## Kéo đều tay: nhanh dần, đều, rồi chậm dần; `part` và kết quả từ 0 tới 1.
static func steady(part: float) -> float:
	var x := clampf(part, 0.0, 1.0)
	if x < WIND_EASE:
		return x * x / (2.0 * WIND_EASE * (1.0 - WIND_EASE))
	if x > 1.0 - WIND_EASE:
		return 1.0 - (1.0 - x) * (1.0 - x) / (2.0 * WIND_EASE * (1.0 - WIND_EASE))
	return (x - WIND_EASE * 0.5) / (1.0 - WIND_EASE)


func _wind(progress: float, delta: float) -> void:
	_since_shot += delta
	# Tay đòn có thể còn đung đưa; lực kéo thắng dần.
	var wound := steady(inverse_lerp(WIND_FROM, WIND_TO, progress))
	var angle := lerpf(free_angle(_since_shot, _haste), REST_ANGLE_DEG, wound)
	var tip := tip_at(angle)
	if progress < FETCH_FROM:
		_sling.step(tip, delta)
	elif progress < SLIDE_TO:
		if _fetch_from == Vector2.INF:
			_fetch_from = _sling.points()[-1]
		var fetched := _fetch_from.lerp(POUCH_FETCHED, smoothstep(FETCH_FROM, FETCH_TO, progress))
		_sling.step_held(tip, fetched.lerp(POUCH_REST, smoothstep(SLIDE_FROM, SLIDE_TO, progress)), delta)
	else:
		_sling.ease_to_rest(smoothstep(SLIDE_TO, 1.0, progress))
	_open = maxf(move_toward(_open, 0.0, delta * 5.0), smoothstep(FETCH_FROM, STONE_AT, progress))
	_taut = minf(move_toward(_taut, 1.0, delta), lerpf(1.0, TAUT_LOADED, smoothstep(WIND_TO, 1.0, progress)))
	_carried = _carried and progress < STONE_AT
	_stone.visible = _carried or progress >= STONE_AT
	_place_stone()
	_pose_arm(angle, _weight_sway() * (1.0 - wound))


## Thùng đá còn lắc bao nhiêu so với phương thẳng đứng, radian.
func _weight_sway() -> float:
	return WEIGHT_SWAY * exp(-1.2 * _since_shot) * sin(WEIGHT_SPEED * _since_shot)


func _place_stone() -> void:
	_stone.scale = Vector3.ONE * _stone_size
	_stone.position = _carried_at if _carried else pouch()


func _pose_arm(deg: float, sway: float) -> void:
	_arm.rotation.z = deg_to_rad(deg)
	# Thùng đá luôn treo thẳng đứng theo máy.
	_weight.rotation.z = sway - _arm.rotation.z
	_wheel_angle = _arm.rotation.z * WHEEL_RATIO
	for wheel in wheels:
		wheel.rotation.z = _wheel_angle
	_draw_ropes()


func _draw_ropes() -> void:
	var points := _sling.points()
	var last := points.size() - 1
	var hung := points[last]
	var strands: Array[PackedVector3Array] = []
	for side: float in [-1.0, 1.0]:
		var line := PackedVector3Array()
		for i in last:
			line.append(Vector3(points[i].x, points[i].y, side * 0.24 * pow(float(i) / (last - 1), 0.8)))
		var end := hung.lerp(points[last - 1], 0.15)
		line.append(Vector3(end.x, end.y, side * lerpf(0.17, 0.27, _open)))
		strands.append(line)
		var flip := Vector3(1, 1, side)
		var hook := _arm.transform * (HOOK * flip)
		var winch := PackedVector3Array()
		for i in 11:
			var part := i / 10.0
			winch.append(hook.lerp(DRUM * flip, part) + Vector3(-0.14, -0.5, 0) * sin(PI * part) * (1.0 - _taut))
		strands.append(winch)
	var out := (hung - points[last - 2]).normalized()
	var across := Vector3(-out.y, out.x, 0)
	var center := hung - out * 0.1 * (1.0 - _open)
	_ropes.show_ropes(strands, ROPE_RADIUS, RopeView.pouch_rows(Vector3(center.x, center.y, 0), Vector3(out.x, out.y, 0),
		across, 0.27, lerpf(0.16, 0.27, _open)))


## Đế, đỉnh khung, cột cờ, hai đầu tay đòn, thùng đá, chân tời, đuôi máng, móc kéo và các đầu nan.
func contact_points() -> PackedVector3Array:
	var points := PackedVector3Array([pole_top, Vector3(4.5, 0.42, 0)])
	for x: float in [-0.12, 0.12]:
		points.append(_arm.transform * Vector3(x, LONG_ARM + 0.05, 0))
	points.append(_arm.transform * Vector3(0, LONG_ARM + 0.38, 0))
	for x: float in [-0.39, 0.39]:
		points.append(_arm.transform * Vector3(x, -SHORT_ARM - 0.4, 0))
	for i in 8:
		points.append(_arm.transform * _weight.transform * WEIGHT_BOX.get_endpoint(i))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		for k in 8:
			points.append(wheels[i].transform * (Vector3.RIGHT.rotated(Vector3.BACK, TAU * k / 8.0) + Vector3(0, 0, 0.12 * side)))
		points.append(Vector3(-3.5, 1.35, 2.75 * side))
		for along: float in [-4.35, -2.65]:
			points.append(Vector3(along, 0.02, 2.27 * side))
		points.append(Vector3(-4.84, 0, 0.8 * side))
		points.append(Vector3(-4.84, 1.0, 0.8 * side))
		for along: float in [-0.7, 0.7]:
			points.append(Vector3(along, PIVOT_HEIGHT + 0.6, 1.9 * side))
		points.append(Vector3(0, PIVOT_HEIGHT + 0.78, 1.8 * side))
		for along: float in [-2.5, 3.0]:
			points.append(Vector3(along, PIVOT_HEIGHT * 0.5, 1.75 * side))
		for along: float in [-base_along, 0.0, base_along]:
			points.append(Vector3(along, 0.03, base_across * side))
	return points
