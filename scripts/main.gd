extends Node3D
## Nối trận đấu, hình ảnh và điều khiển. Luật và trình tự nằm ở MatchFlow.

const AIM_DEG_PER_PIXEL := 0.1
## Điểm camera nhìn vào, cao hơn chân máy.
const LOOK_HEIGHT := Vector3(0, 8, 0)
## Thành bị nhắm thì camera nhìn chếch chừng này độ, để thành không che màn chắn.
const CASTLE_LOOK_ASIDE := 50.0
## Góc nhìn xuống lúc mở trận: đủ thấp để máy địch ở xa không nằm dưới các ô ở mép trên.
const LOOK_PITCH := 18.0
const NUDGE_KEYS := {
	KEY_Q: Vector3(-0.01, 0, 0), KEY_E: Vector3(0.01, 0, 0),
	KEY_S: Vector3(0, -0.5, 0), KEY_W: Vector3(0, 0.5, 0),
	KEY_A: Vector3(0, 0, -0.5), KEY_D: Vector3(0, 0, 0.5),
}

## Phím mũi tên → (tiến, sang phải) theo hướng camera.
const HAUL_KEYS: Dictionary[Key, Vector2] = {
	KEY_UP: Vector2(1, 0), KEY_DOWN: Vector2(-1, 0), KEY_RIGHT: Vector2(0, 1), KEY_LEFT: Vector2(0, -1)}

var c: Tuning = preload("res://config/tuning.tres")
var flow := MatchFlow.new(c)
## Số gốc của trận tới, mỗi trận tăng một; âm thì lấy theo đồng hồ.
## Chỉ kiểm thử và --capture đặt số này, trước khi thêm cảnh vào cây.
var next_seed := -1
## Phe Đỏ do máy điều khiển; F2 đổi, chơi lại mới có hiệu lực. Kiểm thử và --capture tắt đi.
var against_computer := true
var level := Opponent.Level.MEDIUM
var settings := Settings.new()
## Mức đồ họa đang vẽ; BoardView bắt đầu ở mức Cao.
var _drawn_high := true
## Trống thì không nạp, không lưu; kiểm thử và --capture để trống.
var settings_path := "user://settings.cfg"

var _board := BoardView.new()
var _camera_rig := CameraRig.new()
var _hud := Hud.new()
var _sounds := SoundBoard.new()
## Đã gióng chuông cho phát đang bay tới, đã phát tiếng rời máy của phát này, và khối thành đổ trong khung này.
var _alarmed := false
var _released := false
var _crumbling := false
## Đường bay phát gần nhất của từng máy, để so khi ngắm lại.
var _paths: Dictionary[MachineState, PackedVector3Array] = {}
## Đất vừa đổi, cần vẽ lại ở khung hình tới.
var _ground_changed := false
var _drag := MapDrag.new()
## Các phím mũi tên đang giữ.
var _held_keys: Dictionary[Key, bool] = {}
## Máy đang được kéo ở khung hình trước.
var _hauling := false
## [máy, chỗ, quãng còn lại] của vòng đất đang hiện.
var _reach_of := []
## Máy bị nhắm mà camera đang đứng sau.
var _behind_target: RefCounted
## null khi hai người cùng chơi.
var _opponent: Opponent


func _ready() -> void:
	var folder := Capture.folder_from_command_line()
	if folder != "":
		next_seed = Capture.SEED
		against_computer = false
		settings_path = ""
		settings.high = not Capture.low_quality()
	if settings_path != "":
		settings = Settings.load_from(settings_path)
	add_child(_board)
	add_child(_camera_rig)
	add_child(_hud)
	add_child(_sounds)
	settings.changed.connect(_apply_settings)
	_apply_settings()
	_hud.use_settings(settings)
	_hud.settings_closed.connect(_save_settings)
	_hud.clicked.connect(_sounds.play.bind(&"click"))
	_board.machine_fell.connect(_sounds.play.bind(&"fall"))
	_board.castle_crumbled.connect(_on_castle_crumbled)
	_hud.fire_pressed.connect(_fire_or_skip)
	_hud.restore_pressed.connect(_restore)
	_hud.level_pressed.connect(_level)
	_hud.end_turn_pressed.connect(_end_turn)
	_hud.restart_pressed.connect(_restart)
	_hud.shell_picked.connect(_pick_shell)
	_hud.nudged.connect(_nudge)
	flow.turn_timed_out.connect(_show_next_turn)
	_drag.aimed.connect(func(pixels: float) -> void: _nudge(0.0, 0.0, pixels * AIM_DEG_PER_PIXEL))
	_drag.orbited.connect(_camera_rig.orbit)
	_drag.clicked.connect(_click)
	_start_match()
	_camera_rig.pitch = LOOK_PITCH
	_camera_rig.setup(flow.field)
	if folder != "":
		add_child(Capture.new(folder, flow))


