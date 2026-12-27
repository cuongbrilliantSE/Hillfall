extends RefCounted
## Chế độ tự chụp không để phím và chuột thật chen vào.


func _key(key: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	return event


## Phím đi vào từ hệ điều hành, khác với push_input của chính lệnh chụp.
func _real_press(key: Key) -> void:
	Input.parse_input_event(_key(key))
	Input.flush_buffered_events()


func test_capture_ignores_real_input(t: Checks) -> void:
	var main := await GameDriver.open()
	_real_press(KEY_2)
	t.ok(main.flow.state.selected.number == 2, "bình thường thì phím thật có tác dụng")
	Capture.ignore_real_input(main.get_window())
	_real_press(KEY_3)
	t.ok(main.flow.state.selected.number == 2, "đang chụp thì phím thật bị bỏ qua")
	main.get_viewport().push_input(_key(KEY_4))
	t.ok(main.flow.state.selected.number == 4, "phím của lệnh chụp vẫn có tác dụng")
	main.free()
