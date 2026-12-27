class_name SettingsPanel
extends SheetPanel
## Bảng cài đặt: âm lượng, chất lượng hình, toàn màn hình. Đổi gì có tác dụng ngay.

var settings: Settings:
	set(value):
		if settings != null:
			settings.changed.disconnect(_show)
		settings = value
		settings.changed.connect(_show)
		_show()

var volume_bar := PowerBar.new()
var high_button: Button
var low_button: Button
var full_button: Button
var window_button: Button

var _volume_text := Label.new()
var _grid := GridContainer.new()


func _init() -> void:
	super("Cài đặt")
	custom_minimum_size.x = 640
	body.add_theme_constant_override("separation", 20)
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 40)
	_grid.add_theme_constant_override("v_separation", 20)
	body.add_child(_grid)
	volume_bar.style = PowerBar.Style.PLAIN
	volume_bar.picked.connect(func(part: float) -> void: settings.volume = part)
	_volume_text.custom_minimum_size.x = 70
	_volume_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_line("Âm lượng", [volume_bar, _volume_text])
	high_button = _choice("Cao", func() -> void: settings.high = true)
	low_button = _choice("Thấp", func() -> void: settings.high = false)
	_line("Chất lượng hình", [high_button, low_button])
	full_button = _choice("Bật", func() -> void: settings.fullscreen = true)
	window_button = _choice("Tắt", func() -> void: settings.fullscreen = false)
	_line("Toàn màn hình", [full_button, window_button])
	var note := Label.new()
	note.text = "Hình bị giật thì chọn mức Thấp. Trận đấu dừng lại trong lúc bảng này mở."
	note.add_theme_font_size_override("font_size", 19)
	note.add_theme_color_override("font_color", Hud.MUTED)
	body.add_child(note)
	body.add_child(HSeparator.new())
	var done := Button.new()
	done.text = "Xong"
	done.theme_type_variation = &"Action"
	done.focus_mode = FOCUS_NONE
	done.custom_minimum_size.x = 180
	done.size_flags_horizontal = SIZE_SHRINK_END
	done.pressed.connect(closed.emit)
	body.add_child(done)


func _line(title: String, parts: Array[Control]) -> void:
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	_grid.add_child(label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for part in parts:
		row.add_child(part)
	_grid.add_child(row)


func _choice(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = FOCUS_NONE
	button.custom_minimum_size.x = 120
	button.pressed.connect(action)
	return button


func _show() -> void:
	volume_bar.power = settings.volume
	_volume_text.text = "%d%%" % roundi(settings.volume * 100.0)
	for row: Array in [[high_button, settings.high], [low_button, not settings.high], [full_button, settings.fullscreen], [window_button, not settings.fullscreen]]:
		(row[0] as Button).theme_type_variation = &"Chosen" if row[1] else &""