## Trận mới; máy, đạo diễn và tín hiệu của trận cũ mất theo.
func _start_match() -> void:
	var match_seed := _take_seed()
	flow.start(match_seed)
	flow.computer = [false, against_computer]
	_opponent = Opponent.new(flow, MachineState.Side.RED, level, match_seed, c) if against_computer else null
	_show_opponent()
	for machine in flow.state.machines:
		machine.aim.changed.connect(_refresh)
	flow.director.fired.connect(_on_fired)
	flow.director.impact.connect(_on_impact)
	flow.director.landed.connect(_on_landed)
	flow.director.ready_again.connect(_on_ready_again)
	_sounds.stop_all()
	_alarmed = false
	_released = false
	_paths.clear()
	_reach_of = []
	_hauling = false
	_behind_target = null
	_hud.hide_alarm()
	_camera_rig.stop_watch()
	_ground_changed = false
	_board.setup(flow.field, flow.state.machines)
	_hud.show_title("")
	_begin_turn()


func _apply_settings() -> void:
	SoundBoard.set_volume(settings.volume)
	if settings.high != _drawn_high:
		_drawn_high = settings.high
		_board.set_high(settings.high)
	if DisplayServer.get_name() == "headless" or settings_path == "":
		return
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if full != settings.fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


func _save_settings() -> void:
	if settings_path != "":
		settings.save_to(settings_path)


## Đóng game lúc bảng cài đặt còn mở thì vẫn lưu.
func _exit_tree() -> void:
	if _hud.settings_open():
		_save_settings()


func _take_seed() -> int:
	if next_seed < 0:
		return int(Time.get_unix_time_from_system() * 1000.0)
	next_seed += 1
	return next_seed - 1


func _begin_turn() -> void:
	_board.show_wind(flow.state.wind.current)
	_sounds.set_wind(flow.state.wind.current.length())
	if flow.state.showdown() and flow.state.side == MachineState.Side.BLUE:
		_sounds.play(&"drums")
	elif flow.state.round_number > 1 or flow.state.side == MachineState.Side.RED:
		_sounds.play(&"turn")
	_hud.show_match(flow.state)
	_hud.show_message(flow.turn_text())
	_show_selected()


## Đưa camera ra sau máy đang chọn và hiện thông số của nó. Nút và chuột đang giữ là của máy
## trước nên bỏ hết.
func _show_selected() -> void:
	_drag.drop()
	_held_keys.clear()
	_behind_target = null
	_hud.release_held()
	var machine := flow.state.selected
	_shooter_view().finish_reload()
	_camera_rig.look_from(_board.machine_view(machine).position + LOOK_HEIGHT, machine.facing)
	_board.show_last_trail(_paths.get(machine, PackedVector3Array()))
	_refresh()


func _process(delta: float) -> void:
	# Đang chỉnh cài đặt thì trận đứng yên.
	if _hud.settings_open():
		_drag.drop()
		_held_keys.clear()
		_haul(0.0)
		_sounds.hush()
		return
	if _opponent != null and _opponent.busy():
		_play_opponent(delta)
	else:
		_haul(delta)
	_defend()
	var reaction := flow.director.reaction
	var from := reaction.machine.xz if reaction != null and reaction.machine != null else Vector2.ZERO
	flow.advance(delta)
	if reaction != null:
		_show_reaction(from, delta)
	if _ground_changed:
		_show_ground()
		_ground_changed = flow.director.ground_moving()
	_sound_loops()
	_hud.show_wind(flow.state.wind.current, _camera_rig.shown_yaw())
	_hud.show_labels(_board.labels(flow.state))
	match flow.director.phase:
		ShotDirector.Phase.RELEASING:
			_shooter_view().set_swing(flow.director.phase_progress())
		ShotDirector.Phase.FLYING:
			_shooter_view().set_swing(1.0)
			var at := flow.director.stone_position()
			var flight := flow.director.last_flight
			_board.show_flying(flow.state.selected, at, flow.director.last_shell.kind, flow.director.stone_direction(),
				flight, flow.director.phase_progress() * flight.time)
			if _behind_target != null:
				_camera_rig.watch(at)
			else:
				_camera_rig.follow(at)
		ShotDirector.Phase.SETTLING:
			_shooter_view().set_swing(1.0)
			_show_resting_shell()


