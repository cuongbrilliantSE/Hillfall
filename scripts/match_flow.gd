class_name MatchFlow
extends RefCounted
## Trình tự một trận: nối luật chơi (MatchState) với phát bắn (ShotDirector) và quyết định
## lúc nào được làm gì. Cũng giữ các câu báo của trận. Không vẽ gì.

## Đã bắn hoặc kê lại và đất đã yên đủ lâu để xem kết quả: lượt vừa tự chuyển.
signal turn_timed_out

const RESTART_SECONDS := 3.0
## Thời gian xem kết quả trước khi tự chuyển lượt.
const RESULT_SECONDS := 4.0
## Đầu lượt mới bỏ qua lệnh kết thúc lượt chừng này giây, kẻo bấm đúp làm mất lượt đối phương.
const TURN_GUARD_SECONDS := 0.5
## Lượt tự chuyển thì bỏ qua lâu hơn: người vừa bắn có thể đang định bấm Enter.
const TIMED_OUT_GUARD_SECONDS := 1.5
const END_HINT := "Sắp chuyển lượt, bấm Enter để sang ngay"
const RESTART_HINT := "Bấm F5 lần nữa để chơi lại từ đầu"
const BALANCED := "Máy đang cân bằng"
const TOO_STEEP := "Đất quá dốc, không kê được"
const ONE_HAUL := "Mỗi lượt chỉ kéo được một máy"
const HAUL_SPENT := "Máy này đã đi hết quãng của lượt"
const HAUL_BLOCKED := "Không đi được hướng này: dốc quá hoặc có vật chắn"
const SHOWDOWN := "QUYẾT CHIẾN, không ai né được nữa! "
const LEVELLED := "Đã kê lại máy"
const COMPUTER_TEXTS: Array[String] = ["Đối thủ XANH đang tính…", "Đối thủ ĐỎ đang tính…"]
const TURN_TEXTS: Dictionary[MachineState.Side, String] = {
	MachineState.Side.BLUE: "Lượt XANH: chọn máy, chọn đạn, căn rồi bắn",
	MachineState.Side.RED: "Lượt ĐỎ: chọn máy, chọn đạn, căn rồi bắn",
}
const WINNER_TEXTS: Dictionary[MatchState.Outcome, String] = {
	MatchState.Outcome.PLAYING: "",
	MatchState.Outcome.BLUE_WINS: "XANH THẮNG!",
	MatchState.Outcome.RED_WINS: "ĐỎ THẮNG!",
	MatchState.Outcome.DRAW: "HÒA!",
}

## Một mảnh đất dùng cho mọi ván; chơi lại thì chép đất gốc vào.
var field := TerrainField.new()
var state: MatchState
var director: ShotDirector
var rules: DriveRules
## Phe nào do máy điều khiển, theo thứ tự của MachineState.Side.
var computer: Array[bool] = [false, false]

var _c: Tuning
var _fresh: TerrainField
## Đã có máy nào hành động trong trận chưa.
var _anyone_acted := false
## Còn bao nhiêu giây để bấm F5 lần hai.
var _restart_left := 0.0
## Còn bao nhiêu giây chưa nhận lệnh kết thúc lượt.
var _guard_left := 0.0
## Còn bao nhiêu giây xem kết quả; chỉ trôi khi lượt này đã hành động và đất đã yên.
var _result_left := RESULT_SECONDS


func _init(c: Tuning) -> void:
	_c = c
	_fresh = BattleMap.build(c)


## Trận mới, bỏ hẳn trận cũ dù đang ở pha nào.
func start(seed_value: int) -> void:
	field.copy_from(_fresh)
	state = MatchState.new(BattleMap.machines(field, _c), seed_value, _c)
	director = ShotDirector.new(field, _c, state.machines)
	for side: MachineState.Side in [MachineState.Side.BLUE, MachineState.Side.RED]:
		state.castles.append(CastleState.new(side, field, _c))
	director.castles = state.castles
	director.impact.connect(_on_impact)
	rules = DriveRules.new(field, state.machines, PropsLayout.build(field, state.machines), _c)
	director.rules = rules
	_anyone_acted = false
	_restart_left = 0.0
	_guard_left = 0.0
	_result_left = RESULT_SECONDS


