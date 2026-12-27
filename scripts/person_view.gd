class_name PersonView
extends Node3D
## Một người có bộ xương, tạo dáng bằng mã: cho biết hông, cổ, tay, chân ở đâu thì đầu gối và khuỷu
## tay tự gập. Hệ của người: z ra trước, y lên, x sang trái; gốc ở mặt đất giữa hai chân.
## Tay và chân viết theo thứ tự [phải, trái]. Việc của từng người do nơi dùng quyết định.

## Dáng: kíp máy để đầu trần, đội mũ, choàng vai; dân làng là phụ nữ, nông dân, thợ, trẻ con.
const LOOKS := 7
## Một bước đi thường, mét.
const STEP := 0.62

## Số đo phải khớp tools/blender/people.py.
const HIP := Vector3(0, 0.93, 0)
const NECK := Vector3(0, 1.47, 0)
const WAIST_UP := 0.25
const CHEST_UP := 0.29
const THIGH := 0.43
const SHIN := 0.40
const HIP_SIDE := 0.095
const HIP_DROP := 0.03
const ANKLE := 0.07
const UPPER_ARM := 0.29
const FOREARM := 0.35
const SHOULDER_SIDE := 0.19
const SHOULDER_DROP := 0.085
## Gót nhấc lên thì bàn chân quay quanh chỗ này, cách cổ chân về trước.
const BALL := 0.13
## Chân, tay duỗi hết cỡ còn chừng này phần, để khớp không khựng lại.
const LEG_REACH := (THIGH + SHIN) * 0.995
const ARM_REACH := (UPPER_ARM + FOREARM) * 0.995
const BONES: Array[StringName] = [&"Hips", &"Chest", &"Head", &"SkirtFront", &"SkirtBack", &"ArmR", &"ForearmR",
	&"ArmL", &"ForearmL", &"ThighR", &"ShinR", &"FootR", &"ThighL", &"ShinL", &"FootL"]
## Tà áo dài chừng này từ hông, để ngồi thấp thì tà sau trải ra chứ không cắm xuống đất.
const SKIRT := 0.47

## Đứng nghỉ. Khóa không có trong dáng thì lấy ở đây:
## hip, neck: hông và gốc cổ; hands: giữa hai lòng bàn tay; feet: đất dưới hai cổ chân;
## nod: cúi đầu, look: quay đầu sang trái; twist: ngực, turn: hông quay sang trái;
## toes: chúi mũi bàn chân, heading: bàn chân quay sang trái; knees: đầu gối mở ra hai bên.
const STAND := {"hip": Vector3(0, 0.915, 0), "neck": Vector3(0, 1.455, 0.01),
	"hands": [Vector3(-0.27, 0.80, 0.07), Vector3(0.27, 0.80, 0.07)],
	"feet": [Vector3(-0.13, 0, -0.02), Vector3(0.13, 0, 0.05)],
	"nod": 0.0, "look": 0.0, "twist": 0.0, "turn": 0.0, "toes": [0.0, 0.0], "heading": [-0.2, 0.2], "knees": 0.12}

static var _sashes: Dictionary[MachineState.Side, StandardMaterial3D] = {}

var skeleton: Skeleton3D

var _near: MeshInstance3D
var _far: MeshInstance3D
var _bones := PackedInt32Array()


## `look` từ 0 tới LOOKS - 1; dải vải đeo chéo mang màu phe `side`.
func setup(look: int, side: MachineState.Side) -> void:
	var model := ModelLibrary.instance("person")
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	for bone in BONES:
		_bones.append(skeleton.find_bone(bone))
	for mesh: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		if mesh.name == "Near%d" % look:
			_near = mesh
		elif mesh.name == "Far%d" % look:
			_far = mesh
		else:
			mesh.free()
	for mesh: MeshInstance3D in [_near, _far]:
		mesh.set_surface_override_material(0, Surfaces.material(&"cloth"))
		mesh.set_surface_override_material(1, _sash(side))
		# Tay với và lúc cúi ra ngoài hộp bao của lưới đứng nghỉ.
		mesh.extra_cull_margin = 0.6
	set_far(false)
	show_pose(STAND)


