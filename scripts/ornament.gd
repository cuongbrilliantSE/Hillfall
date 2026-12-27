class_name Ornament
## Nét trang trí chung: hình thoi, đường kẻ mờ dần, và các hình vẽ nhỏ trên nút. Vẽ bằng mã nên cỡ nào cũng nét.

const STONE := Color("a39d90")
const SACK := Color("d8cbaa")
const WOOD := Color("9a7b52")


static func diamond(on: CanvasItem, at: Vector2, radius: float, fill: Color, edge := Color.TRANSPARENT, width := 1.5) -> void:
	var points := PackedVector2Array([at + Vector2(0, -radius), at + Vector2(radius, 0), at + Vector2(0, radius), at + Vector2(-radius, 0)])
	if fill.a > 0.0:
		on.draw_colored_polygon(points, fill)
	if edge.a > 0.0:
		points.append(points[0])
		on.draw_polyline(points, edge, width, true)


## Đường kẻ ngang mờ dần từ `from` tới `to`.
static func rule(on: CanvasItem, from: Vector2, to: Vector2, color: Color) -> void:
	on.draw_polyline_colors(PackedVector2Array([from, to]), PackedColorArray([color, Color(color, 0.0)]), 1.5, true)


## Bốn chấm thoi ở góc khung.
static func corners(on: CanvasItem, box: Rect2) -> void:
	for x: float in [box.position.x, box.end.x]:
		for y: float in [box.position.y, box.end.y]:
			diamond(on, Vector2(x, y), 5.0, Hud.GILT)


static func icon(on: CanvasItem, name: StringName, at: Vector2, size: float, color: Color) -> void:
	match name:
		&"stone_40":
			_stone(on, at, size * 0.42, color.a)
		&"stone_100":
			_stone(on, at, size * 0.66, color.a)
		&"stone_200":
			_stone(on, at, size * 0.92, color.a)
		&"sack":
			_sack(on, at, size * 0.6, color)
		&"bolt":
			_bolt(on, at, size * 0.9, color)
		&"level":
			_level(on, at, size * 0.8, color)
		&"restore":
			_turned_arrow(on, at, size * 0.55, color, false)
		&"again":
			_turned_arrow(on, at, size * 0.55, color, true)
		&"fire":
			_thrower(on, at, size * 0.8, color)
		&"skip":
			for x: float in [-0.5, 0.15]:
				on.draw_polyline(PackedVector2Array([at + Vector2(x, -0.45) * size, at + Vector2(x + 0.4, 0) * size, at + Vector2(x, 0.45) * size]), color, 4.0, true)
		&"end":
			_hourglass(on, at, size * 0.62, color)
		&"gear":
			_gear(on, at, size * 0.62, color)
		&"help":
			on.draw_string(HudTheme.BOLD, at + Vector2(-size, size * 0.52), "?", HORIZONTAL_ALIGNMENT_CENTER, size * 2.0, roundi(size * 1.5), color)
		&"close":
			for way: float in [-1.0, 1.0]:
				on.draw_line(at + Vector2(-0.4, -0.4 * way) * size, at + Vector2(0.4, 0.4 * way) * size, color, 2.5, true)


## Hòn đá đẽo mặt, sáng từ trên bên trái.
static func _stone(on: CanvasItem, at: Vector2, radius: float, alpha: float) -> void:
	var count := 9
	var top := at + Vector2(-0.22, -0.26) * radius
	var rim := PackedVector2Array()
	for i in count:
		rim.append(at + Vector2.from_angle(TAU * i / count + 0.2) * radius * (0.9 + 0.1 * sin(i * 2.7)))
	for i in count:
		var next := rim[(i + 1) % count]
		var way := ((rim[i] + next) * 0.5 - at).normalized()
		var light := clampf(way.dot(Vector2(-0.6, -0.8)) * 0.5 + 0.5, 0.0, 1.0)
		on.draw_colored_polygon(PackedVector2Array([top, rim[i], next]), Color(STONE.darkened(0.62 - 0.62 * light), alpha))


## Bao vải túm đầu, có khói bốc lên.
static func _sack(on: CanvasItem, at: Vector2, r: float, color: Color) -> void:
	var cloth := Color(SACK, color.a)
	on.draw_circle(at + Vector2(0, 0.25) * r, r * 0.72, cloth.darkened(0.25), true, -1.0, true)
	on.draw_circle(at + Vector2(-0.12, 0.16) * r, r * 0.56, cloth, true, -1.0, true)
	on.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.4, -0.75) * r, at + Vector2(0.4, -0.75) * r, at + Vector2(0.16, -0.36) * r, at + Vector2(-0.16, -0.36) * r]), cloth)
	on.draw_line(at + Vector2(-0.24, -0.4) * r, at + Vector2(0.24, -0.4) * r, Color(WOOD.darkened(0.4), color.a), 3.0, true)
	for x: float in [-0.35, 0.3]:
		on.draw_arc(at + Vector2(x, -1.2) * r, r * 0.24, PI * 0.5, PI * 1.6, 8, Color(color, color.a * 0.6), 2.0, true)


