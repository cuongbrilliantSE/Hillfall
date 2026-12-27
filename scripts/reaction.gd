class_name Reaction
extends RefCounted
## Bên bị bắn phản ứng trong lúc đạn bay: một máy né hoặc dựng khiên, hoặc thành căng màn chắn. Chạy theo bước 1/120 giây nên cùng lệnh
## thì cùng kết quả. Không biết đạn sẽ rơi đâu, không vẽ gì.

enum Kind { NONE, DODGE, SHIELD, SCREEN }

## Các máy bị báo động, gần chỗ rơi nhất đứng trước.
var threatened: Array[MachineState]
## Thành bị báo động; null nếu đạn không tới gần, hoặc không hại được thành.
var castle: CastleState
## Máy sẽ phản ứng; null nếu không máy nào còn cách, hoặc đang lo cho thành.
var machine: MachineState
## Đang lo cho thành thay vì một máy.
var guarding := false
var kind := Kind.NONE
## Đã né được mấy mét, và mấy giây kể từ lúc quyết định.
var went := 0.0
var clock := 0.0
## Hướng đang kéo (x, z), dài 1; bằng 0 là đang dừng.
var way := Vector2.ZERO
## Được gọi trước mỗi bước với chính đối tượng này, để máy tính chơi phe bị bắn.
var pilot: Callable

var _rules: DriveRules
var _round: int
var _c: Tuning


func _init(rules: DriveRules, in_danger: Array[MachineState], round_number: int, c: Tuning,
		castle_in_danger: CastleState = null) -> void:
	_rules = rules
	threatened = in_danger
	castle = castle_in_danger
	_round = round_number
	_c = c
	for each in threatened:
		if can_dodge(each) or can_shield(each):
			machine = each
			break
	guarding = machine == null and can_screen()


func can_dodge(each: MachineState) -> bool:
	return each.standing and _round < _c.showdown_round and _round > each.tired_until and not each.is_hurt()


func can_shield(each: MachineState) -> bool:
	return each.standing and each.shield_left


func can_screen() -> bool:
	return castle != null and castle.standing() and castle.screens_left > 0


## Có máy hoặc thành nào bị nhắm không.
func any_threat() -> bool:
	return castle != null or not threatened.is_empty()


## Đổi sang máy bị báo động khác, khi chưa làm gì.
func pick(wanted: MachineState) -> bool:
	if kind != Kind.NONE or wanted not in threatened or not (can_dodge(wanted) or can_shield(wanted)):
		return false
	machine = wanted
	guarding = false
	return true


## Chuyển sang lo cho thành, khi chưa làm gì.
func pick_castle() -> bool:
	if kind != Kind.NONE or not can_screen():
		return false
	machine = null
	guarding = true
	return true


## Đổi sang máy bị báo động kế tiếp còn phản ứng được; thành đứng sau máy cuối.
func pick_next() -> bool:
	var count := threatened.size() + 1
	var at := threatened.size() if guarding else threatened.find(machine)
	for i in range(1, count):
		var next := (at + i) % count
		if pick_castle() if next == threatened.size() else pick(threatened[next]):
			return true
	return false


## Kéo máy về phía `toward`; bằng 0 là dừng lại. Trả false nếu không né được.
func steer(toward: Vector2) -> bool:
	if machine == null or kind in [Kind.SHIELD, Kind.SCREEN]:
		return false
	if kind == Kind.NONE:
		if toward.is_zero_approx() or not can_dodge(machine):
			return false
		kind = Kind.DODGE
		clock = 0.0
	way = toward.normalized()
	return true


## Dựng khiên cho máy, hoặc căng màn chắn nếu đang lo cho thành.
func raise_shield() -> bool:
	if guarding and kind == Kind.NONE and can_screen():
		kind = Kind.SCREEN
		clock = 0.0
		return true
	if machine == null or kind != Kind.NONE or not can_shield(machine):
		return false
	kind = Kind.SHIELD
	clock = 0.0
	return true


## Còn việc gì để làm trước khi đạn tới không.
func pending() -> bool:
	match kind:
		Kind.DODGE:
			return went < _c.dodge_metres - 0.01
		Kind.SHIELD, Kind.SCREEN:
			return clock < _c.shield_ready
	return machine != null or guarding


## 0 tới 1: kíp đã vào vị trí, hoặc khiên đã dựng xong tới đâu.
func readiness() -> float:
	if kind == Kind.NONE:
		return 0.0
	return clampf(clock / (_c.dodge_ready if kind == Kind.DODGE else _c.shield_ready), 0.0, 1.0)


## Khiên của `each` đã dựng xong và đang che nó.
func shields(each: MachineState) -> bool:
	return kind == Kind.SHIELD and each == machine and clock >= _c.shield_ready


## Màn chắn của `each` đã căng xong.
func screens(each: CastleState) -> bool:
	return kind == Kind.SCREEN and each == castle and clock >= _c.shield_ready


func tick(delta: float) -> void:
	if pilot.is_valid():
		pilot.call(self)
	if kind == Kind.NONE:
		return
	clock += delta
	if kind != Kind.DODGE or clock < _c.dodge_ready or way.is_zero_approx() or went >= _c.dodge_metres:
		return
	var metres := minf(_c.dodge_speed * delta, _c.dodge_metres - went)
	var moved := _rules.move(machine, way, metres, INF).x
	if moved > 0.0:
		went += moved
		machine.tired_until = _round + _c.tired_rounds
