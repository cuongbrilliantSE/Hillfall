class_name Settings
extends RefCounted
## Cài đặt của người chơi, lưu dạng JSON. Mục nào thiếu hoặc hỏng thì về mặc định.

signal changed

const VOLUME := 0.8

var volume := VOLUME:
	set(value):
		_set_if_new(&"volume", clampf(value, 0.0, 1.0))
	get:
		return _values[&"volume"]
## Đồ họa mức Cao: có bóng, cây bụi, mây.
var high := true:
	set(value):
		_set_if_new(&"high", value)
	get:
		return _values[&"high"]
var fullscreen := false:
	set(value):
		_set_if_new(&"fullscreen", value)
	get:
		return _values[&"fullscreen"]

var _values: Dictionary[StringName, Variant] = {&"volume": VOLUME, &"high": true, &"fullscreen": false}


func _set_if_new(name: StringName, value: Variant) -> void:
	if _values[name] != value:
		_values[name] = value
		changed.emit()


static func load_from(path: String) -> Settings:
	var settings := Settings.new()
	var reader := JSON.new()
	if not FileAccess.file_exists(path) or reader.parse(FileAccess.get_file_as_string(path)) != OK or not reader.data is Dictionary:
		return settings
	var found: Dictionary = reader.data
	var loud: Variant = found.get("volume")
	if loud is float and loud >= 0.0 and loud <= 1.0:
		settings.volume = loud
	if found.get("high") is bool:
		settings.high = found.high
	if found.get("fullscreen") is bool:
		settings.fullscreen = found.fullscreen
	return settings


## Không ghi được thì chỉ cảnh báo: trận đấu vẫn chơi tiếp.
func save_to(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("Không lưu được cài đặt: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(_values, "\t"))
	file.close()