static func _bolt(on: CanvasItem, at: Vector2, r: float, color: Color) -> void:
	var way := Vector2(0.72, -0.69)
	var side := way.orthogonal()
	on.draw_line(at - way * r * 0.8, at + way * r * 0.5, Color(WOOD, color.a), 4.0, true)
	on.draw_colored_polygon(PackedVector2Array([at + way * r, at + way * r * 0.42 + side * r * 0.2, at + way * r * 0.42 - side * r * 0.2]), Color(STONE, color.a))
	for step: float in [0.55, 0.7, 0.85]:
		for sign_of: float in [-1.0, 1.0]:
			on.draw_line(at - way * r * step, at - way * r * (step + 0.18) + side * sign_of * r * 0.22, color, 2.0, true)


## Thước chữ A với quả dọi.
static func _level(on: CanvasItem, at: Vector2, r: float, color: Color) -> void:
	var top := at + Vector2(0, -0.7) * r
	for x: float in [-0.75, 0.75]:
		on.draw_line(top, at + Vector2(x, 0.7) * r, color, 3.0, true)
	on.draw_line(at + Vector2(-0.42, 0.2) * r, at + Vector2(0.42, 0.2) * r, color, 3.0, true)
	on.draw_line(top, at + Vector2(0, 0.45) * r, color, 1.5, true)
	diamond(on, at + Vector2(0, 0.55) * r, r * 0.15, color)


## Mũi tên vòng: `onward` thì quay xuôi chiều đồng hồ, không thì quay ngược.
static func _turned_arrow(on: CanvasItem, at: Vector2, r: float, color: Color, onward: bool) -> void:
	var way := 1.0 if onward else -1.0
	var points := PackedVector2Array()
	for i in 21:
		points.append(at + Vector2(way, 1) * Vector2.from_angle(lerpf(-0.35 * PI + TAU * 0.86, -0.35 * PI, 1.0 - i / 20.0)) * r)
	on.draw_polyline(points, color, 3.0, true)
	var tip := points[-1]
	var ahead := (points[-1] - points[-2]).normalized()
	var side := ahead.orthogonal()
	on.draw_colored_polygon(PackedVector2Array([tip + ahead * r * 0.5, tip + side * r * 0.4, tip - side * r * 0.4]), color)


## Máy ném đá: khung chữ A, tay đòn và viên đá vừa rời túi.
static func _thrower(on: CanvasItem, at: Vector2, r: float, color: Color) -> void:
	var pivot := at + Vector2(-0.1, -0.15) * r
	for x: float in [-0.6, 0.4]:
		on.draw_line(pivot, at + Vector2(x, 0.8) * r, color, 4.0, true)
	on.draw_line(at + Vector2(-0.85, 0.8) * r, at + Vector2(0.65, 0.8) * r, color, 4.0, true)
	on.draw_line(at + Vector2(-0.55, 0.22) * r, at + Vector2(0.5, -0.65) * r, color, 4.0, true)
	on.draw_rect(Rect2(at + Vector2(-0.78, 0.12) * r, Vector2(0.36, 0.36) * r), color)
	_stone(on, at + Vector2(0.8, -0.72) * r, r * 0.22, color.a)


static func _hourglass(on: CanvasItem, at: Vector2, r: float, color: Color) -> void:
	for way: float in [-1.0, 1.0]:
		on.draw_line(at + Vector2(-0.75, way) * r, at + Vector2(0.75, way) * r, color, 3.5, true)
		on.draw_polyline(PackedVector2Array([at + Vector2(-0.55, way) * r, at + Vector2(0, 0), at + Vector2(0.55, way) * r]), color, 2.5, true)
	on.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.42, 0.9) * r, at + Vector2(0, 0.35) * r, at + Vector2(0.42, 0.9) * r]), color)
	on.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.28, -0.5) * r, at + Vector2(0.28, -0.5) * r, at + Vector2(0, -0.08) * r]), color)


static func _gear(on: CanvasItem, at: Vector2, r: float, color: Color) -> void:
	on.draw_arc(at, r * 0.62, 0, TAU, 32, color, r * 0.3, true)
	for i in 8:
		var way := Vector2.from_angle(TAU * i / 8.0)
		on.draw_line(at + way * r * 0.7, at + way * r * 1.05, color, r * 0.32, true)
