class_name SheetPanel
extends OrnatePanel
## Bảng mở giữa màn hình: tiêu đề, nút đóng, đường kẻ, rồi nội dung trong `body`.

## Người chơi bấm nút đóng.
signal closed

var body := VBoxContainer.new()
var close_button := Button.new()


func _init(title: String) -> void:
	set_anchors_preset(PRESET_CENTER)
	grow_horizontal = GROW_DIRECTION_BOTH
	grow_vertical = GROW_DIRECTION_BOTH
	visible = false
	add_theme_stylebox_override("panel", HudTheme.box(Hud.SHEET, 28))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	var name_label := Label.new()
	name_label.text = title
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	name_label.add_theme_font_override("font", HudTheme.BOLD)
	name_label.add_theme_font_size_override("font_size", 34)
	name_label.add_theme_color_override("font_color", Hud.PALE_GOLD)
	top.add_child(name_label)
	close_button.custom_minimum_size = Vector2(40, 40)
	close_button.size_flags_vertical = SIZE_SHRINK_CENTER
	close_button.focus_mode = FOCUS_NONE
	close_button.draw.connect(func() -> void: Ornament.icon(close_button, &"close", close_button.size * 0.5, 16.0, Hud.CREAM))
	close_button.pressed.connect(closed.emit)
	top.add_child(close_button)
	column.add_child(HSeparator.new())
	column.add_child(body)