## Nhìn từ xa thì hiện bản nhẹ.
func set_far(far: bool) -> void:
	_near.visible = not far
	_far.visible = far


## Tạo dáng theo `pose`, các khóa như STAND.
func show_pose(pose: Dictionary) -> void:
	var hip: Vector3 = pose.get("hip", STAND.hip)
	var neck: Vector3 = pose.get("neck", STAND.neck)
	var hands: Array = pose.get("hands", STAND.hands)
	var feet: Array = pose.get("feet", STAND.feet)
	var toes: Array = pose.get("toes", STAND.toes)
	var heading: Array = pose.get("heading", STAND.heading)
	var turn: float = pose.get("turn", 0.0)
	var twist: float = pose.get("twist", 0.0)
	var knees: float = pose.get("knees", 0.12)

	# Thân: hông ngả một phần, lưng cong nhẹ ở giữa.
	var lean := (neck - hip).normalized()
	var bend := lean.z * clampf(1.4 - lean.y, 0.0, 1.0)
	var pelvis_up := Vector3(lean.x * 0.4, lean.y + 0.35, lean.z * 0.8).normalized()
	var pelvis_x := Vector3(cos(turn), 0, -sin(turn))
	pelvis_x = (pelvis_x - pelvis_up * pelvis_x.dot(pelvis_up)).normalized()
	var pelvis_z := pelvis_x.cross(pelvis_up)
	var side := pelvis_x * HIP_SIDE

	# Hai bàn chân ở đúng chỗ của nó; chân không với tới thì hông hạ xuống.
	var foot_right := Basis(Vector3.UP, heading[0]) * Basis(Vector3.RIGHT, toes[0])
	var foot_left := Basis(Vector3.UP, heading[1]) * Basis(Vector3.RIGHT, toes[1])
	var ankle_right := _ankle(feet[0], foot_right, heading[0])
	var ankle_left := _ankle(feet[1], foot_left, heading[1])
	hip.y = minf(hip.y, minf(_highest(hip - side, ankle_right), _highest(hip + side, ankle_left)))
	var joint_right := hip - side - Vector3(0, HIP_DROP, 0)
	var joint_left := hip + side - Vector3(0, HIP_DROP, 0)

	var waist := hip + (lean + pelvis_up * 0.6 - pelvis_z * bend * 0.35).normalized() * WAIST_UP
	var chest_up := (hip + lean * (WAIST_UP + CHEST_UP) - waist).normalized()
	var chest_x := Vector3(cos(twist), 0, -sin(twist))
	chest_x = (chest_x - chest_up * chest_x.dot(chest_up)).normalized()
	var chest_z := chest_x.cross(chest_up)
	var top := waist + chest_up * CHEST_UP
	_set_bone(0, pelvis_x, pelvis_up, pelvis_z, hip)
	_set_bone(1, chest_x, chest_up, chest_z, waist)
	var head_up := (chest_up + Vector3.UP * 1.4).normalized()
	var head := Basis(Vector3.UP, pose.get("look", 0.0) as float) * Basis(Vector3.RIGHT, pose.get("nod", 0.0) as float)
	head = Basis(Quaternion(Vector3.UP, head_up)) * head
	_set_bone(2, head.x, head.y, head.z, top)

	# Tay.
	var shoulders := top - chest_up * SHOULDER_DROP
	_limb(5, shoulders - chest_x * SHOULDER_SIDE, hands[0], UPPER_ARM, FOREARM, ARM_REACH,
		-chest_x * 0.5 - chest_up * 0.6 - chest_z * 0.7, 1.0)
	_limb(7, shoulders + chest_x * SHOULDER_SIDE, hands[1], UPPER_ARM, FOREARM, ARM_REACH,
		chest_x * 0.5 - chest_up * 0.6 - chest_z * 0.7, 1.0)

	# Chân, và hai tà áo theo đùi đưa ra trước nhất, ra sau nhất.
	var thigh_right := _limb(9, joint_right, ankle_right, THIGH, SHIN, LEG_REACH, foot_right.z * Vector3(1, 0, 1) - pelvis_x * knees + Vector3.UP * 0.2, -1.0)
	var thigh_left := _limb(12, joint_left, ankle_left, THIGH, SHIN, LEG_REACH, foot_left.z * Vector3(1, 0, 1) + pelvis_x * knees + Vector3.UP * 0.2, -1.0)
	_set_bone(11, foot_right.x, foot_right.z, -foot_right.y, ankle_right)
	_set_bone(14, foot_left.x, foot_left.z, -foot_left.y, ankle_left)
	var swing_right := atan2(thigh_right.dot(pelvis_z), -thigh_right.dot(pelvis_up))
	var swing_left := atan2(thigh_left.dot(pelvis_z), -thigh_left.dot(pelvis_up))
	_skirt(3, pelvis_x, pelvis_up, pelvis_z, hip, maxf(maxf(swing_right, swing_left), 0.0))
	# Tà sau buông thẳng xuống khi người cúi; ngồi thấp thì trải ra đất.
	var stoop := atan2(pelvis_up.z, pelvis_up.y)
	var clear := (hip.y - 0.04) / SKIRT
	var back := minf(minf(swing_right, swing_left), stoop * 0.7)
	if clear < 1.0:
		back = minf(back, stoop - acos(maxf(clear, 0.0)))
	_skirt(4, pelvis_x, pelvis_up, pelvis_z, hip, back)


