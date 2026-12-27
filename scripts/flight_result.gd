class_name FlightResult
extends RefCounted
## Kết quả một đường bay: mỗi bước tính một điểm, điểm cuối là chỗ dừng.

enum Outcome { GROUND, OUT_OF_MAP, TIMEOUT, MACHINE }

var outcome := Outcome.TIMEOUT
var points := PackedVector3Array()
## Tốc độ ở cuối mỗi bước, và chỗ bước cuối sẽ tới nếu không bị đất chặn; để xét lại va chạm với máy đang né.
var velocities := PackedVector3Array()
var beyond := Vector3.ZERO
var end_position := Vector3.ZERO
var end_velocity := Vector3.ZERO
var time := 0.0
## Vị trí trong danh sách hộp của máy bị trúng; -1 nếu không trúng máy nào.
var hit_index := -1
