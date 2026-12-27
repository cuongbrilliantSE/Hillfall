class_name BallistaShape
extends MachineShape
## Nỏ lớn: đế thấp, máng dài nâng theo góc bắn, hai cánh cung dang ngang.

const PIVOT_HEIGHT := 2.4
## Hai đầu máng tính từ trục quay, dọc theo hướng bắn.
const RAIL_BACK := -2.8
const RAIL_FRONT := 3.2
## Gốc cánh cung trên máng.
const BOW_ALONG := 1.7
const ARM_LENGTH := 3.2
## Cánh cung ngả ra sau: lúc căng dây và lúc đã thả.
const DRAWN_DEG := 38.0
const LOOSE_DEG := 12.0
## Chỗ con trượt giữ dây trên máng.
const SLIDER_DRAWN := -2.0
const SLIDER_LOOSE := 1.0
const ROPE_RADIUS := 0.045
## Kéo dây xong ở mốc này của reload_progress(), rồi mới đặt mũi tên.
const WIND_TO := 0.8
const BOLT_FROM := 0.85

var rail: Node3D
var slider: Node3D

var _bolt: Node3D
## Hai cánh cung, bên trái trước, và dây nối hai đầu cánh qua con trượt.
var _arms: Array[Node3D] = []
var _string := RopeView.new()


func _init() -> void:
	base_along = 2.5
	base_across = 1.5
	mass_center = Vector3(0, 1.3, 0)
	pole_top = Vector3(-1.9, 7.5, -1.3)
	_add_model("ballista", {^"Frame": ^"Far", ^"Rail": ^"Rail/FarRail", ^"Rail/BowLeft": ^"Rail/BowLeft/FarBowLeft",
		^"Rail/BowRight": ^"Rail/BowRight/FarBowRight"})
	_add_road_wheels([1.7, -1.7], 1.65, 0.6)
	rail = get_node(^"Model/Rail")
	slider = rail.get_node(^"Slider")
	# Mũi tên nằm sẵn trên máng, đi cùng con trượt.
	_bolt = slider.get_node(^"Bolt")
	_arms = [rail.get_node(^"BowLeft"), rail.get_node(^"BowRight")]
	rail.add_child(_string)
	load_now()


func _show_loaded() -> void:
	_draw_bow(0.0)
	_bolt.visible = true


func _swing(_from: float, to: float, _seconds: float) -> void:
	_draw_bow(to * to)


func _let_go() -> void:
	_bolt.visible = false


func _wind(progress: float, _delta: float) -> void:
	_draw_bow(1.0 - smoothstep(0.0, WIND_TO, progress))
	_bolt.visible = progress >= BOLT_FROM


## 0 là dây căng hết, 1 là đã bật về trước.
func _draw_bow(loosed: float) -> void:
	slider.position.x = lerpf(SLIDER_DRAWN, SLIDER_LOOSE, loosed)
	var swept := deg_to_rad(lerpf(DRAWN_DEG, LOOSE_DEG, loosed))
	_arms[0].rotation.y = swept
	_arms[1].rotation.y = -swept
	var hold := Vector3(slider.position.x, _arm_tip(0).y + 0.2, 0)
	_string.show_ropes([PackedVector3Array([_arm_tip(0), hold, _arm_tip(1)])], ROPE_RADIUS)


func set_elevation(deg: float) -> void:
	rail.rotation.z = deg_to_rad(deg)


## Đế, hai đầu máng, tay quay tời, khung cung, hai đầu cánh cung và cột cờ.
func contact_points() -> PackedVector3Array:
	var points := PackedVector3Array([pole_top,
		rail.transform * Vector3(RAIL_BACK, 0.45, 0), rail.transform * Vector3(RAIL_BACK, -0.05, 0),
		rail.transform * Vector3(RAIL_FRONT, 0.45, 0), rail.transform * Vector3(RAIL_FRONT, -0.05, 0)])
	for i in 2:
		points.append(rail.transform * _arm_tip(i))
		points.append(rail.transform * Vector3(-2.98, -0.3, -0.75 if i == 0 else 0.75))
		points.append(rail.transform * Vector3(BOW_ALONG, 1.2, -1.2 if i == 0 else 1.2))
	for side: float in [-base_across, base_across]:
		for along: float in [-base_along, 0.0, base_along]:
			points.append(Vector3(along, 0, side))
	return points + wheel_rims()


## Đầu cánh cung theo tọa độ của máng.
func _arm_tip(i: int) -> Vector3:
	return _arms[i].transform * Vector3(0, 0, -ARM_LENGTH if i == 0 else ARM_LENGTH)
