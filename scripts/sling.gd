class_name Sling
extends RefCounted
## Dây văng: chuỗi điểm nối nhau từ đầu tay đòn tới túi, tọa độ (dọc, cao) trong mặt phẳng của máy.
## Tính theo nhịp cố định, phần lẻ của khung hình để dành, nên nhịp vẽ nào cũng cho cùng cú vung.

const LENGTH := 3.3
const LINKS := 11
const STEP := 1.0 / 240.0
const FALL := Vector2(0, -9.81) * STEP * STEP
## Số lần chỉnh lại chiều dài và chạm sàn mỗi nhịp.
const ROUNDS := 4
## Phần tốc độ còn lại sau mỗi nhịp: lúc mang đá, và lúc túi rỗng bị gió cản.
const LOADED_KEEP := 0.9995
const EMPTY_KEEP := 0.992
## Độ nhẹ (nghịch đảo khối lượng, so với một mắt dây) của túi có đá và túi rỗng.
const LOADED_EASE := 0.03
const EMPTY_EASE := 0.6
## Mặt máng, tính cả nửa bề dày dây, và đất dưới chân máy.
const TROUGH_BACK := -4.9
const TROUGH_FRONT := 1.3
const TROUGH_TOP := 0.8
const GROUND_TOP := 0.08
## Ngoài đuôi máng sàn hạ dần trong chừng này mét, để dây vắt qua mép không bị nhấc bổng một nhịp.
const TROUGH_EDGE := 0.5
## Mọi điểm chậm hơn mức này (m/s) thì coi như đã yên.
const STILL := 0.03
const SETTLE_STEPS := 1500

## Thế nằm yên đã tính, theo [đầu tay đòn, túi]; máy nào cũng như nhau.
static var _rests: Dictionary[Array, PackedVector2Array] = {}

var _now := PackedVector2Array()
var _before := PackedVector2Array()
var _loaded := true
var _tip := Vector2.ZERO
## Phần nhịp chưa tính, giây.
var _left := 0.0
var _rest := PackedVector2Array()
## Hình dây lúc bắt đầu đưa về thế nằm yên; trống nếu chưa.
var _easing_from := PackedVector2Array()


## Dây nằm yên giữa `tip` và túi có đá ở `pouch`.
func setup(tip: Vector2, pouch: Vector2) -> void:
	var key := [tip, pouch]
	if key not in _rests:
		_rests[key] = _hang(tip, pouch)
	_rest = _rests[key]
	_now = _rest.duplicate()
	_before = _rest.duplicate()
	_loaded = true
	_tip = tip
	_left = 0.0
	_easing_from.clear()


## Đầu tay đòn đi đều tới `tip` trong `delta` giây, dây chạy theo.
func step(tip: Vector2, delta: float) -> void:
	_run(tip, delta, false, Vector2.ZERO)


## Như step(), nhưng túi được cầm đưa tới `pouch`.
func step_held(tip: Vector2, pouch: Vector2, delta: float) -> void:
	_run(tip, delta, true, pouch)


## Đá rời túi.
func release() -> void:
	_loaded = false


## Đưa dây từ hình hiện tại về thế nằm yên trước cú bắn; `part` đi từ 0 tới 1.
func ease_to_rest(part: float) -> void:
	if _easing_from.is_empty():
		_easing_from = points()
	for i in _now.size():
		_now[i] = _easing_from[i].lerp(_rest[i], part)
	_before = _now.duplicate()
	_tip = _now[0]
	_left = 0.0


## Các điểm từ đầu tay đòn tới túi, tính tới đúng lúc này kể cả phần nhịp lẻ.
func points() -> PackedVector2Array:
	if _left <= 0.0:
		return _now.duplicate()
	var result := PackedVector2Array()
	for i in _now.size():
		var at := _now[i] + (_now[i] - _before[i]) * (_left / STEP)
		at.y = maxf(at.y, floor_at(at.x))
		result.append(at)
	return result


## Tốc độ của túi, m/s.
func velocity() -> Vector2:
	return (_now[-1] - _before[-1]) / STEP


