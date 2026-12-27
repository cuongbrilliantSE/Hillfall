class_name MatchState
extends RefCounted
## Diễn biến một trận: lượt, vòng, gió, khói và phân thắng bại. Không vẽ gì.

enum Outcome { PLAYING, BLUE_WINS, RED_WINS, DRAW }

signal turn_changed

## Độ bền là tổng số thực, lệch dưới mức này coi như bằng nhau.
const HEALTH_TIE := 0.01

var machines: Array[MachineState]
# Ghi đủ tên lớp: Godot có sẵn một enum Side khác.
var side := MachineState.Side.BLUE
## Vòng đang đánh, từ 1; mỗi vòng Xanh đi rồi tới Đỏ.
var round_number := 1
## Phe đang đi đã hành động trong lượt này chưa.
var acted := false
var selected: MachineState
## Máy được kéo đi trong lượt này, null nếu chưa; và quãng còn lại của nó, mét trên cỏ.
var driven: MachineState
var drive_left := 0.0
var wind: WindSource
## Thành của hai phe, Xanh trước.
var castles: Array[CastleState] = []
## Mỗi đám khói: {"at": Vector2, "side": phe thả}.
var smokes: Array[Dictionary] = []

var _c: Tuning
## Máy mỗi phe chọn lần trước, theo thứ tự của MachineState.Side.
var _last_pick: Array[MachineState] = [null, null]


func _init(all_machines: Array[MachineState], seed_value: int, c: Tuning) -> void:
	machines = all_machines
	_c = c
	wind = WindSource.new(seed_value, c)
	selected = _pick()


## Chỉ chọn được máy phe mình còn đứng, và chưa hành động trong lượt.
func select(machine: MachineState) -> bool:
	if acted or machine.side != side or not machine.standing:
		return false
	selected = machine
	return true


func can_act() -> bool:
	return not acted and outcome() == Outcome.PLAYING and selected.standing


func mark_acted() -> void:
	acted = true


## Chuyển lượt. Hết lượt Đỏ là hết vòng: gió đổi. Trận đã kết thúc thì thôi.
func end_turn() -> void:
	if outcome() != Outcome.PLAYING:
		return
	_last_pick[side] = selected
	if side == MachineState.Side.RED:
		side = MachineState.Side.BLUE
		round_number += 1
		wind.advance()
	else:
		side = MachineState.Side.RED
	acted = false
	driven = null
	# Khói của phe nào thì tan khi phe đó tới lượt.
	smokes = smokes.filter(func(smoke: Dictionary) -> bool: return smoke.side != side)
	selected = _pick()
	turn_changed.emit()


func castle_of(of_side: MachineState.Side) -> CastleState:
	for castle in castles:
		if castle.side == of_side:
			return castle
	return null


## Đã tới lúc quyết chiến: không ai né được nữa.
func showdown() -> bool:
	return round_number >= _c.showdown_round


## Độ bền thành Xanh hơn thành Đỏ bao nhiêu; lệch rất ít thì coi như bằng.
func castle_lead() -> float:
	if castles.is_empty():
		return 0.0
	var gap := castle_of(MachineState.Side.BLUE).health - castle_of(MachineState.Side.RED).health
	return 0.0 if absf(gap) < HEALTH_TIE else gap


## Mất thành hoặc hết máy thì thua ngay. Hết vòng cuối thì so thành, rồi số máy, rồi tổng độ bền máy.
func outcome() -> Outcome:
	var blue := standing_count(MachineState.Side.BLUE)
	var red := standing_count(MachineState.Side.RED)
	if castles.any(func(castle: CastleState) -> bool: return not castle.standing()):
		return _leader(castle_lead())
	if blue == 0 or red == 0:
		return _leader(blue - red)
	if round_number <= _c.round_limit:
		return Outcome.PLAYING
	if castle_lead() != 0.0:
		return _leader(castle_lead())
	if blue != red:
		return _leader(blue - red)
	var gap := total_health(MachineState.Side.BLUE) - total_health(MachineState.Side.RED)
	return _leader(0.0 if absf(gap) < HEALTH_TIE else gap)


func standing_count(of_side: MachineState.Side) -> int:
	return _standing(of_side).size()


## Chỉ cộng máy còn đứng.
func total_health(of_side: MachineState.Side) -> float:
	var total := 0.0
	for machine in _standing(of_side):
		total += machine.health
	return total


## Phe đang đi thả khói xuống điểm (x, z).
func add_smoke(at: Vector2) -> void:
	smokes.append({"at": at, "side": side})


func in_smoke(at: Vector2) -> bool:
	return smokes.any(func(smoke: Dictionary) -> bool: return at.distance_to(smoke.at) <= _c.smoke_radius)


## `lead` dương là Xanh hơn, âm là Đỏ hơn.
func _leader(lead: float) -> Outcome:
	if lead == 0.0:
		return Outcome.DRAW
	return Outcome.BLUE_WINS if lead > 0.0 else Outcome.RED_WINS


func _standing(of_side: MachineState.Side) -> Array[MachineState]:
	return machines.filter(func(machine: MachineState) -> bool: return machine.side == of_side and machine.standing)


## Máy đầu lượt: máy phe này chọn lần trước nếu còn đứng, không thì máy còn đứng số nhỏ nhất.
func _pick() -> MachineState:
	var last := _last_pick[side]
	if last != null and last.standing:
		return last
	var first: MachineState = null
	for machine in _standing(side):
		if first == null or machine.number < first.number:
			first = machine
	return first
