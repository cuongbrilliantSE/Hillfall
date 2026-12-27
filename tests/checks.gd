class_name Checks
extends RefCounted

var count := 0
var failures := PackedStringArray()


func ok(cond: bool, label: String) -> void:
	count += 1
	if not cond:
		failures.append(label)


func near(actual: float, expected: float, tolerance: float, label: String) -> void:
	ok(absf(actual - expected) <= tolerance,
		"%s: được %f, cần %f ± %f" % [label, actual, expected, tolerance])
