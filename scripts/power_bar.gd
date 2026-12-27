class_name PowerBar
extends Control
## Thanh kéo mảnh có chấm thoi: bấm hoặc kéo để đặt mức. Chỉ nhận kéo bắt đầu từ lần bấm của chính nó.

## Mức muốn đặt, 0 đến 1.
signal picked(power: float)

## Thanh lực đổi màu xanh, vàng, đỏ; thanh thường một màu; thanh hướng tô từ giữa ra.
enum Style { POWER, PLAIN, CENTRED }

const GREEN := Color("6f9a4c")
const YELLOW := Color("d9b43a")
const RED := Color("c04a34")
const TRACK := Color(0.05, 0.045, 0.035, 0.8)
const THICK := 9.0

var power := 0.0:
	set(value):
		power = value
		queue_redraw()
var style := Style.POWER

var _pressed := false


func _init(width := 300.0) -> void:
	custom_minimum_size = Vector2(width, 28)
	size_flags_vertical = SIZE_SHRINK_CENTER


## Thôi theo chuột tới lần bấm sau.
func release() -> void:
	_pressed = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_pressed = event.pressed
	elif not (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		return
	if _pressed:
		picked.emit(snappedf(clampf(event.position.x / size.x, 0.0, 1.0), 0.01))


func _draw() -> void:
	var middle := size.y * 0.5
	var at := size.x * power
	draw_rect(Rect2(-2, middle - THICK * 0.5 - 2, size.x + 4, THICK + 4), TRACK)
	match style:
		Style.POWER:
			# Mỗi nửa một dải màu, chỉ tô tới mức hiện tại.
			var half := size.x * 0.5
			_band(0.0, minf(at, half), GREEN, GREEN.lerp(YELLOW, minf(at / half, 1.0)))
			if at > half:
				_band(half, at, YELLOW, YELLOW.lerp(RED, (at - half) / half))
		Style.PLAIN:
			_band(0.0, at, Hud.GILT.darkened(0.3), Hud.GILT)
		Style.CENTRED:
			_band(minf(at, size.x * 0.5), maxf(at, size.x * 0.5), Hud.GILT, Hud.GILT)
	draw_rect(Rect2(-2, middle - THICK * 0.5 - 2, size.x + 4, THICK + 4), Color(Hud.GILT, 0.55), false, 1.0)
	for quarter: float in [0.25, 0.5, 0.75]:
		draw_line(Vector2(size.x * quarter, middle + THICK * 0.5 + 3), Vector2(size.x * quarter, middle + THICK * 0.5 + (9 if quarter == 0.5 else 6)), Color(Hud.GILT, 0.8), 1.0)
	Ornament.diamond(self, Vector2(at, middle), 11.0, Hud.CREAM, Color("1d1812"), 2.0)


func _band(from: float, to: float, first: Color, last: Color) -> void:
	if to - from < 0.5:
		return
	var top := size.y * 0.5 - THICK * 0.5
	draw_polygon(PackedVector2Array([Vector2(from, top), Vector2(to, top), Vector2(to, top + THICK), Vector2(from, top + THICK)]),
		PackedColorArray([first, last, last, first]))
