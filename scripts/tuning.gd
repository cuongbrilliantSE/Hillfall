class_name Tuning
extends Resource
## Mọi hằng số chỉnh được. Đơn vị mét, kg, giây, độ.

@export_group("Môi trường")
@export var gravity := 9.81
@export var air_density := 1.2
@export var wind_max := 12.0
@export var wind_vertical_max := 2.0

@export_group("Đá")
@export var stone_mass := 100.0
@export var stone_density := 2600.0
@export var stone_cd := 0.47
@export var stone_damage := 100.0
@export var stone_small_mass := 40.0
@export var stone_big_mass := 200.0

@export_group("Đạn nhẹ")
@export var light_mass := 10.0
@export var light_density := 500.0
@export var light_cd := 0.47
@export var light_damage := 50.0

@export_group("Mũi tên")
@export var bolt_mass := 4.0
@export var bolt_cd := 0.4
## Tiết diện cản gió, m².
@export var bolt_area := 0.004
@export var bolt_damage := 50.0

@export_group("Trebuchet")
@export var counterweight_min := 2500.0
@export var counterweight_max := 10000.0
@export var counterweight_drop := 8.0
@export var arm_efficiency := 0.8
@export var arm_inertia_mass := 150.0
@export var release_height := 10.0
@export var elevation_min := 30.0
@export var elevation_max := 70.0
@export var yaw_limit := 60.0
## Hộp va đạn, mét: dọc theo hướng bắn, cao, ngang.
@export var trebuchet_box := Vector3(8.0, 7.0, 3.8)

@export_group("Ballista")
@export var ballista_speed_min := 40.0
@export var ballista_speed_max := 65.0
@export var ballista_elevation_min := -5.0
@export var ballista_elevation_max := 30.0
@export var ballista_release_height := 3.0
## Phản lực so với trebuchet ở lực tối đa.
@export var ballista_recoil := 0.1
## Hộp va đạn, mét: dọc theo hướng bắn, cao, ngang.
@export var ballista_box := Vector3(5.0, 3.0, 3.0)

@export_group("Độ bền")
@export var health_max := 100.0
## Đất đá văng trừ tối đa, ngay tâm hố.
@export var splash_max := 50.0

@export_group("Mô phỏng")
@export var time_step := 1.0 / 120.0
@export var max_flight_time := 60.0

@export_group("Hố")
@export var crater_radius_ref := 5.5
@export var crater_energy_ref := 190000.0
@export var crater_radius_min := 2.0
@export var crater_depth_ratio := 0.4
@export var crater_rim := 1.6
@export var crater_loose := 1.6

@export_group("Đất")
@export var soil_depth := 12.0
@export var angle_grass := 50.0
@export var angle_loose := 38.0
@export var loose_spread := 0.92

@export_group("Lún và rung")
@export var machine_mass := 8000.0
@export var footprint_area := 8.0
@export var stiffness_grass := 250000.0
@export var stiffness_loose := 100000.0
@export var stiffness_rock := 5000000.0
@export var repeat_sink := 0.3
@export var shake_radius := 6.0
@export var shake_amount := 0.1

@export_group("Đổ máy")
@export var topple_deg := 13.0
@export var level_max_deg := 12.0

@export_group("Di chuyển")
## Quãng đi mỗi lượt trên cỏ phẳng, và khi máy đã gãy bánh.
@export var drive_metres := 25.0
@export var drive_metres_hurt := 10.0
## Còn dưới mức này thì gãy bánh.
@export var hurt_health := 40.0
@export var drive_speed := 3.5
## Lên dốc, đất tơi, rừng tốn gấp chừng này; đường mòn thì đỡ tốn.
@export var drive_hard := 2.0
@export var drive_trail := 0.7
@export var machine_gap := 10.0

@export_group("Né và khiên")
## Kíp vào vị trí mất mấy giây rồi kéo né với tốc độ này, xa nhất chừng này mét, xong thì mệt mấy vòng.
@export var dodge_ready := 1.5
@export var dodge_speed := 0.8
@export var dodge_metres := 5.0
@export var tired_rounds := 2
## Dựng khiên mất mấy giây; trúng trực tiếp chỉ còn chừng này phần.
@export var shield_ready := 2.0
@export var shield_share := 0.5
## Máy cách chỗ đạn rơi trong tầm này thì được báo động.
@export var alarm_radius := 18.0

@export_group("Trận đấu")
## Từ vòng này không ai né được nữa, và đá phá thành mạnh gấp chừng này.
@export var showdown_round := 12
@export var showdown_castle := 1.5
@export var round_limit := 20
## Độ bền của thành, và mỗi phát trúng trừ bao nhiêu.
@export var castle_health := 300.0
@export var stone_castle_damage := 10.0
@export var stone_big_castle_damage := 100.0
## Màn chắn che thành: mỗi trận chừng này tấm, thành chỉ còn chịu chừng này phần.
@export var castle_screens := 2
@export var castle_screen_share := 0.5
## Đá rơi cách giữa thành trong tầm này thì phe có thành được báo động.
@export var castle_alarm_radius := 24.0
@export var smoke_radius := 15.0
