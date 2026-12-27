extends RefCounted
## Mảnh gỗ, mảnh đá văng khi trúng máy hay thành: rơi, nằm yên trên đất, không kéo dài lượt.

const RED := MachineState.Side.RED
const BLUE := MachineState.Side.BLUE
const FRAME := 1.0 / 60.0

var c := Tuning.new()


func _made(field: TerrainField) -> DebrisView:
	var view := DebrisView.new()
	view.setup(field)
	return view


func _run(view: DebrisView, seconds: float) -> void:
	for i in ceili(seconds / FRAME): view._process(FRAME)


func _off_ground(field: TerrainField, piece: DebrisView.Piece) -> float:
	return absf(piece.pose.origin.y - field.height_at(piece.pose.origin.x, piece.pose.origin.z))


func test_pieces_come_to_rest_on_the_ground(t: Checks) -> void:
	var field := BattleMap.build(c)
	var view := _made(field)
	for at: Vector2 in [Vector2(40, 162), Vector2(100, 60), Vector2(300, 200)]:
		view.burst(Vector3(at.x, field.height_at(at.x, at.y) + 4.0, at.y), Vector3(20, -20, 3))
	t.ok(view.pieces.size() == 72 and view.moving(), "mỗi máy 24 mảnh")
	_run(view, 4.0)
	t.ok(not view.moving(), "yên trong 4 giây")
	for piece in view.pieces:
		t.ok(_off_ground(field, piece) < 0.2, "mảnh cách đất %.2f m" % _off_ground(field, piece))
	view.free()


func test_pieces_sink_with_the_ground(t: Checks) -> void:
	var field := BattleMap.build(c)
	var view := _made(field)
	var at := Vector2(100, 100)
	view.burst(Vector3(at.x, field.height_at(at.x, at.y) + 3.0, at.y), Vector3.ZERO)
	_run(view, 4.0)
	field.take_changed()
	field.dig_crater(at, 190000.0, c)
	view.ground_changed(field.take_changed())
	for piece in view.pieces:
		t.ok(_off_ground(field, piece) < 0.2, "mảnh cách đất %.2f m sau khi có hố" % _off_ground(field, piece))
	view.free()


func test_oldest_pieces_go_first(t: Checks) -> void:
	var field := TerrainField.new()
	var view := _made(field)
	for i in 10:
		view.burst(Vector3(50 + i * 10, 5, 100), Vector3.ZERO)
	t.ok(view.pieces.size() == DebrisView.MOST, "tối đa: %d" % view.pieces.size())
	t.ok(view.pieces.all(func(piece: DebrisView.Piece) -> bool: return piece.pose.origin.x > 55.0), "mảnh của máy đầu tiên mất trước")
	view.clear()
	t.ok(view.pieces.is_empty() and not view.moving(), "dọn sạch")
	view.free()


## Bắn hạ một máy trong game thật: có mảnh, thời gian chờ như cũ, chơi lại thì sạch.
func test_debris_in_the_game(t: Checks) -> void:
	var main := await GameDriver.open()
	var debris: DebrisView = main._board._debris
	GameDriver.aim_at(main, GameDriver.machine(main, RED, 1))
	GameDriver.shoot(main)
	t.ok(debris.pieces.size() >= 24, "máy vỡ văng mảnh: %d" % debris.pieces.size())
	t.ok(main.flow.at_rest() and not main._hud._end_turn.disabled, "không phải đợi mảnh gỗ rơi xong mới kết thúc lượt được")
	t.ok(debris.moving(), "mảnh còn đang bay")
	GameDriver.press(main, KEY_F5)
	GameDriver.press(main, KEY_F5)
	t.ok(debris.pieces.is_empty(), "chơi lại thì hết mảnh")
	main.free()


func test_castle_hit_throws_stones(t: Checks) -> void:
	var main := await GameDriver.open()
	main._board.burst_wall(Vector3(480, 20, 200), Vector3.ZERO)
	var debris: DebrisView = main._board._debris
	t.ok(debris.pieces.size() > 5 and debris.pieces.all(func(piece: DebrisView.Piece) -> bool: return piece.stone), "đá tường văng")
	main.free()


## Dưới 60 độ bền thì gỗ sạm, cờ rách; trận mới thì lành.
func test_worn_machine(t: Checks) -> void:
	var main := await GameDriver.open()
	var state := GameDriver.machine(main, BLUE, 1)
	var view: Machine = main._board.machine_view(state)
	t.ok(not view.worn(), "đầu trận còn lành")
	state.health = 61.0
	main._board.show_machines()
	t.ok(not view.worn(), "61 thì chưa")
	state.health = 59.0
	main._board.show_machines()
	t.ok(view.worn(), "59 thì sạm và rách")
	main.free()


## Mảnh văng khỏi mép bàn thì mất, không nằm lơ lửng ngoài bản đồ.
func test_pieces_over_the_edge_vanish(t: Checks) -> void:
	var field := BattleMap.build(c)
	var view := _made(field)
	view.burst(Vector3(1, field.height_at(1, 100) + 3.0, 100), Vector3(-20, 0, 0))
	_run(view, 4.0)
	t.ok(view.pieces.any(func(piece: DebrisView.Piece) -> bool: return piece.pose.origin.x < 0.0), "có mảnh bay ra ngoài để thử")
	for piece in view.pieces:
		t.ok(field.bounds().has_point(Vector2(piece.pose.origin.x, piece.pose.origin.z)) or piece.size == Vector3.ZERO, "mảnh ở %s" % piece.pose.origin)
	view.free()
