class_name Capture
extends Node
## Chế độ tự chụp (`-- --capture=thư_mục`): bấm phím thật, đánh vài lượt trên bản đồ trận đấu,
## lưu ảnh, đo thời gian khung hình rồi thoát.

## Số gốc của trận, để lần chụp nào gió cũng như nhau.
const SEED := 7
## Giờ chót để dừng.
const LIMIT_MS := 55000

const BLUE := MachineState.Side.BLUE
const RED := MachineState.Side.RED

var _folder: String
var _flow: MatchFlow
## Ảnh đã chụp theo tên, ghi ra đĩa một lượt khi dừng: ghi mỗi ảnh mất gần một giây, vừa tốn giờ vừa làm khựng
## máy ngay trước đoạn đo.
var _views: Dictionary[String, Image] = {}


## Trống nếu không chạy ở chế độ này.
static func folder_from_command_line() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			return arg.trim_prefix("--capture=")
	return ""


## `--low` thì đo ở mức đồ họa Thấp.
static func low_quality() -> bool:
	return "--low" in OS.get_cmdline_user_args()


func _init(folder: String, flow: MatchFlow) -> void:
	_folder = folder
	_flow = flow


## Phím và chuột thật không tới được trò chơi; phím của lệnh chụp đi thẳng vào viewport nên vẫn chạy.
static func ignore_real_input(window: Window) -> void:
	window.unfocusable = true
	DisplayServer.window_set_input_event_callback(func(_event: InputEvent) -> void: pass, window.get_window_id())


func _ready() -> void:
	ignore_real_input(get_window())
	_quit_after(LIMIT_MS)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("vsync=%d max_fps=%d cửa_sổ=%s gpu=%s" % [DisplayServer.window_get_vsync_mode(),
		Engine.max_fps, DisplayServer.window_get_size(), RenderingServer.get_video_adapter_name()])
	await _wait(1.0)
	await _save_view("1-luot-xanh")
	_press(KEY_H)
	await _wait(0.2)
	await _save_view("2-bang-phim")
	_press(KEY_H)

	# Xanh 2 ném đá 100 trúng Đỏ 4.
	_press(KEY_2)
	await _wait(1.0)
	_aim_at(_flow.machine(RED, 4).xz)
	await _wait(0.3)
	await _save_view("3-ngam")
	await _measure_frames("ngắm", 3.0)
	# Không ai né, để cảnh đo lần nào cũng như nhau.
	for machine in _flow.state.machines:
		machine.tired_until = 99
		machine.shield_left = false
	_press(KEY_SPACE)
	# Không bỏ qua đường bay: bỏ qua sẽ dồn việc vào khung chạm, đo sai.
	await _capture_flight("4-da-bay")
	await _measure_settling("đá 100")
	await _wait(1.0)
	await _save_view("5-trung")

	# Đỏ 2 thả khói cạnh Xanh 4.
	_press(KEY_ENTER)
	await _wait(1.2)
	await _save_view("6-luot-do")
	_press(KEY_2)
	for i in 2: _press(KEY_X)
	await _wait(1.0)
	_aim_at(_flow.machine(BLUE, 4).xz)
	_press(KEY_SPACE)
	_press(KEY_SPACE)
	await _wait(1.8)
	await _save_view("7-khoi")
	await _wait_until_rest()

	# Xanh 5 bắn mũi tên, khói của Đỏ vẫn còn.
	_press(KEY_ENTER)
	await _wait(1.2)
	await _save_view("8-xanh-trong-khoi")
	await _measure_frames("ngắm, có khói", 3.0)
	_press(KEY_5)
	await _wait(1.0)
	_aim_at(_flow.machine(RED, 5).xz)
	await _save_view("9-ballista")
	_press(KEY_SPACE)
	await _capture_flight("10-mui-ten")
	await _wait_until_rest()

	# Hai phát vào sườn đồi trước mặt máy địch, bấm xem nhanh đoạn bay, để đo đất sụt.
	await _shoot_slope(KEY_3, _flow.machine(BLUE, 3), 1)
	await _shoot_slope(KEY_1, _flow.machine(RED, 3), -1)

	# Loại sẵn bốn máy Xanh, để phát này của Đỏ kết thúc trận.
	_press(KEY_ENTER)
	for machine in _flow.state.machines:
		if machine.side == BLUE and machine.number != 5:
			machine.take_damage(machine.health)
	_press(KEY_1)
	await _wait(1.0)
	_aim_at(_flow.machine(BLUE, 5).xz)
	_press(KEY_SPACE)
	_press(KEY_SPACE)
	await _wait_until_rest()
	await _wait(1.0)
	await _save_view("11-thang")
	_write_views()
	get_tree().quit()


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	get_viewport().push_input(event)


