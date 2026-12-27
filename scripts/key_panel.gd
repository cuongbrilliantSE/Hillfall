class_name KeyPanel
extends SheetPanel
## Bảng liệt kê mọi phím và thao tác chuột, bật tắt bằng H.

const KEYS := [
	["Bấm vào máy, 1–5, Tab", "chọn máy"],
	["Phím mũi tên", "kéo máy đi, trước khi bắn"],
	["Đạn tới: mũi tên / C", "né / dựng khiên, che thành; Tab đổi chỗ"],
	["Z / X", "đổi loại đạn"],
	["Q / E", "giảm, tăng lực"],
	["W / S", "nâng, hạ góc bắn"],
	["Kéo chuột, A / D", "xoay hướng bắn"],
	["R", "lấy lại thông số phát trước"],
	["K", "kê lại máy, tính là một lượt"],
	["Space", "bắn; đang bay thì xem nhanh"],
	["Enter", "sang lượt ngay, không đợi"],
	["Chuột phải", "xoay camera"],
	["Bánh xe", "phóng to, thu nhỏ"],
	["F2 / F4", "đấu với máy hay hai người / độ khó"],
	["F5", "chơi lại từ đầu"],
	["F3", "hiện số khung hình mỗi giây"],
	["H", "bật tắt bảng này"],
	["Esc", "đóng bảng đang mở; mở cài đặt"],
]


func _init() -> void:
	super("Phím và chuột")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 44)
	grid.add_theme_constant_override("v_separation", 3)
	body.add_child(grid)
	for row: Array in KEYS:
		for i in 2:
			var label := Label.new()
			label.text = row[i]
			label.add_theme_font_size_override("font_size", 21)
			label.add_theme_color_override("font_color", Hud.PALE_GOLD if i == 0 else Hud.CREAM)
			grid.add_child(label)
