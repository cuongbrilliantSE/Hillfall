class_name Hud
extends CanvasLayer
## Giao diện. Chỉ hiển thị và phát tín hiệu, không sửa trạng thái game.

signal fire_pressed
signal restore_pressed
signal level_pressed
signal end_turn_pressed
signal restart_pressed
signal shell_picked(kind: Shell.Kind)
## Vừa bấm một nút bất kỳ, để phát tiếng.
signal clicked
signal settings_closed
signal nudged(d_power: float, d_elevation: float, d_yaw: float)

## Ngắm; xem đạn bay và đất sụt; đã hành động, chờ kết thúc lượt; hết trận.
enum Mode { AIM, WATCH, DONE, OVER }

const PANEL := Color("171310eb")
## Nền các bảng mở ra, gần như đặc.
const SHEET := Color("171310f5")
const BRONZE := Color("8a7648")
const GILT := Color("c2a866")
const CREAM := Color("e8e0cc")
const MUTED := Color("b8ad95")
const RED := Color("6e1f17")
const GOLD := Color("f0c65a")
const PALE_GOLD := Color("e6cd8f")
const MOSS := Color("3f5a3a")
## Màu phe trên nền tối, sáng hơn màu cờ cho dễ đọc.
const SIDE_COLORS: Dictionary[MachineState.Side, Color] = {
	MachineState.Side.BLUE: Color("5b93ec"), MachineState.Side.RED: Color("e2574a")}
static var _step_boxes: Dictionary[String, StyleBoxFlat] = {
	"normal": HudTheme.box(HudTheme.BUTTON, 2), "hover": HudTheme.box(HudTheme.BUTTON.lightened(0.12), 2),
	"pressed": HudTheme.box(HudTheme.PRESSED, 2), "disabled": HudTheme.box(Color(HudTheme.BUTTON, 0.5), 2)}
const REPEAT_DELAY := 0.35
const REPEAT_EVERY := 0.05
const MARGIN := 28
## Câu báo nằm ngay trên các thanh ngắm, cách mép dưới chừng này, để không che đường ngắm.
const MESSAGE_BOTTOM := 266
## Nền tối dần ở mép trên và mép dưới, cho chữ dễ đọc.
const SHADES: Dictionary[Control.LayoutPreset, float] = {Control.PRESET_TOP_WIDE: 170.0, Control.PRESET_BOTTOM_WIDE: 330.0}
const NOTICE_SECONDS := 3.0
## Câu báo dài hơn mức này thì xuống dòng.
const MESSAGE_WIDTH := 940.0
const MESSAGE_FONT := 24

var _c: Tuning = preload("res://config/tuning.tres")
var _power_label := Label.new()
var _power_bar := PowerBar.new()
var _elevation_label := Label.new()
var _yaw_label := Label.new()
var _wind_label := Label.new()
var _wind_arrow := Control.new()
var _wind_panel: Control
var _round := Label.new()
var _match := MatchPanel.new()
var _labels := MachineLabels.new()
var _keys := KeyPanel.new()
var _cards := ShellCards.new()
var _title := Label.new()
var _message := Label.new()
var _message_panel: PanelContainer
## Câu chính; lời nhắc chỉ đè lên nó trong chốc lát.
var _lasting := ""
var _notice_left := 0.0
var _tilt := Label.new()
var _drive := Label.new()
var _tilt_panel: Control
var _hint := Label.new()
var _fps := Label.new()
var _elevation_bar := PowerBar.new(230.0)
var _yaw_bar := PowerBar.new(230.0)
var _power_panel: Control
var _elevation_panel: Control
var _yaw_panel: Control
var _restore: DiamondButton
var _level: DiamondButton
var _fire: DiamondButton
var _end_turn: DiamondButton
var _gear: DiamondButton
var _help: DiamondButton
var _again: DiamondButton
var _settings := SettingsPanel.new()
## Che cảnh và chặn chuột lúc bảng cài đặt mở.
var _curtain := ColorRect.new()
var _restart: Button
var _bottom: Control
var _alarm_panel: PanelContainer
var _alarm_text := Label.new()
var _lockable: Array[Button] = []
var _aim: AimState
var _mode := Mode.AIM
var _held := Vector3.ZERO
var _held_time := 0.0


