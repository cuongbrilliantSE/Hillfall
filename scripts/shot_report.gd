class_name ShotReport
extends RefCounted
## Kết quả một phát bắn: từng máy bị gì, và sai lệch so với máy địch gần nhất, nhìn từ phía máy bắn.

enum Cause { DIRECT, SPLASH, SLIDE }

## Trừ ít hơn mức này thì không báo.
const MIN_SHOWN_DAMAGE := 0.5

## Mỗi máy một mục: {"machine": MachineState, "damage": float, "cause": Cause, "down": bool}.
var hits: Array[Dictionary] = []
## Máy địch còn đứng lúc bắn và gần điểm rơi nhất; null nếu không có hoặc đạn ra ngoài.
var nearest: MachineState
var out_of_map := false
## Thành bị trúng và mất bao nhiêu độ bền; null nếu không trúng thành nào.
var castle: CastleState
var castle_damage := 0.0
## Màn chắn đã đỡ bớt cho thành.
var screened := false
## Máy mà kíp mệt vì vừa phá thành; null nếu không có.
var tired: MachineState
## Hụt mà gần thành địch hơn mọi máy địch thì sai lệch tính theo thành này.
var near_castle: CastleState
## Máy đáng ra trúng trực tiếp nhưng đã né kịp; null nếu không có.
var dodged: MachineState
var miss := 0.0
## Dương là quá xa, âm là ngắn.
var long := 0.0
## Dương là lệch phải.
var right := 0.0


static func make(shooter: MachineState, machines: Array[MachineState], r: FlightResult,
		castles: Array[CastleState] = []) -> ShotReport:
	var report := ShotReport.new()
	if r.outcome in [FlightResult.Outcome.OUT_OF_MAP, FlightResult.Outcome.TIMEOUT]:
		report.out_of_map = true
		return report
	var at := Vector2(r.end_position.x, r.end_position.z)
	report.miss = INF
	for machine in machines:
		if machine.standing and machine.side != shooter.side and machine.xz.distance_to(at) < report.miss:
			report.nearest = machine
			report.miss = machine.xz.distance_to(at)
	var target := report.nearest.xz if report.nearest != null else Vector2.ZERO
	for each in castles:
		if each.side != shooter.side and each.xz.distance_to(at) < report.miss:
			report.near_castle = each
			report.miss = each.xz.distance_to(at)
			target = each.xz
	if is_inf(report.miss):
		return report
	var forward := (target - shooter.xz).normalized()
	var offset := at - target
	report.long = offset.dot(forward)
	report.right = offset.dot(Vector2(-forward.y, forward.x))
	return report


## Ghi một máy vừa bị trừ độ bền; `shielded` là trúng qua khiên.
func add_hit(machine: MachineState, damage: float, cause: Cause, shielded := false) -> void:
	hits.append({"machine": machine, "damage": damage, "cause": cause, "down": not machine.standing, "shielded": shielded})


## Ghi một máy vừa đổ vì đất. Máy đã bị trừ trong phát này thì đổi mục cũ, giữ số đã trừ.
func add_slide(machine: MachineState) -> void:
	for hit in hits:
		if hit.machine == machine:
			hit.cause = Cause.SLIDE
			hit.down = true
			return
	add_hit(machine, 0.0, Cause.SLIDE)


## Đạn ra ngoài báo trước, rồi máy bị hạ, rồi máy bị trừ. Không máy nào bị gì thì báo sai lệch.
func text() -> String:
	var parts := PackedStringArray()
	if out_of_map:
		parts.append("Đạn bay ra khỏi bản đồ")
	if castle != null:
		var name := castle.label()
		if not castle.standing():
			parts.append("%s sụp đổ!" % (name[0].to_upper() + name.substr(1)))
		elif castle_damage > 0.0:
			parts.append(("Màn chắn đỡ cho %s, trừ %d!" if screened else "Trúng %s, trừ %d!") % [name, roundi(castle_damage)])
		else:
			parts.append("%s không hề hấn, đạn này quá nhẹ" % (name[0].to_upper() + name.substr(1)))
	if dodged != null:
		parts.append("%s né kịp!" % dodged.label())
	for down: bool in [true, false]:
		for hit in hits:
			if hit.down == down and (down or hit.damage >= MIN_SHOWN_DAMAGE):
				parts.append(_hit_text(hit))
	if tired != null and castle.standing():
		parts.append("Kíp %s mệt" % tired.label())
	# Câu đã có dấu than thì không thêm dấu chấm.
	return _miss_text() if parts.is_empty() else ". ".join(parts).replace("!. ", "! ")


static func _hit_text(hit: Dictionary) -> String:
	var label: String = hit.machine.label()
	if hit.cause == Cause.SLIDE:
		return "Đất sụt, %s đổ!" % label
	var direct: bool = hit.cause == Cause.DIRECT
	var start := ("Trúng %s, " if direct else "Đá văng trúng %s, ") % label
	if hit.shielded:
		start = "Khiên của %s đỡ rồi vỡ, " % label
	if hit.down:
		return start + "phá hủy!"
	return start + "trừ %d%s" % [roundi(hit.damage), "!" if direct else ""]


func _miss_text() -> String:
	if nearest == null and near_castle == null:
		return "Không trúng máy nào"
	# Sát máy địch (dưới 10 m) thì ghi một chữ số lẻ.
	var decimal := snappedf(miss, 0.1) < 10.0
	var step := 0.1 if decimal else 1.0
	var parts := PackedStringArray()
	if snappedf(long, step) != 0.0:
		parts.append("%s %s m" % ["xa" if long > 0.0 else "ngắn", _metres(absf(long), decimal)])
	if snappedf(right, step) != 0.0:
		parts.append("lệch %s %s m" % ["phải" if right > 0.0 else "trái", _metres(absf(right), decimal)])
	var text := "Cách %s: %s m" % [near_castle.label() if near_castle != null else nearest.label(), _metres(miss, decimal)]
	return text if parts.is_empty() else "%s (%s)" % [text, ", ".join(parts)]


static func _metres(value: float, decimal: bool) -> String:
	if decimal:
		return ("%.1f" % value).replace(".", ",")
	return str(roundi(value))