func is_still() -> bool:
	var limit := STILL * STEP
	for i in _now.size():
		if _now[i].distance_squared_to(_before[i]) > limit * limit:
			return false
	return true


## Chỗ thấp nhất dây được xuống tới.
static func floor_at(along: float) -> float:
	if along >= TROUGH_FRONT:
		return GROUND_TOP
	return lerpf(GROUND_TOP, TROUGH_TOP, clampf((along - TROUGH_BACK) / TROUGH_EDGE + 1.0, 0.0, 1.0))


static func _hang(tip: Vector2, pouch: Vector2) -> PackedVector2Array:
	var sling := Sling.new()
	sling._tip = tip
	sling._loaded = false
	for i in LINKS + 1:
		var part := float(i) / LINKS
		sling._now.append(tip.lerp(pouch, part) + Vector2.DOWN * sin(PI * part) * 0.45)
	sling._before = sling._now.duplicate()
	for i in SETTLE_STEPS:
		sling._advance(tip, true, pouch)
	return sling._now


func _run(tip: Vector2, delta: float, held: bool, pouch: Vector2) -> void:
	if delta <= 0.0:
		return
	_easing_from.clear()
	var tip_from := _tip
	var pouch_from := _now[-1]
	var skipped := _left
	var count := int((_left + delta) / STEP)
	for i in count:
		var part := ((i + 1) * STEP - skipped) / delta
		_advance(tip_from.lerp(tip, part), held, pouch_from.lerp(pouch, part))
	_left += delta - count * STEP
	_tip = tip


func _advance(tip: Vector2, held: bool, pouch: Vector2) -> void:
	var keep := LOADED_KEEP if _loaded else EMPTY_KEEP
	for i in range(1, LINKS + 1):
		var moved := (_now[i] - _before[i]) * keep
		_before[i] = _now[i]
		_now[i] += moved + FALL
	_before[0] = _now[0]
	_now[0] = tip
	if held:
		_now[LINKS] = pouch
	var pouch_ease := 0.0 if held else (LOADED_EASE if _loaded else EMPTY_EASE)
	for i in ROUNDS:
		_tighten(pouch_ease)
		for k in range(1, LINKS + 1):
			_now[k].y = maxf(_now[k].y, floor_at(_now[k].x))


## Kéo mọi đoạn về đúng chiều dài cùng lúc: giải hệ ba đường chéo của lực căng, đi xuôi rồi đi ngược.
func _tighten(pouch_ease: float) -> void:
	var link := LENGTH / LINKS
	var ways := PackedVector2Array()
	var pulls := PackedFloat32Array()
	var ratios := PackedFloat32Array()
	var last_ratio := 0.0
	var last_pull := 0.0
	for i in LINKS:
		var span := _now[i + 1] - _now[i]
		var length := maxf(span.length(), 0.0001)
		var way := span / length
		var near := 0.0 if i == 0 else 1.0
		var far := pouch_ease if i == LINKS - 1 else 1.0
		var shared := -near * way.dot(ways[i - 1]) if i > 0 else 0.0
		# Thêm một chút co giãn để hệ vẫn giải được khi dây thẳng căng giữa hai đầu cố định.
		var scale := 1.0 / (near + far + 0.0005 - shared * last_ratio)
		last_pull = (length - link - shared * last_pull) * scale
		ways.append(way)
		pulls.append(last_pull)
		# Hệ số với đoạn kế; đoạn kế chưa biết hướng nên nhân sau.
		var next_way := (_now[i + 2] - _now[i + 1]).normalized() if i < LINKS - 1 else Vector2.ZERO
		last_ratio = -far * way.dot(next_way) * scale
		ratios.append(last_ratio)
	for i in range(LINKS - 2, -1, -1):
		pulls[i] -= ratios[i] * pulls[i + 1]
	for i in LINKS:
		var shift := ways[i] * pulls[i]
		if i > 0:
			_now[i] += shift
		_now[i + 1] -= shift * (pouch_ease if i == LINKS - 1 else 1.0)