## Bấm hoặc kéo bắt đầu trên bản đồ thì giữ đến khi thả, kể cả lúc lướt qua giao diện.
func _input(event: InputEvent) -> void:
	if _drag.handle(event):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _hud.settings_open():
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
			_hud.close_sheet()
		return
	if event is InputEventKey and event.physical_keycode in HAUL_KEYS:
		if not event.pressed:
			_held_keys.erase(event.physical_keycode)
		elif not event.echo:
			_held_keys[event.physical_keycode] = true
	elif event is InputEventKey and event.pressed:
		_on_key(event)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_drag.press(event.button_index)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_camera_rig.zoom(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_camera_rig.zoom(1)


## Người đang ngồi máy còn được ngắm, kéo, bắn.
func _may_act() -> bool:
	return flow.can_act() and not flow.computer_turn()


func _on_key(event: InputEventKey) -> void:
	var key := event.physical_keycode
	if flow.defending() and _on_defence_key(key):
		return
	if NUDGE_KEYS.has(key):
		var step: Vector3 = NUDGE_KEYS[key]
		_nudge(step.x, step.y, step.z)
	elif not event.echo:
		match key:
			KEY_SPACE:
				_fire_or_skip()
			KEY_ENTER, KEY_KP_ENTER:
				_end_turn()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
				_select(flow.machine(flow.state.side, key - KEY_0))
			KEY_TAB:
				_select(flow.next_machine())
			KEY_Z:
				_step_shell(-1)
			KEY_X:
				_step_shell(1)
			KEY_R:
				_restore()
			KEY_K:
				_level()
			KEY_F2:
				_change_players()
			KEY_F4:
				_change_level()
			KEY_F5:
				_restart()
			KEY_ESCAPE:
				if not _hud.close_sheet():
					_hud.toggle_settings()
			KEY_H:
				_hud.toggle_keys()
			KEY_F3:
				_hud.toggle_fps()


## Phím của bên bị bắn lúc đạn đang bay; phím mũi tên xem _defend().
func _on_defence_key(key: Key) -> bool:
	var reaction := flow.director.reaction
	match key:
		KEY_C:
			if not reaction.raise_shield() and reaction.kind == Reaction.Kind.NONE:
				_hud.show_notice("Đã hết màn chắn" if reaction.threatened.is_empty() else "Máy này đã hết khiên")
		KEY_TAB:
			reaction.pick_next()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			reaction.pick(flow.machine(flow.defender(), key - KEY_0))
		_:
			return false
	return true


## Nhãn nằm trên cùng nên bấm trúng nhãn nào thì tính máy của nhãn đó, rồi mới xét thân máy.
func _click(at: Vector2) -> void:
	var machine := _hud.labelled_machine_at(at)
	if machine == null:
		machine = _board.machine_at(get_viewport().get_camera_3d(), at, flow.state.side)
	if machine != null:
		_select(machine)


func _select(machine: MachineState) -> void:
	if _may_act() and flow.select(machine):
		_show_selected()


## Hướng (x, z) mà các phím mũi tên đang giữ chỉ tới, dài 1; không giữ gì thì bằng 0.
func _held_way() -> Vector2:
	var way := Vector2.ZERO
	for key in _held_keys:
		way += HAUL_KEYS[key]
	return way.normalized().rotated(deg_to_rad(_camera_rig.shown_yaw()))


## Kéo máy đang chọn theo phím đang giữ.
func _haul(delta: float) -> void:
	var way := _held_way()
	var machine := flow.state.selected
	var from := machine.xz
	if way.is_zero_approx() or not _may_act() or not flow.drive(way, delta):
		if not way.is_zero_approx() and _may_act() and not _hauling:
			_hud.show_notice(flow.haul_refusal())
			_held_keys.clear()
		_stop_hauling()
		return
	_show_hauled(machine, from, delta)


## Đối thủ máy nghĩ, kéo máy, xoay máy rồi bắn; vẽ như khi người chơi làm.
func _play_opponent(delta: float) -> void:
	var machine := flow.state.selected
	var from := machine.xz
	_opponent.advance(delta)
	if flow.state.selected != machine:
		_stop_hauling()
		_show_selected()
	elif machine.xz != from:
		_show_hauled(machine, from, delta)
	else:
		_stop_hauling()


func _stop_hauling() -> void:
	if _hauling:
		_hauling = false
		_board.end_haul()
		_refresh()


## Máy vừa đi từ `from` tới chỗ mới trong khung hình này.
func _show_hauled(machine: MachineState, from: Vector2, delta: float) -> void:
	if not _hauling:
		_hauling = true
		_paths.erase(machine)
		_board.show_last_trail(PackedVector3Array())
		_board.show_preview(PackedVector3Array())
		_board.show_reach({}, machine.xz)
	_board.show_haul(machine, from, delta)
	_camera_rig.shift(_board.machine_view(machine).position + LOOK_HEIGHT)
	_hud.show_machine(machine)
	_hud.show_drive(-1.0 if flow.computer_turn() else flow.drive_left())


## Bên bị bắn là người: báo động, đưa camera ra sau máy bị nhắm, kéo máy theo phím đang giữ.
func _defend() -> void:
	if not flow.defending():
		return
	var reaction := flow.director.reaction
	if not _alarmed:
		_alarmed = true
		_sounds.play(&"alarm")
	# Máy hoặc thành đang bị nhắm.
	var watched: RefCounted = reaction.machine
	if watched == null:
		watched = reaction.castle if reaction.guarding or reaction.threatened.is_empty() else reaction.threatened[0]
	if flow.director.phase == ShotDirector.Phase.FLYING:
		if _behind_target != watched:
			_behind_target = watched
			var toward: Vector2 = flow.state.selected.xz - watched.xz
			var yaw := rad_to_deg(toward.angle())
			if watched is CastleState:
				_camera_rig.look_from(_board.castle_middle(watched, flow.state.selected.xz), yaw + CASTLE_LOOK_ASIDE)
			else:
				_camera_rig.look_from(_board.machine_view(watched).position + LOOK_HEIGHT, yaw)
		var way := _held_way()
		if not way.is_zero_approx() or reaction.kind == Reaction.Kind.DODGE:
			if not reaction.steer(way) and reaction.kind == Reaction.Kind.NONE and reaction.pending():
				_hud.show_notice("Thành không né được, bấm C để căng màn chắn" if reaction.guarding \
					else "%s không né được lúc này" % reaction.machine.label())
				_held_keys.clear()
	_board.show_alarm(reaction)
	_hud.set_skippable(not flow.defender_may_react())
	_hud.show_alarm(flow.alarm_text(), flow.director.stone_position())


## Máy đang né hoặc dựng khiên, của phe nào cũng vẽ; `from` là chỗ của nó ở khung hình trước.
func _show_reaction(from: Vector2, delta: float) -> void:
	var reaction := flow.director.reaction
	if flow.director.phase != ShotDirector.Phase.FLYING:
		return
	match reaction.kind:
		Reaction.Kind.DODGE:
			if reaction.machine.xz != from:
				_board.show_haul(reaction.machine, from, delta)
			elif reaction.readiness() < 1.0 and not reaction.way.is_zero_approx():
				_board.show_readying(reaction.machine, reaction.way)
		Reaction.Kind.SHIELD:
			_board.show_shield(reaction.machine, flow.state.selected.xz, reaction.readiness())
		Reaction.Kind.SCREEN:
			_board.show_screen(reaction.castle, flow.state.selected.xz, reaction.readiness())


## Đạn đã tới nơi: hết báo động.
func _end_defence() -> void:
	_hud.hide_alarm()
	_hud.show_message("")
	_board.clear_alarm()
	_board.end_haul()
	var reaction := flow.director.reaction
	if reaction.kind == Reaction.Kind.SHIELD:
		_board.end_shield(not reaction.machine.shield_left)
	elif reaction.kind == Reaction.Kind.SCREEN:
		_board.end_screen(flow.director.last_report.screened)
	_camera_rig.stop_watch()


func _notification(what: int) -> void:
	# Chuyển cửa sổ khác lúc đang giữ phím thì không nhận được lúc thả.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_held_keys.clear()


func _nudge(d_power: float, d_elevation: float, d_yaw: float) -> void:
	if _may_act():
		flow.state.selected.aim.nudge(d_power, d_elevation, d_yaw)


func _pick_shell(kind: Shell.Kind) -> void:
	if _may_act():
		_hud.release_held()
		flow.state.selected.aim.pick_shell(kind)


func _step_shell(step: int) -> void:
	var machine := flow.state.selected
	var kinds := machine.shells()
	_pick_shell(kinds[posmod(kinds.find(machine.aim.shell) + step, kinds.size())])


func _fire_or_skip() -> void:
	if flow.computer_turn() and flow.can_act():
		return
	if not flow.fire() and not flow.is_over() and not flow.skip():
		_hud.show_notice("Bên bị bắn còn phản ứng được, chưa xem nhanh")


func _restore() -> void:
	if _may_act() and not flow.state.selected.aim.restore():
		_hud.show_notice("Chưa có phát nào để lấy lại")


func _level() -> void:
	if not _may_act():
		return
	var text := flow.level()
	if flow.state.acted:
		_hud.show_message(text)
		_refresh()
	else:
		_hud.show_notice(text)


func _end_turn() -> void:
	if flow.computer_turn() and flow.can_act():
		return
	if flow.end_turn():
		_show_next_turn()


func _show_next_turn() -> void:
	_board.show_smokes(flow.state.smokes)
	if not flow.is_over():
		_begin_turn()
		return
	_show_result(flow.limit_text())


## Thua đối thủ máy thì tiếng buồn, hòa thì chỉ tiếng tù và.
func _result_sound() -> StringName:
	match flow.state.outcome():
		MatchState.Outcome.DRAW:
			return &"turn"
		MatchState.Outcome.RED_WINS:
			return &"lose" if _opponent != null else &"win"
	return &"win"


func _restart() -> void:
	if flow.ask_restart():
		_start_match()
	else:
		_hud.show_notice(MatchFlow.RESTART_HINT)


## Đổi giữa đấu với máy và hai người cùng chơi: trận bắt đầu lại, nên hỏi như F5.
func _change_players() -> void:
	if flow.ask_restart():
		against_computer = not against_computer
		_start_match()
	else:
		_hud.show_notice("Bấm F2 lần nữa để chơi lại, %s" % ("hai người" if against_computer else "đấu với máy"))


func _change_level() -> void:
	if _opponent == null:
		_hud.show_notice("Đang chơi hai người, bấm F2 để đấu với máy")
		return
	level = ((level + 1) % Opponent.LEVEL_NAMES.size()) as Opponent.Level
	_opponent.level = level
	_show_opponent()
	_hud.show_notice("Đối thủ: %s" % Opponent.LEVEL_NAMES[level])


func _show_opponent() -> void:
	_hud.show_opponent("Hai người chơi" if _opponent == null else "Đối thủ: %s" % Opponent.LEVEL_NAMES[level])


func _show_ground() -> void:
	_board.show_ground()
	_hud.show_machine(flow.state.selected)


## Vẽ lại máy, vệt ngắm và các nút theo việc còn được làm.
func _refresh() -> void:
	_hud.show_machine(flow.state.selected)
	_hud.set_mode(_mode())
	if flow.computer_turn() and flow.can_act():
		_hud.lock_for_computer()
	_board.show_machines()
	_board.show_preview(flow.director.preview(flow.state.selected) if _may_act() else PackedVector3Array())
	_show_reach()


## Vòng đất còn tới được của máy đang chọn; chỉ tính lại khi máy hay quãng còn lại đổi.
func _show_reach() -> void:
	var machine := flow.state.selected
	var metres := flow.drive_left() if _may_act() else 0.0
	_hud.show_drive(-1.0 if flow.computer_turn() else metres)
	var now := [machine, machine.xz, metres]
	if now == _reach_of:
		return
	_reach_of = now
	_board.show_reach(flow.rules.reach(machine, metres), machine.xz)


func _mode() -> Hud.Mode:
	if flow.is_over():
		return Hud.Mode.OVER
	if not flow.at_rest():
		return Hud.Mode.WATCH
	return Hud.Mode.AIM if flow.can_act() else Hud.Mode.DONE


func _shooter_view() -> Machine:
	return _board.machine_view(flow.state.selected)


## Tiếng lặp theo việc đang diễn ra, và tiếng bật dây lúc mũi tên rời máy.
func _sound_loops() -> void:
	var phase := flow.director.phase
	var flying := phase == ShotDirector.Phase.FLYING
	if flying and not _released:
		_released = true
		if flow.state.selected.kind == MachineState.Kind.BALLISTA:
			_sounds.play(&"twang")
	_sounds.set_loop(&"whoosh", 1.0 if flying else 0.0)
	_sounds.set_loop(&"slide", 1.0 if phase == ShotDirector.Phase.SETTLING and flow.director.ground_moving() else 0.0)
	var reaction := flow.director.reaction
	var dodging := flying and reaction.kind == Reaction.Kind.DODGE and reaction.readiness() >= 1.0
	_sounds.set_loop(&"haul", 1.0 if _hauling or dodging else 0.0)
	_crumbling = false


## Nhiều khối đổ cùng lúc thì chỉ một tiếng.
func _on_castle_crumbled() -> void:
	if not _crumbling:
		_crumbling = true
		_sounds.play(&"crumble")


func _on_fired() -> void:
	_released = false
	_alarmed = false
	if flow.state.selected.kind == MachineState.Kind.TREBUCHET:
		_sounds.play(&"creak")
	_ground_changed = true
	_held_keys.clear()
	_hud.show_message("")
	_refresh()


func _on_impact(radius: float) -> void:
	_end_defence()
	_ground_changed = true
	_board.burst(flow.director.last_flight.end_position, radius, flow.state.wind.current)
	_sound_impact(radius)
	if flow.director.last_report.castle != null:
		_board.burst_wall(flow.director.last_flight.end_position, flow.state.wind.current)
		_board.show_castles(flow.state.castles)
	for hit: Dictionary in flow.director.last_report.hits:
		if hit.cause == ShotReport.Cause.DIRECT:
			_board.splinter(hit.machine, flow.director.last_flight.end_velocity)
	_board.show_smokes(flow.state.smokes)
	# Bỏ qua lúc tay đòn còn vung: đạn đã rời máy, kể cả khi chính máy bắn ngã.
	_shooter_view().set_swing(1.0)
	_drop_fallen()
	_show_resting_shell()
	_hud.show_match(flow.state)


## Hố càng to thì tiếng càng to và trầm.
func _sound_impact(radius: float) -> void:
	var report := flow.director.last_report
	if flow.director.last_shell.smokes:
		_sounds.play(&"puff")
	if radius > 0.0:
		_sounds.play(&"thud", clampf(radius / 6.0, 0.4, 1.0), clampf(1.5 - radius / 12.0, 0.8, 1.3))
	if report.castle != null or report.hits.any(func(hit: Dictionary) -> bool: return hit.cause == ShotReport.Cause.DIRECT):
		_sounds.play(&"crack")


func _on_landed() -> void:
	# Đạn ra ngoài bản đồ thì không có lúc chạm.
	if flow.director.last_report.out_of_map:
		_end_defence()
	_shooter_view().set_swing(1.0)
	_show_ground()
	_board.settle_smokes()
	_drop_fallen()
	_paths[flow.state.selected] = flow.director.last_flight.points
	_board.show_last_trail(flow.director.last_flight.points)
	_show_resting_shell()
	_show_result(flow.result_text())


func _on_ready_again() -> void:
	# Hết trận thì giữ nguyên cảnh cuối tới khi chơi lại.
	if flow.is_over():
		return
	_shooter_view().start_reload()
	_camera_rig.stop_follow()
	if _behind_target != null:
		_behind_target = null
		_camera_rig.look_from(_shooter_view().position + LOOK_HEIGHT, flow.state.selected.facing)
	_board.hide_shell()
	_refresh()


## Câu báo, kèm dòng thắng thua nếu trận đã xong.
func _show_result(text: String) -> void:
	_hud.show_match(flow.state)
	_hud.show_title(flow.winner_text())
	if flow.is_over():
		_sounds.play(_result_sound())
	_hud.show_message(text)
	_refresh()


## Máy trên đất phẳng ngã theo hướng đạn bay tới.
func _drop_fallen() -> void:
	var velocity := flow.director.last_flight.end_velocity
	_board.drop_fallen(Vector2(velocity.x, velocity.z))


## Viên đạn đã rơi; camera nhìn máy vừa bị hạ, không có thì nhìn chỗ rơi.
func _show_resting_shell() -> void:
	var director := flow.director
	var kind := director.last_shell.kind
	var at := director.stone_position()
	if director.last_shell.digs:
		at.y += BoardView.SHELL_RADIUS[kind]
	var down := director.last_report.hits.filter(func(hit: Dictionary) -> bool: return hit.down)
	# Đạn nhẹ đã vỡ; mũi tên không treo lại giữa trời khi máy nó cắm vào đã ngã.
	if director.last_report.out_of_map or director.last_report.castle != null or director.last_shell.smokes or (kind == Shell.Kind.BOLT and not down.is_empty()):
		_board.hide_shell()
	else:
		_board.show_shell(at, kind, director.stone_direction())
	if not down.is_empty():
		_camera_rig.follow(_board.machine_view(down[0].machine).position)
	elif director.last_report.out_of_map:
		_camera_rig.stop_follow()
	else:
		_camera_rig.follow(at)
