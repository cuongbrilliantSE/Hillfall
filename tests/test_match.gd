extends RefCounted

var c := Tuning.new()


func _match() -> MatchState:
	var f := TerrainField.new(); f.set_bedrock(12.0); var m: Array[MachineState] = []
	for i in 10: m.append(MachineState.new(Vector2(60 if i < 5 else 450, 40 + 50 * (i % 5)), 0.0 if i < 5 else 180.0, f, c,
		MachineState.Kind.TREBUCHET, i / 5, i % 5 + 1))
	return MatchState.new(m, 7, c)

func test_one_action_per_turn(t: Checks) -> void:
	var g := _match()
	t.ok(g.side == MachineState.Side.BLUE and g.can_act(), "Xanh đi trước")
	g.mark_acted()
	t.ok(not g.can_act() and not g.select(g.machines[1]), "đã bắn thì không đổi máy")
	g.end_turn(); t.ok(g.side == MachineState.Side.RED and g.can_act() and g.round_number == 1, "tới Đỏ")
	g.end_turn(); t.ok(g.round_number == 2, "sang vòng 2")

func test_wind_changes_each_round(t: Checks) -> void:
	var g := _match(); var w := g.wind.current
	g.end_turn(); t.ok(g.wind.current == w, "giữa vòng gió giữ nguyên")
	g.end_turn(); t.ok(g.wind.current != w, "hết vòng gió đổi")

func test_same_seed_same_wind(t: Checks) -> void:
	var a := _match(); var b := _match()
	for i in 10: a.end_turn(); b.end_turn()
	t.ok(a.wind.current == b.wind.current, "cùng số gốc")

func test_cannot_pick_enemy_or_fallen(t: Checks) -> void:
	var g := _match(); g.machines[1].standing = false
	t.ok(not g.select(g.machines[7]) and not g.select(g.machines[1]) and g.select(g.machines[2]), "chỉ máy mình còn đứng")

func test_wiped_out(t: Checks) -> void:
	var g := _match()
	for i in range(5, 10): g.machines[i].standing = false
	t.ok(g.outcome() == MatchState.Outcome.BLUE_WINS, "Xanh thắng")
	for i in 5: g.machines[i].standing = false
	t.ok(g.outcome() == MatchState.Outcome.DRAW, "hết máy cùng lúc thì hòa")

func test_round_limit(t: Checks) -> void:
	var g := _match()
	for i in 40: g.end_turn()
	t.ok(g.outcome() == MatchState.Outcome.DRAW, "bằng nhau thì hòa")
	g.machines[0].health = 99.0; t.ok(g.outcome() == MatchState.Outcome.RED_WINS, "so độ bền")
	g.machines[9].standing = false; t.ok(g.outcome() == MatchState.Outcome.BLUE_WINS, "số máy xét trước")

func test_not_over_before_last_turn(t: Checks) -> void:
	var g := _match()
	for i in 39: g.end_turn()
	t.ok(g.outcome() == MatchState.Outcome.PLAYING, "Đỏ còn lượt cuối của vòng 20")

func test_selection_moves_off_fallen(t: Checks) -> void:
	var g := _match(); g.select(g.machines[0]); g.end_turn()
	g.machines[0].standing = false; g.end_turn()
	t.ok(g.selected.standing and g.selected.side == MachineState.Side.BLUE, "tự chọn máy còn sống")

func test_smoke_lasts_a_round(t: Checks) -> void:
	var g := _match(); g.add_smoke(Vector2(450, 90))
	t.ok(g.in_smoke(Vector2(455, 95)) and not g.in_smoke(Vector2(450, 110)), "trong 15 m")
	g.end_turn(); t.ok(g.in_smoke(Vector2(450, 90)), "địch đi thì còn khói")
	g.end_turn(); t.ok(not g.in_smoke(Vector2(450, 90)), "tới lượt mình thì tan")


## Khói Đỏ thả còn nguyên khi sang vòng mới, chỉ tan khi Đỏ lại tới lượt.
func test_red_smoke_survives_the_round_change(t: Checks) -> void:
	var g := _match(); g.end_turn(); g.add_smoke(Vector2(60, 90))
	g.end_turn(); t.ok(g.round_number == 2 and g.in_smoke(Vector2(60, 90)), "sang vòng 2 vẫn còn khói")
	g.end_turn(); t.ok(not g.in_smoke(Vector2(60, 90)), "tới lượt Đỏ thì tan")


func test_each_side_keeps_its_pick(t: Checks) -> void:
	var g := _match()
	t.ok(g.selected == g.machines[0], "trận mở với Xanh 1")
	g.select(g.machines[2]); g.end_turn()
	t.ok(g.selected == g.machines[5], "Đỏ chưa chọn thì lấy Đỏ 1")
	g.select(g.machines[8]); g.end_turn()
	t.ok(g.selected == g.machines[2], "Xanh giữ máy đã chọn")
	g.end_turn()
	t.ok(g.selected == g.machines[8], "Đỏ giữ máy đã chọn")


func test_fallen_pick_can_be_replaced(t: Checks) -> void:
	var g := _match(); g.machines[0].standing = false
	t.ok(not g.can_act(), "máy đang chọn đã đổ thì không bắn được")
	t.ok(g.select(g.machines[1]) and g.can_act(), "vẫn đổi được máy khác")


func test_total_health(t: Checks) -> void:
	var g := _match(); g.machines[0].health = 40.0; g.machines[1].standing = false
	t.near(g.total_health(MachineState.Side.BLUE), 340.0, 0.001, "chỉ cộng máy còn đứng")
	t.ok(g.standing_count(MachineState.Side.BLUE) == 4, "đếm máy còn đứng")


func test_tiny_health_gap_is_draw(t: Checks) -> void:
	var g := _match()
	for i in 40: g.end_turn()
	g.machines[0].health = 99.995
	t.ok(g.outcome() == MatchState.Outcome.DRAW, "lệch dưới 0,01 coi như bằng")
	g.machines[0].health = 99.98
	t.ok(g.outcome() == MatchState.Outcome.RED_WINS, "lệch trên 0,01 thì phân thắng bại")


func test_nothing_moves_after_the_end(t: Checks) -> void:
	var g := _match()
	for i in range(5, 10): g.machines[i].standing = false
	var wind := g.wind.current
	g.end_turn(); g.end_turn()
	t.ok(g.side == MachineState.Side.BLUE and g.round_number == 1 and g.wind.current == wind, "hết trận thì đứng yên")
	t.ok(not g.can_act(), "hết trận thì không bắn")


func test_turn_signal_sees_new_state(t: Checks) -> void:
	var g := _match(); var seen := []
	var watch := func() -> void: seen.append([g.side, g.selected, g.can_act()])
	g.turn_changed.connect(watch)
	g.mark_acted(); g.end_turn()
	g.turn_changed.disconnect(watch)  # hàm nghe giữ g, không gỡ thì g không được giải phóng
	t.ok(seen == [[MachineState.Side.RED, g.machines[5], true]], "báo sau khi đã đổi xong")