func _init() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = HudTheme.make()
	add_child(root)
	for edge: Control.LayoutPreset in SHADES:
		_build_shade(root, edge, SHADES[edge])
	root.add_child(_labels)
	_match.position = Vector2(MARGIN, MARGIN)
	root.add_child(_match)
	_build_wind(root)
	_build_tools(root)
	_build_tilt(root)
	_build_alarm(root)
	_build_message(root)
	_build_bottom(root)
	_labels.avoid = [_match, _wind_panel, _tools_row(), _tilt_panel, _hint]
	_fps.position = Vector2(MARGIN, 150)
	_fps.visible = false
	root.add_child(_fps)
	_curtain.color = Color(0, 0, 0, 0.35)
	_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_curtain.visible = false
	root.add_child(_curtain)
	for sheet: SheetPanel in [_keys, _settings]:
		sheet.closed.connect(func() -> void:
			clicked.emit()
			close_sheet())
		root.add_child(sheet)
	_settings.settings = Settings.new()


static func wind_text(wind: Vector3) -> String:
	var text := "Gió %s m/s" % _decimal(Vector2(wind.x, wind.z).length())
	if absf(wind.y) >= 0.1:
		text += ", thổi %s %s" % ["lên" if wind.y > 0.0 else "xuống", _decimal(absf(wind.y))]
	return text


## Dương là ngửa ra sau và nghiêng phải; dưới MachineState.BALANCED_DEG coi như thăng bằng.
static func tilt_text(forward: float, side: float) -> String:
	var parts := PackedStringArray()
	if absf(forward) >= MachineState.BALANCED_DEG:
		parts.append("%s %s°" % ["ngửa" if forward > 0.0 else "chúi", _decimal(absf(forward))])
	if absf(side) >= MachineState.BALANCED_DEG:
		parts.append("nghiêng %s %s°" % ["phải" if side > 0.0 else "trái", _decimal(absf(side))])
	if parts.is_empty():
		return "Máy cân bằng"
	var text := ", ".join(parts)
	return text[0].to_upper() + text.substr(1)


## Số máy mỗi phe, phe đang đi và số vòng.
func show_match(state: MatchState) -> void:
	_match.show_match(state)
	# Hết lượt cuối thì số vòng đã nhảy quá giới hạn.
	_round.text = "Vòng %d/%d" % [mini(state.round_number, _c.round_limit), _c.round_limit]


## Thẻ đạn, thông số ngắm và độ nghiêng của máy đang chọn.
func show_machine(state: MachineState) -> void:
	_cards.show_machine(state)
	_show_aim(state.aim)
	_tilt.text = tilt_text(state.tilt_forward_deg(), state.tilt_side_deg())


## Quãng còn kéo máy đi được trong lượt này, mét.
## Số âm là lượt của đối thủ máy: không có gì để chỉ dẫn.
func show_drive(metres: float) -> void:
	if metres < 0.0:
		_drive.text = "Lượt của đối thủ"
		return
	_drive.text = "Phím mũi tên: đi được %d m" % roundi(metres) if metres >= 0.5 else "Hết quãng đi lượt này"


## Mỗi mục là một nhãn, xem MachineLabels.items.
func show_labels(items: Array[Dictionary]) -> void:
	_labels.items = items


## Máy có nhãn ở điểm này trên màn hình, null nếu không có nhãn nào.
func labelled_machine_at(point: Vector2) -> MachineState:
	return _labels.machine_at(point)


func _show_aim(aim: AimState) -> void:
	_aim = aim
	var range_of := aim.elevation_range()
	_elevation_bar.power = inverse_lerp(range_of.x, range_of.y, aim.elevation)
	_yaw_bar.power = inverse_lerp(-_c.yaw_limit, _c.yaw_limit, aim.yaw)
	_power_bar.power = aim.power
	_power_label.text = "%d%%" % roundi(aim.power * 100.0)
	_elevation_label.text = _decimal(aim.elevation) + "°"
	var side := ""
	if absf(aim.yaw) >= 0.05:
		side = " phải" if aim.yaw > 0.0 else " trái"
	_yaw_label.text = _decimal(absf(aim.yaw)) + "°" + side