## Dáng bước đi sau khi đã đi `distance` mét về trước; chân trụ đứng yên trên đất nếu người tiến đều.
static func walk_pose(distance: float, carrying: bool) -> Dictionary:
	return gait(distance / STEP, STEP, carrying)


## Dáng bước ở nhịp `phase` (mỗi bước chân là 1; bước 0 chân phải đưa), mỗi bước dài `stride` mét.
## `run` từ 0 (đi) tới 1 (chạy).
static func gait(phase: float, stride: float, carrying: bool, run := 0.0) -> Dictionary:
	var part := phase - floorf(phase)
	var right_swings := posmod(floori(phase), 2) == 0
	# Chân đưa đi từ nửa bước sau tới nửa bước trước; chân trụ lùi đều so với thân.
	var ahead := swing_share(part)
	var swing := Vector3(0, foot_lift(part, run), stride * (2.0 * ahead - part - 0.5))
	var stand := Vector3(0, 0, stride * (0.5 - part))
	var wave := cos(PI * phase)
	var size := clampf(stride / STEP, 0.0, 1.4)
	var sway := sin(PI * phase) * 0.022 * size
	var pose := {
		"hip": Vector3(sway, 0.893 + 0.012 * cos(TAU * phase) - 0.03 * run, 0.02 * run),
		"neck": Vector3(sway * 0.4, 1.43 - 0.03 * run, 0.05 + 0.14 * run),
		"turn": -0.10 * wave * size, "twist": 0.13 * wave * size, "nod": 0.03 - 0.1 * run, "look": 0.0, "knees": 0.05,
		"toes": [swing_pitch(part), stand_pitch(part)] if right_swings else [stand_pitch(part), swing_pitch(part)],
		"heading": [-0.08, 0.08],
	}
	swing.x = -0.09 if right_swings else 0.09
	stand.x = -swing.x
	pose.feet = [swing, stand] if right_swings else [stand, swing]
	if carrying:
		pose.neck = Vector3(sway * 0.4, 1.435, -0.045)
		pose.nod = 0.1
		var bob := 0.012 * cos(TAU * phase)
		pose.hands = [Vector3(-0.2, 0.96 + bob, 0.34), Vector3(0.2, 0.96 + bob, 0.34)]
		return pose
	# Tay đánh ngược với chân cùng bên.
	var reach := wave * lerpf(0.17, 0.2, run) * size
	var height := lerpf(0.82, 0.98, run)
	pose.hands = [Vector3(-0.27 + 0.05 * run, height + maxf(reach, 0.0) * 0.6, 0.07 + 0.17 * run + reach),
		Vector3(0.27 - 0.05 * run, height + maxf(-reach, 0.0) * 0.6, 0.07 + 0.17 * run - reach)]
	return pose


