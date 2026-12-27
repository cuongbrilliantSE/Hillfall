extends SceneTree
## Chạy mọi hàm test_* trong tests/test_*.gd. Tham số sau "--" lọc theo tên file.
## Tham số thứ hai "phần/số phần" (ví dụ 1/4) chỉ chạy một phần các hàm, chia đều theo thứ tự.


func _initialize() -> void:
	# Đợi khung hình đầu, nếu không cảnh thêm vào sẽ chưa chạy _ready.
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var only := args[0] if args.size() > 0 else ""
	var part := 1
	var parts := 1
	if args.size() > 1:
		part = args[1].get_slice("/", 0).to_int()
		parts = args[1].get_slice("/", 1).to_int()
	if parts < 1 or part < 1 or part > parts:
		print("Phần chạy không hợp lệ: ", args[1])
		print("PASS 0, FAIL 1")
		quit(1)
		return
	var found := 0
	var passed := 0
	var failed := 0
	for file in DirAccess.get_files_at("res://tests"):
		if not (file.begins_with("test_") and file.ends_with(".gd")) or (only != "" and only not in file):
			continue
		var script: GDScript = load("res://tests/" + file)
		if script == null or not script.can_instantiate():
			print("  TRƯỢT ", file, ": không nạp được")
			failed += 1
			continue
		var suite: Object = script.new()
		for method in script.get_script_method_list():
			if not method.name.begins_with("test_"):
				continue
			found += 1
			if (found - 1) % parts != part - 1:
				continue
			var checks := Checks.new()
			@warning_ignore("redundant_await")
			await suite.call(method.name, checks)
			if checks.count == 0:
				checks.failures.append("không kiểm tra gì")
			if checks.failures.is_empty():
				passed += 1
			else:
				failed += 1
				for failure in checks.failures:
					print("  TRƯỢT %s.%s: %s" % [file, method.name, failure])
	# Một phần có thể không nhận hàm nào, miễn là file vẫn có kiểm thử.
	if found + failed == 0:
		print("Không tìm thấy kiểm thử nào")
		failed = 1
	# Máy trộn tiếng trả các bản đang phát sau khi loa đã dừng.
	for i in 8:
		OS.delay_msec(20)
		await process_frame
	print("PASS %d, FAIL %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