## Mũi tên xoay theo camera: chỉ lên nghĩa là thổi ra xa người nhìn.
func show_wind(wind: Vector3, camera_yaw: float) -> void:
	_wind_label.text = wind_text(wind)
	_wind_arrow.rotation = Vector2(wind.x, wind.z).angle() - deg_to_rad(camera_yaw)
	_wind_arrow.visible = Vector2(wind.x, wind.z).length() >= 0.1


## Câu chính, ở lại tới khi có câu khác. Trống thì ẩn ô.
func show_message(text: String) -> void:
	_lasting = text
	_notice_left = 0.0
	_put_message(text)


## Lời nhắc ngắn; hết giờ thì câu chính trở lại.
func show_notice(text: String) -> void:
	_put_message(text)
	_notice_left = NOTICE_SECONDS


## Dòng chữ lớn báo thắng thua; trống thì ẩn.
func show_title(text: String) -> void:
	_title.text = text
	_title.visible = text != ""


func set_mode(mode: Mode) -> void:
	# Chỉnh ngắm cũng gọi lại hàm này; cùng chế độ thì nút đang giữ vẫn lặp tiếp.
	if mode != _mode:
		release_held()
	_mode = mode
	for button in _lockable:
		button.disabled = mode != Mode.AIM
	_cards.locked = mode != Mode.AIM
	# Lúc đạn bay, nút bắn dùng để xem nhanh.
	_fire.text = "XEM NHANH" if mode == Mode.WATCH else "BẮN"
	_fire.picture = &"skip" if mode == Mode.WATCH else &"fire"
	_fire.disabled = mode in [Mode.DONE, Mode.OVER]
	_end_turn.disabled = mode in [Mode.WATCH, Mode.OVER]
	_end_turn.theme_type_variation = &"Highlight" if mode == Mode.DONE else &""
	_restart.visible = mode == Mode.OVER


## Tới lượt đối thủ máy: không nút nào của người chơi dùng được.
func lock_for_computer() -> void:
	_fire.disabled = true
	_end_turn.disabled = true


## Dòng nhỏ dưới ô thăng bằng: đang chơi với ai.
func show_opponent(text: String) -> void:
	_hint.text = "%s · H: phím" % text


## Nút xem nhanh khóa lại khi bên bị bắn còn phản ứng được.
func set_skippable(can_skip: bool) -> void:
	if _mode == Mode.WATCH:
		_fire.disabled = not can_skip


## Báo động cho bên bị bắn: câu chỉ dẫn ở trên, viên đạn đang tới ở `at` được khoanh, và các ô ngắm ẩn đi cho
## khỏi che máy bị nhắm.
func show_alarm(text: String, at: Vector3) -> void:
	_alarm_text.text = text
	_labels.incoming = at
	_set_alarm(true)


func hide_alarm() -> void:
	_labels.incoming = Vector3.INF
	_set_alarm(false)


func _set_alarm(on: bool) -> void:
	_alarm_panel.visible = on
	_bottom.visible = not on
	_tilt_panel.visible = not on


## Thôi lặp nút đang giữ và thôi kéo thanh lực, tới lần bấm sau.
func release_held() -> void:
	_held = Vector3.ZERO
	for bar: PowerBar in [_power_bar, _elevation_bar, _yaw_bar]:
		bar.release()


func toggle_keys() -> void:
	_keys.visible = not _keys.visible and not settings_open()


func toggle_settings() -> void:
	_settings.visible = not _settings.visible
	_curtain.visible = _settings.visible
	_keys.visible = false
	release_held()
	if not _settings.visible:
		settings_closed.emit()


func settings_open() -> bool:
	return _settings.visible


## Đóng bảng đang mở. Trả false nếu không có bảng nào.
func close_sheet() -> bool:
	if settings_open():
		toggle_settings()
	elif _keys.visible:
		_keys.visible = false
	else:
		return false
	return true