## Trong một bước (0 tới 1), chân đưa đã đi được mấy phần quãng của nó; hai đầu cả hai chân cùng chạm đất.
static func swing_share(part: float) -> float:
	return smoothstep(0.06, 0.94, part)


static func foot_lift(part: float, run: float) -> float:
	var up := sin(PI * clampf((part - 0.06) / 0.88, 0.0, 1.0))
	return up * up * lerpf(0.09, 0.2, run)


## Bàn chân đưa: vừa rời đất còn chúi mũi, sắp chạm thì hơi vểnh lên.
static func swing_pitch(part: float) -> float:
	return lerpf(0.55, 0.0, smoothstep(0.0, 0.55, part)) - 0.22 * sin(PI * clampf((part - 0.45) / 0.55, 0.0, 1.0))


## Chân trụ nhấc gót khi thân đã vượt qua.
static func stand_pitch(part: float) -> float:
	return 0.55 * smoothstep(0.45, 1.0, part)


## Dáng ở giữa `from` (0) và `to` (1). Mọi khóa của `to` phải có trong STAND.
static func mix(from: Dictionary, to: Dictionary, part: float) -> Dictionary:
	if part >= 1.0:
		return to
	if part <= 0.0:
		return from
	var result := {}
	for key: String in STAND:
		var a: Variant = from.get(key, STAND[key])
		var b: Variant = to.get(key, STAND[key])
		result[key] = [lerp(a[0], b[0], part), lerp(a[1], b[1], part)] if a is Array else lerp(a, b, part)
	return result


func _set_bone(i: int, x: Vector3, y: Vector3, z: Vector3, at: Vector3) -> void:
	skeleton.set_bone_pose(_bones[i], Transform3D(x, y, z, at))


## Cổ chân của bàn chân có đất ở `sole`. Gót nhấc thì mũi bàn chân vẫn ở nguyên chỗ.
func _ankle(sole: Vector3, foot: Basis, heading: float) -> Vector3:
	var ball := Vector3(sin(heading), 0, cos(heading)) * BALL
	return sole + ball + foot * Vector3(0, ANKLE, -BALL)


## Hông cao nhất mà chân ở `ankle` còn với tới.
func _highest(joint: Vector3, ankle: Vector3) -> float:
	var x := joint.x - ankle.x
	var z := joint.z - ankle.z
	return ankle.y + sqrt(maxf(LEG_REACH * LEG_REACH - x * x - z * z, 0.01)) + HIP_DROP


## Hai đoạn chi từ `root` tới `goal`, khớp giữa gập về phía `hint`. `flip` là 1 nếu trục Z của xương
## nằm về phía gập, -1 nếu ngược lại. Trả hướng của đoạn trên.
func _limb(bone: int, root: Vector3, goal: Vector3, upper: float, lower: float, reach: float, hint: Vector3, flip: float) -> Vector3:
	var way := goal - root
	var distance := clampf(way.length(), 0.12, reach)
	way = way.normalized()
	var along := (upper * upper - lower * lower + distance * distance) / (2.0 * distance)
	var out := (hint - way * hint.dot(way)).normalized()
	var high := sqrt(maxf(upper * upper - along * along, 0.0))
	var first := (way * along + out * high) / upper
	var second := (way * (distance - along) - out * high) / lower
	var axis := way.cross(out) * flip
	_set_bone(bone, axis, first, axis.cross(first), root)
	_set_bone(bone + 1, axis, second, axis.cross(second), root + first * upper)
	return first


func _skirt(bone: int, x: Vector3, up: Vector3, front: Vector3, at: Vector3, swing: float) -> void:
	var down := front * sin(swing) - up * cos(swing)
	_set_bone(bone, x, down, x.cross(down), at)


func _sash(side: MachineState.Side) -> StandardMaterial3D:
	if side not in _sashes:
		_sashes[side] = Surfaces.material(&"cloth").duplicate()
		_sashes[side].albedo_color = BoardView.PENNANTS[side]
	return _sashes[side]
