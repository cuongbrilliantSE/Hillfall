extends RefCounted


func test_config_loads(t: Checks) -> void:
	var c: Tuning = load("res://config/tuning.tres")
	t.near(c.counterweight_max, 10000.0, 0.001, "đối trọng tối đa")
	t.near(c.time_step, 1.0 / 120.0, 1e-6, "bước tính")
