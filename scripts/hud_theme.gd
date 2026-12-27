class_name HudTheme
## Kiểu dáng chung của giao diện: chữ có chân màu ngà đổ bóng, khung nâu sẫm viền đồng mảnh.

const REGULAR := preload("res://assets/fonts/NotoSerif-Regular.ttf")
const BOLD := preload("res://assets/fonts/NotoSerif-Bold.ttf")
const BUTTON := Color("211b14")
const PRESSED := Color("4a3a25")


static func make() -> Theme:
	var theme := Theme.new()
	theme.default_font = REGULAR
	theme.default_font_size = 24
	theme.set_stylebox("panel", "PanelContainer", box(Hud.PANEL, 16))
	theme.set_color("font_color", "Label", Hud.CREAM)
	# Chữ đặt thẳng lên cảnh nên phải có bóng mới đọc được trên nền sáng.
	theme.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.85))
	theme.set_constant("shadow_offset_x", "Label", 1)
	theme.set_constant("shadow_offset_y", "Label", 2)
	theme.set_constant("shadow_outline_size", "Label", 5)
	var line := StyleBoxLine.new()
	line.color = Color(Hud.GILT, 0.35)
	theme.set_stylebox("separator", "HSeparator", line)
	theme.set_stylebox("normal", "Button", box(BUTTON, 8))
	theme.set_stylebox("hover", "Button", box(BUTTON.lightened(0.1), 8))
	theme.set_stylebox("pressed", "Button", box(PRESSED, 8))
	theme.set_stylebox("disabled", "Button", box(Color(BUTTON, 0.5), 8, Color(Hud.BRONZE, 0.4)))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		theme.set_color(state, "Button", Hud.CREAM)
	theme.set_color("font_disabled_color", "Button", Color("857b69"))
	# Mục đang chọn: viền vàng, giữ cả khi khóa.
	theme.set_type_variation("Chosen", "Button")
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		theme.set_stylebox(state, "Chosen", box(PRESSED, 8, Hud.GOLD))
	theme.set_color("font_color", "Chosen", Hud.GOLD)
	theme.set_color("font_hover_color", "Chosen", Hud.GOLD)
	# Nút làm việc chính của một bảng: xanh rêu.
	theme.set_type_variation("Action", "Button")
	theme.set_stylebox("normal", "Action", box(Hud.MOSS, 8, Hud.MOSS.lightened(0.3)))
	theme.set_stylebox("hover", "Action", box(Hud.MOSS.lightened(0.1), 8, Hud.MOSS.lightened(0.4)))
	theme.set_stylebox("pressed", "Action", box(Hud.MOSS.lightened(0.2), 8, Hud.GOLD))
	return theme


static func box(color: Color, padding := 12, border := Hud.BRONZE) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(1)
	style.set_content_margin_all(padding)
	return style


## Ô nhỏ ghi tên phím.
static func key_chip(on: CanvasItem, rect: Rect2, key: String, alpha := 1.0) -> void:
	on.draw_rect(rect, Color(0.05, 0.045, 0.035, 0.75 * alpha))
	on.draw_rect(rect, Color(Hud.GILT, 0.6 * alpha), false, 1.0)
	on.draw_string(REGULAR, rect.position + Vector2(0, 16), key, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 14, Color(Hud.MUTED, alpha))