func advance(delta: float) -> void:
	# Đang hỏi chơi lại thì dừng đếm, để câu hỏi không bị lượt mới che mất.
	var counting := state.acted and at_rest() and not is_over() and _restart_left <= 0.0
	_restart_left = maxf(0.0, _restart_left - delta)
	_guard_left = maxf(0.0, _guard_left - delta)
	director.advance(delta)
	if not counting:
		return
	_result_left -= delta
	if _result_left <= 0.0 and end_turn():
		_guard_left = TIMED_OUT_GUARD_SECONDS
		turn_timed_out.emit()


## Đạn đã rơi và đất đã yên.
func at_rest() -> bool:
	return director.phase in [ShotDirector.Phase.AIMING, ShotDirector.Phase.LANDED]


## Trận đã phân thắng bại và đất đã yên.
func is_over() -> bool:
	return at_rest() and state.outcome() != MatchState.Outcome.PLAYING


## Phe đang đi còn được ngắm, bắn, kê lại.
func can_act() -> bool:
	return director.phase == ShotDirector.Phase.AIMING and state.can_act()


func machine(side: MachineState.Side, number: int) -> MachineState:
	for each in state.machines:
		if each.side == side and each.number == number:
			return each
	return null


## Tới lượt một phe do máy điều khiển.
func computer_turn() -> bool:
	return computer[state.side]


func select(wanted: MachineState) -> bool:
	return can_act() and state.select(wanted)


## Máy còn đứng kế tiếp theo số thứ tự, hết thì vòng lại.
func next_machine() -> MachineState:
	var own := state.machines.filter(func(each: MachineState) -> bool: return each.side == state.side)
	var at := own.find(state.selected)
	for i in range(1, own.size()):
		var next: MachineState = own[(at + i) % own.size()]
		if next.standing:
			return next
	return state.selected


## Kéo máy đang chọn về phía `way` (x, z) trong `delta` giây. Mỗi lượt chỉ một máy được đi, trước khi bắn.
func drive(way: Vector2, delta: float) -> bool:
	if not can_act() or way.is_zero_approx() or drive_left() <= 0.0:
		return false
	var machine := state.selected
	if state.driven == null:
		state.drive_left = drive_left()
	var went := rules.move(machine, way.normalized(), _c.drive_speed * delta, state.drive_left)
	if went.x <= 0.0:
		return false
	state.driven = machine
	state.drive_left -= went.y
	_anyone_acted = true
	return true


## Máy đang chọn còn đi được mấy mét trên cỏ trong lượt này.
func drive_left() -> float:
	if state.driven == null:
		return rules.metres_of(state.selected)
	return state.drive_left if state.driven == state.selected else 0.0


## Vì sao máy đang chọn không đi được.
func haul_refusal() -> String:
	if state.driven != null and state.driven != state.selected:
		return ONE_HAUL
	return HAUL_SPENT if drive_left() <= 0.0 else HAUL_BLOCKED


func fire() -> bool:
	if not can_act():
		return false
	_mark_acted()
	director.round_number = state.round_number
	return director.fire(state.selected, state.wind.current)


## Bên bị bắn là người và còn né hoặc dựng khiên được.
func defender_may_react() -> bool:
	return director.phase in [ShotDirector.Phase.RELEASING, ShotDirector.Phase.FLYING] \
		and director.reaction.pending() and not computer[defender()]


## Xem nhanh; bị từ chối khi bên bị bắn còn quyền phản ứng.
func skip() -> bool:
	if defender_may_react():
		return false
	director.skip()
	return true


## Phe bị bắn trong phát đang bay.
func defender() -> MachineState.Side:
	return (1 - state.side) as MachineState.Side


## Người chơi đang ở phía bị nhắm, dù còn làm gì được hay không.
func defending() -> bool:
	return director.phase in [ShotDirector.Phase.RELEASING, ShotDirector.Phase.FLYING] \
		and director.reaction.any_threat() and not computer[defender()]


