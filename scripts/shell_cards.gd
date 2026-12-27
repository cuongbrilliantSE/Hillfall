class_name ShellCards
extends HBoxContainer
## Dãy thẻ đạn của máy đang chọn; thẻ đang dùng nổi bật.

signal picked(kind: Shell.Kind)

const PICTURES: Dictionary[Shell.Kind, StringName] = {
	Shell.Kind.STONE_100: &"stone_100", Shell.Kind.STONE_40: &"stone_40", Shell.Kind.STONE_200: &"stone_200",
	Shell.Kind.LIGHT: &"sack", Shell.Kind.BOLT: &"bolt"}
## Chỗ cho bốn thẻ, để hàng nút không xê dịch khi đổi sang máy ít loại đạn hơn.
const WIDTH := 4 * 92.0 + 3 * 6.0

var locked := false:
	set(value):
		locked = value
		for card: Button in get_children():
			card.disabled = value

var _c: Tuning = preload("res://config/tuning.tres")
var _kinds: Array[Shell.Kind] = []


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	alignment = ALIGNMENT_CENTER
	custom_minimum_size.x = WIDTH
	add_theme_constant_override("separation", 6)


func show_machine(state: MachineState) -> void:
	if state.shells() != _kinds:
		_rebuild(state.shells())
	for i in _kinds.size():
		(get_child(i) as Button).theme_type_variation = &"Chosen" if _kinds[i] == state.aim.shell else &""


func labels() -> Array:
	return get_children().map(func(card: Button) -> String: return card.text)


func chosen() -> String:
	for card: Button in get_children():
		if card.theme_type_variation == &"Chosen":
			return card.text
	return ""


func _rebuild(kinds: Array[Shell.Kind]) -> void:
	_kinds = kinds
	for card in get_children():
		remove_child(card)
		card.queue_free()
	for kind in kinds:
		var card := DiamondButton.new(Shell.make(kind, _c).label, PICTURES[kind], 38.0, "", 92.0)
		card.disabled = locked
		card.pressed.connect(func() -> void: picked.emit(kind))
		add_child(card)