func use_settings(settings: Settings) -> void:
	_settings.settings = settings


func toggle_fps() -> void:
	_fps.visible = not _fps.visible


func _process(delta: float) -> void:
	if _notice_left > 0.0:
		_notice_left -= delta
		if _notice_left <= 0.0:
			_put_message(_lasting)
	if _fps.visible:
		_fps.text = "%d khung hình/giây" % Engine.get_frames_per_second()
	if _held == Vector3.ZERO:
		return
	_held_time += delta
	while _held_time >= REPEAT_DELAY + REPEAT_EVERY:
		_held_time -= REPEAT_EVERY
		nudged.emit(_held.x, _held.y, _held.z)


func _put_message(text: String) -> void:
	_message.text = text
	_message_panel.visible = text != ""
	var width := _message.get_theme_default_font().get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, MESSAGE_FONT).x
	var wraps := width > MESSAGE_WIDTH
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wraps else TextServer.AUTOWRAP_OFF
	_message.custom_minimum_size.x = MESSAGE_WIDTH if wraps else 0.0


static func _decimal(value: float) -> String:
	return ("%.1f" % value).replace(".", ",")


static func _build_shade(root: Control, edge: Control.LayoutPreset, height: float) -> void:
	var colors := Gradient.new()
	colors.set_color(0, Color(0.03, 0.028, 0.02, 0.62))
	colors.set_color(1, Color(0.03, 0.028, 0.02, 0.0))
	var paint := GradientTexture2D.new()
	paint.gradient = colors
	paint.width = 4
	paint.height = 64
	paint.fill_to = Vector2(0, 1)
	var shade := TextureRect.new()
	shade.texture = paint
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(edge)
	if edge == Control.PRESET_BOTTOM_WIDE:
		shade.flip_v = true
		shade.offset_top = -height
	else:
		shade.offset_bottom = height
	root.add_child(shade)


## Hình thoi có mũi tên gió ở đúng giữa màn hình, chữ hai bên.
func _build_wind(root: Control) -> void:
	var row := HBoxContainer.new()
	_wind_panel = row
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 20)
	row.set_anchors_preset(Control.PRESET_CENTER_TOP)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.offset_top = MARGIN - 8
	root.add_child(row)
	var frame := Control.new()
	frame.custom_minimum_size = Vector2(84, 84)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.draw.connect(func() -> void:
		var at := frame.size * 0.5
		Ornament.diamond(frame, at, 41.0, DiamondButton.FILL, GILT, 2.0)
		Ornament.diamond(frame, at, 35.0, Color.TRANSPARENT, Color(GILT, 0.3))
		for way: float in [-1.0, 1.0]:
			Ornament.rule(frame, at + Vector2(48 * way, 22), at + Vector2(330 * way, 22), Color(GILT, 0.8)))
	_wind_arrow.position = Vector2(20, 20)
	_wind_arrow.size = Vector2(44, 44)
	_wind_arrow.pivot_offset = Vector2(22, 22)
	_wind_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wind_arrow.draw.connect(func() -> void:
		_wind_arrow.draw_line(Vector2(22, 38), Vector2(22, 14), CREAM, 4.0, true)
		_wind_arrow.draw_colored_polygon(PackedVector2Array(
			[Vector2(22, 3), Vector2(32, 19), Vector2(12, 19)]), CREAM))
	frame.add_child(_wind_arrow)
	_wind_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for part: Control in [_wind_label, frame, _round]:
		if part is Label:
			part.custom_minimum_size.x = 350
			part.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(part)


func _build_alarm(root: Control) -> void:
	# Bên trái, để viên đạn rơi xuống giữa màn hình không bị che.
	_alarm_panel = _panel(root, Control.PRESET_TOP_LEFT)
	_alarm_panel.grow_horizontal = Control.GROW_DIRECTION_END
	_alarm_panel.offset_left = MARGIN
	_alarm_panel.offset_top = MARGIN + 132
	_alarm_panel.visible = false
	var lines := VBoxContainer.new()
	_alarm_panel.add_child(lines)
	var title := Label.new()
	title.text = "ĐẠN TỚI!"
	title.add_theme_font_override("font", HudTheme.BOLD)
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", SIDE_COLORS[MachineState.Side.RED])
	for label: Label in [title, _alarm_text]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lines.add_child(label)


