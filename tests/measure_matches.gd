extends SceneTree
## Cho đối thủ máy đánh với chính nó nhiều trận rồi in số liệu; LEVELS="0 2" đổi mức của Xanh và Đỏ. Gọi qua tests/measure_matches.sh.
## "play <số gốc đầu> <số trận> [watch]": mỗi trận in một dòng JSON. Có `watch` thì chiếu đất sụt
## từng khung 1/60 giây như lúc chơi, không thì bấm xem nhanh.
## "sum <thư mục>": gộp các file .jsonl trong thư mục.

const FRAME := 1.0 / 60.0
const OUTCOMES: Array[String] = ["chưa xong", "Xanh thắng", "Đỏ thắng", "Hòa"]
const SHELLS: Array[String] = ["Đá 100", "Đá 40", "Nhẹ", "Mũi tên", "Đá 200"]
const WAYS: Array[String] = ["hạ hết máy", "phá thành", "hết vòng cuối"]
const CAUSES: Array[String] = ["trúng trực tiếp", "đá văng", "đất sụt", "tự đổ vì phát bắn của mình"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args[0] == "sum":
		_sum(args[1])
	else:
		for i in args[2].to_int():
			print(JSON.stringify(_play(args[1].to_int() + i, args.size() > 3)))
	quit()


func _play(seed_value: int, watch: bool) -> Dictionary:
	var c: Tuning = preload("res://config/tuning.tres")
	var flow := MatchFlow.new(c)
	flow.computer = [true, true]
	flow.start(seed_value)
	var levels := OS.get_environment("LEVELS").split_floats(" ", false)
	if levels.size() < 2:
		levels = [Opponent.Level.MEDIUM, Opponent.Level.MEDIUM]
	var players: Array[Opponent] = []
	for side: MachineState.Side in [MachineState.Side.BLUE, MachineState.Side.RED]:
		players.append(Opponent.new(flow, side, int(levels[side]) as Opponent.Level, seed_value, c))
	var haul := 0.0
	var shots: Array[Dictionary] = []
	var turns := 0
	while flow.state.outcome() == MatchState.Outcome.PLAYING:
		players[flow.state.side].play_turn()
		if flow.state.driven != null:
			haul += flow.rules.metres_of(flow.state.driven) - flow.state.drive_left
		shots.append(_finish_shot(flow, watch))
		flow.advance(MatchFlow.TURN_GUARD_SECONDS)
		flow.end_turn()
		turns += 1
	var way := 2
	if flow.state.castles.any(func(castle: CastleState) -> bool: return not castle.standing()):
		way = 1
	elif flow.state.standing_count(MachineState.Side.BLUE) == 0 or flow.state.standing_count(MachineState.Side.RED) == 0:
		way = 0
	return {"seed": seed_value, "outcome": flow.state.outcome(), "turns": turns, "rounds": flow.state.round_number,
		"way": way, "haul": haul / turns, "castles": flow.state.castles.map(func(castle: CastleState) -> float: return castle.health),
		"shots": shots}


## Đưa phát vừa bắn tới lúc đất yên và ghi lại: đạn, máy bị hạ, số vòng đất trượt, thời gian tính.
func _finish_shot(flow: MatchFlow, watch: bool) -> Dictionary:
	var director := flow.director
	# Lúc vừa bắn, đường bay tính như chưa ai phản ứng.
	var aimed := director._struck
	if aimed != null and aimed.side == flow.state.side:
		aimed = null
	var healthy := aimed != null and not aimed.is_hurt()
	var started := Time.get_ticks_usec()
	director.skip()
	var impact_ms := (Time.get_ticks_usec() - started) / 1000.0
	var seconds := 0.0
	var settle_ms := 0.0
	while director.phase == ShotDirector.Phase.SETTLING:
		started = Time.get_ticks_usec()
		if watch:
			director.advance(FRAME)
			seconds += FRAME
		else:
			director.skip()
		settle_ms = maxf(settle_ms, (Time.get_ticks_usec() - started) / 1000.0)
	var down: Array[int] = []
	var friendly := 0
	for hit in director.last_report.hits:
		if hit.down:
			var own: bool = hit.machine == flow.state.selected
			down.append(3 if own and hit.cause == ShotReport.Cause.SLIDE else int(hit.cause))
			if hit.machine.side == flow.state.side and not own:
				friendly += 1
	var saved := aimed != null and not director.last_report.hits.any(func(hit: Dictionary) -> bool:
		return hit.machine == aimed and hit.cause == ShotReport.Cause.DIRECT and not hit.shielded)
	var dug := director.last_shell.digs and not director.last_report.out_of_map
	return {"shell": director.last_shell.kind, "out": director.last_report.out_of_map, "down": down,
		"aimed": aimed != null, "saved": saved, "healthy": healthy and saved, "stood": healthy and saved and aimed.standing, "lived": aimed != null and aimed.standing,
		"castle": director.last_report.castle_damage, "hurt": director.last_report.hits.size(), "miss": director.last_report.miss, "friendly": friendly, "dug": dug, "sweeps": director._settler.sweeps if dug else 0,
		"impact_ms": impact_ms, "settle_ms": settle_ms, "seconds": seconds}


func _sum(folder: String) -> void:
	var outcomes: Array[int] = [0, 0, 0, 0]
	var used: Array[int] = [0, 0, 0, 0, 0]
	var ways: Array[int] = [0, 0, 0]
	var spells: Array[float] = []
	var first: Array[float] = []
	var hauls: Array[float] = []
	var aimed := 0
	var saved := 0
	var lived := 0
	var healthy := 0
	var stood := 0
	var siege := 0
	var hurts := 0
	var causes: Array[int] = [0, 0, 0, 0]
	var turns: Array[float] = []
	var sweeps: Array[float] = []
	var seconds: Array[float] = []
	var friendly := 0
	var out := 0
	var last_round := 0
	var impact_ms := 0.0
	var settle_ms := 0.0
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".jsonl"):
			continue
		for line in FileAccess.get_file_as_string(folder.path_join(file)).split("\n", false):
			if not line.begins_with("{"):
				continue
			var played: Dictionary = JSON.parse_string(line)
			outcomes[int(played.outcome)] += 1
			turns.append(played.turns)
			ways[int(played.way)] += 1
			hauls.append(played.haul)
			var quiet := 0
			var longest := 0
			var opening := -1
			for i in played.shots.size():
				var shot: Dictionary = played.shots[i]
				quiet = 0 if shot.hurt > 0 or shot.castle > 0.0 else quiet + 1
				hurts += int(shot.hurt > 0)
				longest = maxi(longest, quiet)
				if opening < 0 and not shot.down.is_empty():
					opening = i + 1
				aimed += int(shot.aimed)
				saved += int(shot.saved)
				lived += int(shot.lived)
				healthy += int(shot.healthy)
				stood += int(shot.stood)
				siege += int(shot.castle > 0.0)
			spells.append(longest)
			first.append(opening)
			if played.rounds > Tuning.new().round_limit:
				last_round += 1
			for shot: Dictionary in played.shots:
				used[int(shot.shell)] += 1
				out += int(shot.out)
				friendly += int(shot.friendly)
				for cause: float in shot.down:
					causes[int(cause)] += 1
				impact_ms = maxf(impact_ms, shot.impact_ms)
				settle_ms = maxf(settle_ms, shot.settle_ms)
				if shot.dug:
					sweeps.append(shot.sweeps)
					seconds.append(shot.seconds)
	var matches := turns.size()
	print("Số trận: %d; đánh hết vòng cuối: %d" % [matches, last_round])
	for i in range(1, 4):
		print("%s: %d, %s" % [OUTCOMES[i], outcomes[i], _interval(outcomes[i], matches)])
	var decided := outcomes[1] + outcomes[2]
	print("Xanh thắng, bỏ trận hòa: %d/%d, %s" % [outcomes[1], decided, _interval(outcomes[1], decided)])
	for i in 3:
		print("Kết thúc do %s: %d (%.0f%%)" % [WAYS[i], ways[i], 100.0 * ways[i] / matches])
	print("Số lượt: %s; quá 34 lượt: %d; dưới 20 lượt: %d" % [_spread(turns),
		turns.filter(func(count: float) -> bool: return count > 34).size(), turns.filter(func(count: float) -> bool: return count < 20).size()])
	print("Chuỗi lượt dài nhất không ai mất gì: %s; quá 4: %d trận" % [_spread(spells),
		spells.filter(func(count: float) -> bool: return count > 4).size()])
	print("Máy đầu tiên mất ở lượt: %s" % _spread(first))
	print("Mỗi lượt kéo máy: %s mét" % _spread(hauls))
	print("Phát căn trúng máy: %d; né hoặc đỡ được %d (%.0f%%), máy còn đứng %d (%.0f%%)" % [aimed,
		saved, 100.0 * saved / maxi(aimed, 1), lived, 100.0 * lived / maxi(aimed, 1)])
	print("Máy chưa bị thương nặng mà né hoặc đỡ được: %d, sau đó còn đứng %d (%.0f%%)" % [healthy, stood, 100.0 * stood / maxi(healthy, 1)])
	print("Phát làm máy mất độ bền: %d; phát làm thành mất độ bền: %d" % [hurts, siege])
	var shots := used.reduce(func(total: int, count: int) -> int: return total + count, 0) as int
	for i in SHELLS.size():
		print("Đạn %s: %d (%.1f%%)" % [SHELLS[i], used[i], 100.0 * used[i] / shots])
	print("Tổng số phát: %d, ra ngoài bản đồ: %d" % [shots, out])
	for i in 4:
		print("Máy bị hạ, %s: %d" % [CAUSES[i], causes[i]])
	print("Trong đó bắn hạ máy phe mình: %d" % friendly)
	print("Phát có đào hố: %d; số vòng đất trượt: %s" % [sweeps.size(), _spread(sweeps)])
	for rate: float in [90.0, 150.0]:
		var limit := rate * ShotDirector.SETTLE_TIME
		var late := sweeps.filter(func(count: float) -> bool: return count > limit).size()
		print("Cần quá %d vòng (6 giây ở %d vòng/giây): %d (%.1f%%)" % [limit, rate, late, 100.0 * late / sweeps.size()])
	var late := seconds.filter(func(time: float) -> bool: return time >= ShotDirector.SETTLE_TIME - FRAME / 2.0).size()
	print("Chiếu từng khung: yên sau %s giây; chạm mốc 6 giây: %d" % [_spread(seconds), late])
	print("Lần tính lâu nhất: lúc chạm %.0f ms, lúc cho đất yên %.0f ms" % [impact_ms, settle_ms])


## Khoảng tin cậy 95% theo Wilson.
func _interval(count: int, total: int) -> String:
	var p := float(count) / total
	var z2 := 1.96 * 1.96
	var middle := (p + z2 / (2.0 * total)) / (1.0 + z2 / total)
	var half := 1.96 * sqrt(p * (1.0 - p) / total + z2 / (4.0 * total * total)) / (1.0 + z2 / total)
	return "%.1f%% (95%%: %.1f–%.1f%%)" % [100.0 * p, 100.0 * maxf(0.0, middle - half), 100.0 * (middle + half)]


func _spread(values: Array[float]) -> String:
	var sorted := values.duplicate()
	sorted.sort()
	return "ít nhất %.1f, giữa %.1f, 95%% dưới %.1f, nhiều nhất %.1f" % [sorted[0], sorted[sorted.size() / 2],
		sorted[int(sorted.size() * 0.95)], sorted[-1]]
