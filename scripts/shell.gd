class_name Shell
extends RefCounted
## Một loại đạn: tên, khối lượng, sức cản và tác dụng khi rơi.

enum Kind { STONE_100, STONE_40, LIGHT, BOLT, STONE_200 }

var kind: Kind
var label: String
var mass: float
## Hệ số k đưa thẳng vào Ballistics.fly().
var drag_k: float
var direct_damage: float
## Trừ vào độ bền của thành; 0 là không hại được thành.
var castle_damage := 0.0
var digs: bool
var smokes: bool


static func make(shell_kind: Kind, c: Tuning) -> Shell:
	var s := Shell.new()
	s.kind = shell_kind
	match shell_kind:
		Kind.STONE_100:
			s._set_ball("Đá 100", c.stone_mass, c.stone_density, c.stone_cd, c)
			s.direct_damage = c.stone_damage
			s.castle_damage = c.stone_castle_damage
			s.digs = true
		Kind.STONE_200:
			s._set_ball("Đá 200", c.stone_big_mass, c.stone_density, c.stone_cd, c)
			s.direct_damage = c.stone_damage
			s.castle_damage = c.stone_big_castle_damage
			s.digs = true
		Kind.STONE_40:
			s._set_ball("Đá 40", c.stone_small_mass, c.stone_density, c.stone_cd, c)
			s.direct_damage = c.stone_damage
			s.digs = true
		Kind.LIGHT:
			s._set_ball("Nhẹ", c.light_mass, c.light_density, c.light_cd, c)
			s.direct_damage = c.light_damage
			s.smokes = true
		Kind.BOLT:
			s.label = "Mũi tên"
			s.mass = c.bolt_mass
			s.drag_k = 0.5 * c.air_density * c.bolt_cd * c.bolt_area / c.bolt_mass
			s.direct_damage = c.bolt_damage
	return s


## Đạn tròn: tiết diện suy ra từ khối lượng và khối lượng riêng.
func _set_ball(name: String, ball_mass: float, density: float, cd: float, c: Tuning) -> void:
	label = name
	mass = ball_mass
	drag_k = Ballistics.drag_k(ball_mass, density, cd, c.air_density)
