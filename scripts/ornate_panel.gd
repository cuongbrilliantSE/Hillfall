class_name OrnatePanel
extends PanelContainer
## Khung nâu sẫm viền đồng, bốn góc có chấm thoi.


func _draw() -> void:
	Ornament.corners(self, Rect2(Vector2.ZERO, size))