## Ba nút ở góc phải trên: cài đặt, phím, chơi lại.
func _build_tools(root: Control) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	row.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.offset_top = MARGIN - 10
	row.offset_right = -MARGIN
	root.add_child(row)
	_gear = _diamond("", &"gear", 26.0, "", 0.0, toggle_settings)
	_help = _diamond("", &"help", 26.0, "", 0.0, toggle_keys)
	_again = _diamond("", &"again", 26.0, "", 0.0, restart_pressed.emit)
	_gear.tooltip_text = "Cài đặt (Esc)"
	_help.tooltip_text = "Phím và chuột (H)"
	_again.tooltip_text = "Chơi lại từ đầu (F5)"
	for button: DiamondButton in [_gear, _help, _again]:
		row.add_child(button)


func _tools_row() -> Control:
	return _gear.get_parent()


func _build_tilt(root: Control) -> void:
	var lines := VBoxContainer.new()
	_tilt_panel = lines
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
	lines.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	lines.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	lines.offset_top = MARGIN + 54
	lines.offset_right = -MARGIN
	root.add_child(lines)
	_drive.add_theme_font_size_override("font_size", 20)
	_drive.add_theme_color_override("font_color", MUTED)
	for label: Label in [_tilt, _drive]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		lines.add_child(label)
	_hint.text = "H: phím"
	_hint.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.offset_top = MARGIN + 118
	_hint.offset_right = -MARGIN
	_hint.add_theme_font_size_override("font_size", 19)
	root.add_child(_hint)


## Câu báo, dòng thắng thua và nút chơi lại.
func _build_message(root: Control) -> void:
	_message_panel = _panel(root, Control.PRESET_CENTER_BOTTOM)
	_message_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_message_panel.offset_bottom = -MESSAGE_BOTTOM
	_message_panel.add_theme_stylebox_override("panel", HudTheme.box(PANEL, 11))
	var inside := _row(_message_panel, 24)
	var texts := VBoxContainer.new()
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inside.add_child(texts)
	_title.add_theme_font_override("font", HudTheme.BOLD)
	_title.add_theme_font_size_override("font_size", 50)
	_title.add_theme_color_override("font_color", PALE_GOLD)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.visible = false
	texts.add_child(_title)
	_message.add_theme_font_size_override("font_size", MESSAGE_FONT)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	texts.add_child(_message)
	_restart = _button("Chơi lại", func() -> void: restart_pressed.emit())
	_restart.theme_type_variation = &"Action"
	_restart.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Chỉ hiện khi hết trận, lúc các nút khác đang khóa.
	_lockable.erase(_restart)
	_restart.visible = false
	inside.add_child(_restart)
	_message_panel.visible = false


## Ba thanh ngắm, rồi hàng nút hình thoi.
func _build_bottom(root: Control) -> void:
	var rows := VBoxContainer.new()
	_bottom = rows
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 10)
	rows.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	rows.grow_vertical = Control.GROW_DIRECTION_BEGIN
	rows.offset_left = MARGIN
	rows.offset_right = -MARGIN
	rows.offset_bottom = 8 - MARGIN
	root.add_child(rows)
	for row: HBoxContainer in [_row(rows, 44), _row(rows, 10)]:
		row.alignment = BoxContainer.ALIGNMENT_CENTER
	_build_bars(rows.get_child(0))
	_build_buttons(rows.get_child(1))


