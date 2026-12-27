class_name MachineLabels
extends Control
## Nhãn tên và thanh độ bền trên từng máy, cỡ không đổi trên màn hình. Không nhận chuột, để kéo
## từ trên nhãn vẫn xoay được hướng; bản đồ hỏi machine_at khi người chơi bấm chọn.

const INCOMING_RING := 22.0
const SIZE := Vector2(94, 40)
const FONT_SIZE := 21
const BAR := Rect2(8, 29, 78, 6)
## Khoảng trống từ mép dưới nhãn tới điểm được chỉ.
const GAP := 4.0
const BACK := Color(0.09, 0.075, 0.06, 0.82)
## Mũi nhọn dưới nhãn máy đang chọn, chỉ xuống máy.
const POINTER := Vector2(18, 11)

## Mỗi máy và mỗi thành một mục; thành thì "machine" là null: {"machine": MachineState, "name": String, "side": phe, "health": 0..1, "at": Vector3, "selected": bool,
## "shield": còn khiên không, "screens": thành còn mấy tấm màn chắn, "tag": chữ nhỏ dưới nhãn}.
var items: Array[Dictionary] = []
## Các ô ở mép trên; nhãn chạm vào thì né xuống dưới.
var avoid: Array[Control] = []

## Viên đạn đang bay tới người chơi, để khoanh lại cho dễ thấy; INF là không có.
var incoming := Vector3.INF

## Các nhãn đang vẽ, xa trước gần sau: {"item", "rect", "depth"}.
var _drawn: Array[Dictionary] = []


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func find_item(label: String) -> Dictionary:
	for item in items:
		if item.name == label:
			return item
	return {}


## Rỗng nếu nhãn không hiện.
func rect_of(label: String) -> Rect2:
	for drawn in _drawn:
		if drawn.item.name == label:
			return drawn.rect
	return Rect2()


## Máy của nhãn nằm trên cùng tại `point`, null nếu không có nhãn nào.
func machine_at(point: Vector2) -> MachineState:
	for i in range(_drawn.size() - 1, -1, -1):
		if _drawn[i].rect.has_point(point):
			return _drawn[i].item.machine
	return null


## Theo thứ tự vẽ: máy gần vẽ sau nên nằm trên.
func drawn_names() -> Array:
	return _drawn.map(func(drawn: Dictionary) -> String: return drawn.item.name)


## Chạy sau camera trong mỗi khung hình nên nhãn không bị trễ khi xoay.
func _process(_delta: float) -> void:
	_drawn.clear()
	var camera := get_viewport().get_camera_3d()
	for item in items:
		if camera == null or camera.is_position_behind(item.at):
			continue
		var rect := _place(camera.unproject_position(item.at))
		# Sát mặt phẳng camera thì tọa độ lớn vô hạn, vẽ ra sẽ lỗi.
		if rect.intersects(get_viewport_rect()):
			_drawn.append({"item": item, "rect": rect,
				"depth": camera.global_position.distance_squared_to(item.at)})
	_drawn.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.depth > b.depth)
	queue_redraw()


func _place(tip: Vector2) -> Rect2:
	var rect := Rect2(tip - Vector2(SIZE.x * 0.5, SIZE.y + GAP), SIZE)
	for panel in avoid:
		var box := panel.get_global_rect()
		if panel.is_visible_in_tree() and rect.intersects(box):
			rect.position.y = box.end.y + GAP
	return rect


func _draw() -> void:
	for drawn in _drawn:
		_draw_label(drawn.item, drawn.rect)
	var camera := get_viewport().get_camera_3d()
	if incoming != Vector3.INF and camera != null and not camera.is_position_behind(incoming):
		var spot := camera.unproject_position(incoming)
		if get_viewport_rect().has_point(spot):
			draw_arc(spot, INCOMING_RING, 0.0, TAU, 32, BACK, 8.0, true)
			draw_arc(spot, INCOMING_RING, 0.0, TAU, 32, ReachView.ALARM, 4.0, true)


func _draw_label(item: Dictionary, rect: Rect2) -> void:
	var color := Hud.SIDE_COLORS[item.side]
	var edge: Color = Hud.GOLD if item.selected else color
	draw_rect(rect, BACK)
	draw_rect(rect, Color(Hud.GOLD if item.selected else Hud.GILT, 1.0 if item.selected else 0.6), false, 2.5 if item.selected else 1.0)
	for x: float in [rect.position.x, rect.end.x]:
		Ornament.diamond(self, Vector2(x, rect.get_center().y), 5.0, edge)
	if item.selected:
		var foot := Vector2(rect.get_center().x, rect.end.y + 1.0)
		draw_colored_polygon(PackedVector2Array([foot - Vector2(POINTER.x * 0.5, 0),
			foot + Vector2(POINTER.x * 0.5, 0), foot + Vector2(0, POINTER.y)]), Hud.GOLD)
	var font := get_theme_default_font()
	draw_string(font, rect.position + Vector2(0, 23), item.name, HORIZONTAL_ALIGNMENT_CENTER,
		SIZE.x, FONT_SIZE, Hud.GOLD if item.selected else Hud.CREAM)
	var bar := Rect2(rect.position + BAR.position, BAR.size)
	draw_rect(bar, Color(1, 1, 1, 0.18))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * item.health, bar.size.y)), color)
	for i: int in item.get("screens", int(item.get("shield", false))):
		var corner := rect.position + Vector2(rect.size.x + 4.0 + i * 17.0, 2.0)
		draw_colored_polygon(PackedVector2Array([corner, corner + Vector2(14, 0), corner + Vector2(14, 9),
			corner + Vector2(7, 18), corner + Vector2(0, 9)]), edge)
	var tag: String = item.get("tag", "")
	if tag != "":
		draw_string_outline(font, rect.position + Vector2(0, SIZE.y + 17), tag, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, 17, 6, BACK)
		draw_string(font, rect.position + Vector2(0, SIZE.y + 17), tag, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, 17, Hud.GOLD)
