class_name DiamondButton
extends Button
## Nút hình thoi viền vàng: hình ở giữa, tên và phím tắt ở dưới. `text` là tên; chữ gốc của Button không hiện.

const LABEL_HEIGHT := 36.0
const FONT_SIZE := 21
const FILL := Color(0.075, 0.065, 0.05, 0.86)

var picture: StringName:
	set(value):
		picture = value
		queue_redraw()
## Trống thì không có ô phím.
var key := ""
## Màu nền lúc bình thường.
var fill := FILL

var _radius: float


func _init(label := "", picture_name := &"", radius := 38.0, key_name := "", width := 0.0) -> void:
	_radius = radius
	picture = picture_name
	key = key_name
	text = label
	clip_text = true
	focus_mode = FOCUS_NONE
	custom_minimum_size = Vector2(maxf(width, radius * 2.0), radius * 2.0 + (LABEL_HEIGHT if label != "" else 0.0) + 4.0)
	for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color", "font_hover_pressed_color"]:
		add_theme_color_override(state, Color.TRANSPARENT)


func _draw() -> void:
	var at := Vector2(size.x * 0.5, _radius + 2.0)
	var marked := theme_type_variation == &"Highlight"
	var chosen := theme_type_variation == &"Chosen"
	var inside := fill
	if marked:
		inside = Hud.MOSS
	elif chosen:
		inside = Color("4a3a25")
	if disabled and not chosen:
		inside = Color(inside.darkened(0.45), 0.7)
	elif is_pressed():
		inside = inside.lightened(0.22)
	elif is_hovered():
		inside = inside.lightened(0.12)
	var faint := 0.45 if disabled else 1.0
	var edge := Hud.GOLD if chosen or marked else Hud.GILT
	Ornament.diamond(self, at, _radius, inside, Color(edge, faint if not chosen else 1.0), 3.0 if chosen or marked else 2.0)
	Ornament.diamond(self, at, _radius - 6.0, Color.TRANSPARENT, Color(edge, 0.3 * faint))
	Ornament.icon(self, picture, at, _radius * 0.52, Color(Hud.CREAM, faint))
	if text == "":
		return
	var font := get_theme_default_font()
	var words := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var chip := 0.0
	if key != "":
		chip = maxf(font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 10.0, 20.0)
	var left := (size.x - words - (chip + 7.0 if chip > 0.0 else 0.0)) * 0.5
	var base := Vector2(left, _radius * 2.0 + 29.0)
	draw_string(font, base + Vector2(1, 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(0, 0, 0, 0.9 * faint))
	draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(Hud.GOLD if chosen or marked else Hud.CREAM, faint))
	if chip > 0.0:
		HudTheme.key_chip(self, Rect2(base + Vector2(words + 7.0, -17.0), Vector2(chip, 21.0)), key, faint)