func _build_bars(row: HBoxContainer) -> void:
	_elevation_bar.style = PowerBar.Style.PLAIN
	_yaw_bar.style = PowerBar.Style.CENTRED
	_power_bar.picked.connect(_on_power_picked)
	_elevation_bar.picked.connect(func(part: float) -> void:
		var range_of := _aim.elevation_range()
		_nudge_to(Vector3(0, snappedf(lerpf(range_of.x, range_of.y, part), 0.5) - _aim.elevation, 0)))
	_yaw_bar.picked.connect(func(part: float) -> void:
		_nudge_to(Vector3(0, 0, snappedf(lerpf(-_c.yaw_limit, _c.yaw_limit, part), 0.5) - _aim.yaw)))
	_power_panel = _gauge(row, "LỰC", _power_label, _power_bar, Vector3(0.01, 0, 0))
	_elevation_panel = _gauge(row, "GÓC", _elevation_label, _elevation_bar, Vector3(0, 0.5, 0))
	_yaw_panel = _gauge(row, "HƯỚNG", _yaw_label, _yaw_bar, Vector3(0, 0, 0.5))


func _build_buttons(row: HBoxContainer) -> void:
	_cards.picked.connect(func(kind: Shell.Kind) -> void:
		clicked.emit()
		shell_picked.emit(kind))
	_level = _diamond("Kê lại", &"level", 38.0, "K", 116.0, level_pressed.emit)
	_restore = _diamond("Phát trước", &"restore", 38.0, "R", 150.0, restore_pressed.emit)
	# Đủ rộng cho "XEM NHANH", để cả hàng không xê dịch khi đổi chữ.
	_fire = _diamond("BẮN", &"fire", 52.0, "Space", 200.0, fire_pressed.emit)
	_fire.fill = RED
	_end_turn = _diamond("KẾT THÚC LƯỢT", &"end", 44.0, "Enter", 236.0, end_turn_pressed.emit)
	_lockable.append_array([_level, _restore])
	for part: Control in [_chip("Z"), _cards, _chip("X"), _level, _restore, _fire, _end_turn]:
		part.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(part)


## Ô phím đổi đạn, ngang giữa các thẻ đạn.
func _chip(key: String) -> Control:
	var chip := Control.new()
	chip.custom_minimum_size = Vector2(24, 116)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.draw.connect(func() -> void: HudTheme.key_chip(chip, Rect2(1, 30, 22, 21), key))
	return chip


func _diamond(text: String, picture: StringName, radius: float, key: String, width: float, action: Callable) -> DiamondButton:
	var button := DiamondButton.new(text, picture, radius, key, width)
	button.pressed.connect(clicked.emit)
	button.pressed.connect(action)
	return button


func _nudge_to(step: Vector3) -> void:
	if _mode == Mode.AIM:
		nudged.emit(step.x, step.y, step.z)


func _on_power_picked(power: float) -> void:
	if _mode == Mode.AIM:
		nudged.emit(power - _power_bar.power, 0.0, 0.0)


func _stepper(text: String, step: Vector3) -> Button:
	var button := _button(text, Callable())
	button.custom_minimum_size = Vector2(32, 32)
	button.add_theme_font_size_override("font_size", 20)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, _step_boxes[state])
	button.button_down.connect(func() -> void:
		nudged.emit(step.x, step.y, step.z)
		_held = step
		_held_time = 0.0)
	button.button_up.connect(func() -> void: _held = Vector3.ZERO)
	return button


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	# Không nhận focus, nếu không Space vừa bấm nút vừa bắn.
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(clicked.emit)
	if action.is_valid():
		button.pressed.connect(action)
	_lockable.append(button)
	return button


## Tên và số ở trên, thanh kéo ở dưới, hai đầu có nút chỉnh từng nấc.
func _gauge(parent: Control, title: String, value: Label, bar: PowerBar, step: Vector3) -> Control:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	parent.add_child(column)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(heading)
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_END
	label.add_theme_font_size_override("font_size", 19)
	label.add_theme_color_override("font_color", MUTED)
	heading.add_child(label)
	heading.add_child(value)
	var row := _row(column, 14)
	row.add_child(_stepper("–", -step))
	row.add_child(bar)
	row.add_child(_stepper("+", step))
	return column


func _row(parent: Control, separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", separation)
	parent.add_child(row)
	return row


func _panel(parent: Control, preset: Control.LayoutPreset) -> PanelContainer:
	var panel := OrnatePanel.new()
	panel.set_anchors_preset(preset)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	parent.add_child(panel)
	return panel
