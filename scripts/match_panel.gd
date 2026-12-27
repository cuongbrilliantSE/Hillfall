class_name MatchPanel
extends HBoxContainer
## Cờ đuôi nheo màu phe đang đi, rồi số máy còn đứng và độ bền thành của hai phe; phe đang đi sáng hơn.

const PENNANT := Vector2(64, 92)
const PIP := 8.0
const PIP_STEP := 21.0
const ROW := 30.0
const CASTLE := Vector2(120, 8)
const NAMES: Dictionary[MachineState.Side, String] = {
	MachineState.Side.BLUE: "XANH", MachineState.Side.RED: "ĐỎ"}

var _pennant := Control.new()
var _counts: Array[Label] = []
var _pips: Array[Control] = []
var _castle_bars: Array[Control] = []
var _castle_parts: Array[float] = [1.0, 1.0]
var _standing: Array[int] = [0, 0]
var _totals: Array[int] = [0, 0]
## Phe đang đi; -1 là trận đã xong.
var _marked := -1


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 18)
	_pennant.custom_minimum_size = PENNANT
	_pennant.mouse_filter = MOUSE_FILTER_IGNORE
	_pennant.draw.connect(_draw_pennant)
	add_child(_pennant)
	var grid := GridContainer.new()
	grid.mouse_filter = MOUSE_FILTER_IGNORE
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 2)
	add_child(grid)
	for side: MachineState.Side in [MachineState.Side.BLUE, MachineState.Side.RED]:
		var count := Label.new()
		count.custom_minimum_size.x = 124
		count.add_theme_font_override("font", HudTheme.BOLD)
		grid.add_child(count)
		_counts.append(count)
		_pips.append(_canvas(grid, Vector2(5 * PIP_STEP, ROW), _draw_pips.bind(side)))
		_castle_bars.append(_canvas(grid, Vector2(CASTLE.x + 34, ROW), _draw_castle.bind(side)))


static func _canvas(parent: Control, wanted: Vector2, draw_it: Callable) -> Control:
	var canvas := Control.new()
	canvas.custom_minimum_size = wanted
	canvas.size_flags_vertical = SIZE_SHRINK_CENTER
	canvas.mouse_filter = MOUSE_FILTER_IGNORE
	canvas.draw.connect(draw_it)
	parent.add_child(canvas)
	return canvas


func show_match(state: MatchState) -> void:
	_marked = state.side if state.outcome() == MatchState.Outcome.PLAYING else -1
	_pennant.queue_redraw()
	for side: MachineState.Side in [MachineState.Side.BLUE, MachineState.Side.RED]:
		_standing[side] = state.standing_count(side)
		_totals[side] = state.machines.filter(func(machine: MachineState) -> bool: return machine.side == side).size()
		_counts[side].text = "%s %d" % [NAMES[side], _standing[side]]
		_counts[side].add_theme_color_override("font_color", Hud.PALE_GOLD if _marked == side else Hud.CREAM)
		var castle := state.castle_of(side)
		_castle_parts[side] = castle.part() if castle != null else 1.0
		for part: Control in [_counts[side], _pips[side], _castle_bars[side]]:
			part.modulate.a = 1.0 if _marked in [side, -1] else 0.65
			part.queue_redraw()


func count_text(side: MachineState.Side) -> String:
	return _counts[side].text


## Phần độ bền đang vẽ của thành.
func castle_part(side: MachineState.Side) -> float:
	return _castle_parts[side]


func marked_side() -> int:
	return _marked


## Cờ treo từ mép trên màn hình, hình thành quách ở giữa.
func _draw_pennant() -> void:
	var color := Hud.SIDE_COLORS[_marked].darkened(0.35) if _marked >= 0 else Hud.BRONZE
	var top := -float(Hud.MARGIN)
	var shape := PackedVector2Array([Vector2(0, top), Vector2(PENNANT.x, top), PENNANT, Vector2(PENNANT.x * 0.5, PENNANT.y - 22), Vector2(0, PENNANT.y)])
	_pennant.draw_colored_polygon(shape, color)
	shape.append(shape[0])
	_pennant.draw_polyline(shape, Hud.GILT, 2.0, true)
	_draw_keep(_pennant, Vector2(PENNANT.x * 0.5 - 17, 12), 1.6, Hud.CREAM)


static func _draw_keep(on: CanvasItem, at: Vector2, unit: float, color: Color) -> void:
	for x: float in [0.0, 8.0, 16.0]:
		on.draw_rect(Rect2(at + Vector2(x, 0) * unit, Vector2(5, 6) * unit), color)
	on.draw_rect(Rect2(at + Vector2(0, 6) * unit, Vector2(21, 13) * unit), color)


## Hình tháp nhỏ rồi thanh độ bền của thành.
func _draw_castle(side: MachineState.Side) -> void:
	var bar := _castle_bars[side]
	var color := Hud.SIDE_COLORS[side]
	_draw_keep(bar, Vector2(0, 7), 0.9, color)
	var box := Rect2(Vector2(30, (ROW - CASTLE.y) * 0.5 + 1), CASTLE)
	bar.draw_rect(box.grow(2.0), Color(0.05, 0.045, 0.035, 0.8))
	bar.draw_rect(Rect2(box.position, Vector2(box.size.x * _castle_parts[side], box.size.y)), color)
	bar.draw_rect(box.grow(2.0), Color(Hud.GILT, 0.55), false, 1.0)


## Mỗi máy một hình thoi: còn đứng thì đặc, đã đổ thì rỗng.
func _draw_pips(side: MachineState.Side) -> void:
	var color := Hud.SIDE_COLORS[side]
	for i in _totals[side]:
		var at := Vector2(PIP + 1 + i * PIP_STEP, ROW * 0.5 + 1)
		if i < _standing[side]:
			Ornament.diamond(_pips[side], at, PIP, color, Color(0.05, 0.045, 0.035, 0.9), 2.0)
		else:
			Ornament.diamond(_pips[side], at, PIP - 1.0, Color(0, 0, 0, 0.4), Color(color, 0.7), 1.5)
