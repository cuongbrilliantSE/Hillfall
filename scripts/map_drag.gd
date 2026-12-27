class_name MapDrag
extends RefCounted
## Một lần bấm hoặc kéo chuột trên bản đồ, theo dõi từ lúc bấm tới lúc thả.

## Kéo chuột trái: phần ngang vừa đi, điểm ảnh.
signal aimed(pixels: float)
## Kéo chuột phải.
signal orbited(relative: Vector2)
## Bấm rồi thả chuột trái tại chỗ.
signal clicked(at: Vector2)

## Chuột đi không quá mức này (điểm ảnh) là bấm chọn, quá thì là kéo.
const CLICK_PIXELS := 6.0

## Nút đang giữ, 0 là không giữ.
var _button := MOUSE_BUTTON_NONE
## Quãng chuột đã đi từ lúc bấm, và phần ngang chưa báo ra.
var _length := 0.0
var _pending := 0.0


func press(button: MouseButton) -> void:
	_button = button
	_length = 0.0
	_pending = 0.0


## Bỏ lần kéo đang dở; phải bấm lại mới kéo tiếp được.
func drop() -> void:
	press(MOUSE_BUTTON_NONE)


## Trả true nếu sự kiện thuộc về lần kéo này, giao diện không cần nhận nữa.
func handle(event: InputEvent) -> bool:
	if _button == MOUSE_BUTTON_NONE:
		return false
	if event is InputEventMouseMotion:
		if not event.button_mask & (1 << (_button - 1)):
			drop()
			return false
		if _button == MOUSE_BUTTON_RIGHT:
			orbited.emit(event.relative)
		else:
			_drag(event.relative)
		return true
	if event is InputEventMouseButton and event.button_index == _button and not event.pressed:
		var click := _button == MOUSE_BUTTON_LEFT and _length <= CLICK_PIXELS
		drop()
		if click:
			clicked.emit(event.position)
	return false


## Chưa quá ngưỡng bấm thì chưa báo, nhưng phần đã kéo được giữ lại.
func _drag(relative: Vector2) -> void:
	_length += relative.length()
	_pending += relative.x
	if _length > CLICK_PIXELS:
		aimed.emit(_pending)
		_pending = 0.0