## Lượt mới: máy ở phím `key` bắn vào chỗ cách `target` 8 m về phía `ahead` theo trục x.
func _shoot_slope(key: Key, target: MachineState, ahead: int) -> void:
	_press(KEY_ENTER)
	await _wait(0.8)
	_press(key)
	await _wait(0.2)
	_aim_at(target.xz + Vector2(8.0 * ahead, 0))
	_press(KEY_SPACE)
	_press(KEY_SPACE)
	await _measure_settling("sườn đồi")


## Quay máy đang chọn về `target` rồi dò lực, hướng, lực cho phát rơi gần nó nhất, có tính gió.
func _aim_at(target: Vector2) -> void:
	# Dò trên một bản riêng để màn hình không vẽ lại từng lần thử.
	var shooter := _flow.state.selected
	var aim := shooter.aim
	var trial := AimState.new(Tuning.new(), shooter.kind)
	trial.shell = aim.shell
	var bearing := rad_to_deg((target - shooter.xz).angle())
	trial.nudge(0, 0, wrapf(bearing - shooter.facing, -180.0, 180.0))
	shooter.aim = trial
	_search(trial, target, Vector2(0.02, 0), 50)
	_search(trial, target, Vector2(0, 0.25), 40)
	_search(trial, target, Vector2(0.005, 0), 8)
	shooter.aim = aim
	aim.nudge(trial.power - aim.power, trial.elevation - aim.elevation, trial.yaw - aim.yaw)


## Thử mọi mức (lực, hướng) cách mức hiện tại tối đa `count` bước, giữ mức rơi gần nhất.
func _search(trial: AimState, at: Vector2, step: Vector2, count: int) -> void:
	var start := Vector2(trial.power, trial.yaw)
	var best := start
	var closest := INF
	for i in range(-count, count + 1):
		var wanted := start + step * i
		if wanted.x < 0.0 or wanted.x > 1.0:
			continue
		trial.nudge(wanted.x - trial.power, 0, wanted.y - trial.yaw)
		var end := _flow.director.predict(_flow.state.selected, _flow.state.wind.current).end_position
		var miss := Vector2(end.x, end.z).distance_to(at)
		if miss < closest:
			closest = miss
			best = wanted
	trial.nudge(best.x - trial.power, 0, best.y - trial.yaw)


## Đo thời gian khung hình tới giữa đường bay rồi chụp.
func _capture_flight(view: String) -> void:
	while _flow.director.phase != ShotDirector.Phase.FLYING:
		await get_tree().process_frame
	await _measure_frames(view, _flow.director.last_flight.time * 0.45)
	await _save_view(view)


func _measure_frames(label: String, seconds: float) -> void:
	var started := Time.get_ticks_usec()
	var before := started
	var frames := 0
	var slowest := 0.0
	while before - started < seconds * 1000000.0:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		slowest = maxf(slowest, (now - before) / 1000.0)
		before = now
		frames += 1
	print("%s: tb=%.2f ms, chậm nhất=%.2f ms, khung=%d" % [label, (before - started) / 1000.0 / frames, slowest, frames])


## Đợi đạn chạm, đo từng khung hình từ khung chạm tới khi đất yên. Không lưu ảnh trong lúc đo.
func _measure_settling(label: String) -> void:
	var frames := PackedFloat64Array()
	var before := Time.get_ticks_usec()
	while _flow.director.phase < ShotDirector.Phase.LANDED:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		if _flow.director.phase >= ShotDirector.Phase.SETTLING:
			frames.append((now - before) / 1000.0)
		before = now
	print("%s: %s" % [label, _flow.director.last_report.text()])
	if frames.is_empty():
		push_warning("%s: đạn không rơi trên bản đồ, không có gì để đo" % label)
		return
	var total := 0.0
	var slowest := 0
	var rest := 0.0
	for i in frames.size():
		total += frames[i]
		if frames[i] > frames[slowest]:
			slowest = i
		if i > 0:
			rest = maxf(rest, frames[i])
	print("%s, đất sụt: tb=%.2f ms, chậm nhất=%.2f ms (khung %d/%d), khung chạm=%.2f ms, chậm nhất sau khung chạm=%.2f ms, yên sau %.2f s" % [
		label, total / frames.size(), frames[slowest], slowest + 1, frames.size(), frames[0], rest,
		total / 1000.0])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _wait_until_rest() -> void:
	while not _flow.at_rest():
		await get_tree().process_frame
	print(_flow.director.last_report.text())


## Chốt chặn theo đồng hồ thật, để lệnh chụp luôn tự dừng.
func _quit_after(limit_ms: int) -> void:
	var until := Time.get_ticks_msec() + limit_ms
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
	push_warning("Chụp ảnh quá giờ")
	_write_views()
	get_tree().quit()


func _save_view(view: String) -> void:
	await RenderingServer.frame_post_draw
	_views[view] = get_viewport().get_texture().get_image()


func _write_views() -> void:
	var names := _views.keys()
	var write := func(i: int) -> void: _views[names[i]].save_png(_folder.path_join(names[i] + ".png"))
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(write, names.size()))