## Câu báo cho bên bị bắn lúc đạn đang bay.
func alarm_text() -> String:
	var reaction := director.reaction
	if reaction.guarding or reaction.threatened.is_empty():
		return _castle_alarm_text(reaction)
	if reaction.machine == null:
		return "%s bị nhắm! Kíp còn mệt, khiên cũng hết" % reaction.threatened[0].label()
	var label := reaction.machine.label()
	match reaction.kind:
		Reaction.Kind.DODGE:
			if reaction.readiness() < 1.0:
				return "%s: kíp đang chạy vào vị trí…" % label
			return "%s đang né: %s m" % [label, ("%.1f" % reaction.went).replace(".", ",")]
		Reaction.Kind.SHIELD:
			return "%s: %s" % [label, "đang dựng khiên…" if reaction.readiness() < 1.0 else "khiên đã dựng, Space xem nhanh"]
	var ways := PackedStringArray()
	if reaction.can_dodge(reaction.machine):
		ways.append("mũi tên để né")
	if reaction.can_shield(reaction.machine):
		ways.append("C dựng khiên")
	if reaction.threatened.size() > 1 or reaction.can_screen():
		ways.append("Tab đổi chỗ")
	return "%s bị nhắm: %s" % [label, ", ".join(ways)]


func _castle_alarm_text(reaction: Reaction) -> String:
	var name := "Thành %s" % ("Xanh" if reaction.castle.side == MachineState.Side.BLUE else "Đỏ")
	if reaction.kind == Reaction.Kind.SCREEN:
		return "%s: %s" % [name, "đang căng màn chắn…" if reaction.readiness() < 1.0 else "màn chắn đã căng, Space xem nhanh"]
	if not reaction.can_screen():
		return "%s bị nhắm! Đã hết màn chắn" % name
	var text := "%s bị nhắm, %s: C căng màn chắn (còn %d)" % [name, director.last_shell.label, reaction.castle.screens_left]
	return text if reaction.threatened.is_empty() else text + ", Tab đổi chỗ"


## Kê lại máy đang chọn. Trả câu báo; bị từ chối thì không mất lượt.
func level() -> String:
	var selected := state.selected
	if selected.is_balanced():
		return BALANCED
	if not selected.level():
		return TOO_STEEP
	_mark_acted()
	return "%s. %s" % [LEVELLED, END_HINT]


## Chỉ chuyển lượt khi đất đã yên, trận còn tiếp và lượt này không vừa mới bắt đầu.
func end_turn() -> bool:
	if _guard_left > 0.0 or not at_rest() or is_over():
		return false
	# Đang giữ hình 2 giây sau phát bắn thì thôi giữ.
	director.skip()
	state.end_turn()
	_guard_left = TURN_GUARD_SECONDS
	_result_left = RESULT_SECONDS
	return true


## Trả true nếu được chơi lại ngay: hết trận, chưa có gì xảy ra, hoặc đây là lần bấm thứ hai.
func ask_restart() -> bool:
	var untouched := state.round_number == 1 and state.side == MachineState.Side.BLUE and not _anyone_acted
	if is_over() or untouched or _restart_left > 0.0:
		return true
	_restart_left = RESTART_SECONDS
	return false


func turn_text() -> String:
	return (SHOWDOWN if state.showdown() else "") + (COMPUTER_TEXTS if computer_turn() else TURN_TEXTS)[state.side]


## Trống nếu trận còn tiếp.
func winner_text() -> String:
	return WINNER_TEXTS[state.outcome()]


## Câu báo khi trận dừng vì hết vòng cuối: phe nào hơn, và hơn về cái gì.
func limit_text() -> String:
	var reason := "hai phe ngang nhau"
	if state.outcome() != MatchState.Outcome.DRAW:
		var blue := MachineState.Side.BLUE
		var red := MachineState.Side.RED
		var by_machines := state.standing_count(blue) != state.standing_count(red)
		var winner := "Xanh" if state.outcome() == MatchState.Outcome.BLUE_WINS else "Đỏ"
		reason = "%s còn nhiều %s hơn" % [winner, "máy" if by_machines else "độ bền máy"]
		if state.castle_lead() != 0.0:
			reason = "thành %s vững hơn" % winner
	return "Hết %d vòng, %s" % [_c.round_limit, reason]


## Kết quả phát vừa rồi; trận còn tiếp thì báo sắp chuyển lượt.
func result_text() -> String:
	var text := director.last_report.text()
	if is_over():
		return text
	return text + (" " if text.ends_with("!") else ". ") + END_HINT


func _mark_acted() -> void:
	state.mark_acted()
	_anyone_acted = true


func _on_impact(_radius: float) -> void:
	if director.last_shell.smokes:
		var end := director.last_flight.end_position
		state.add_smoke(Vector2(end.x, end.z))
