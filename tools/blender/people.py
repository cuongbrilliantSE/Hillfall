"""Người: áo dài thắt lưng, xà cạp, ủng; các dáng chung một bộ xương, mỗi dáng một bản đủ và một bản nhẹ.
Kèm đồ nghề của dân làng (mô hình "tools").

Dùng qua build_models.py. Số đo ở đây viết theo hệ của người trong Godot: x sang trái người, y lên,
z ra trước, gốc ở mặt đất giữa hai chân; lúc ghi lưới mới đổi sang trục của Blender.
Các xương không nối cha con: PersonView tính sẵn tư thế của từng xương trong hệ của người.
"""

import math

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from machines import ray_directions

# Độ sáng trung bình (tuyến tính) của ảnh vải; chia đi để màu viết ở đây là màu nhìn thấy.
CLOTH_LEVEL = 0.47
UV_PER_METRE = 1.5
SHARP_DEG = 55.0
SHADE = 0.6
RAY_REACH = 0.35

HIP, CHEST, NECK = 0.93, 1.18, 1.47
SHOULDER = Vector((0.19, 1.385, 0))
ARM_DOWN = Vector((0.2, -1, 0)).normalized()
UPPER_ARM, PALM = 0.29, 0.64
THIGH_X, THIGH_Y, KNEE_Y, ANKLE_Y = 0.095, 0.90, 0.47, 0.07

BOOT = "2f261d"
BELT = "3d2b1b"
EYE = "1c1511"

# Mỗi dáng: màu áo, màu mũ hay khăn, quần, tóc, da; và những thứ mang trên người. Ba dáng đầu là kíp máy, đeo
# dải vải chéo màu phe; bốn dáng sau là dân làng, chỉ một chút màu phe ở "touch".
LOOKS = (
    {"body": "6f665a", "dark": "4a4238", "leg": "574c40", "hair": "5a3d28", "skin": "a67c60", "beard": True},
    {"body": "5e5b54", "dark": "3d3a35", "leg": "4a4136", "hair": "46352a", "skin": "9d7359", "beard": True, "cap": True},
    {"body": "5e4b38", "dark": "3b342c", "leg": "4d453b", "hair": "9a9084", "skin": "a98067", "beard": True, "cowl": True},
    # Phụ nữ: váy xòe, khăn trùm rủ xuống vai, tạp dề.
    {"body": "6a5a5c", "dark": "cdbf9f", "leg": "4a4138", "hair": "4a3322", "skin": "b08a6e", "gown": True, "touch": "belt"},
    # Nông dân: nón rơm rộng vành.
    {"body": "77694c", "dark": "a8905a", "leg": "554b3c", "hair": "6a5136", "skin": "9d7050", "beard": True, "straw": True, "touch": "scarf"},
    # Thợ: vai rộng, đầu trần, áo ngắn, tạp dề da từ ngực xuống quá gối.
    {"body": "8a8069", "dark": "4b3322", "leg": "3f3a34", "hair": "2f241c", "skin": "a3785a", "beard": True, "smock": True,
        "broad": 1.2, "hem": 0.66, "touch": "scarf"},
    # Trẻ con: đầu to, áo ngắn, mũ trùm nhọn. Game thu nhỏ cả người.
    {"body": "7d6a4f", "dark": "84543a", "leg": "5a5146", "hair": "6b4c2e", "skin": "b58c6d", "hood": True, "hem": 0.64,
        "head": 1.26, "touch": "scarf"},
)

# Thân áo: (cao, nửa bề ngang, nửa bề dày).
TORSO = ((0.98, 0.160, 0.124), (1.06, 0.152, 0.116), (1.15, 0.161, 0.119), (1.25, 0.177, 0.127), (1.33, 0.185, 0.125),
    (1.395, 0.176, 0.112), (1.44, 0.126, 0.088), (1.475, 0.070, 0.068))


def linear(tone):
    values = (int(tone[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    return Vector(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in values)


def ease(low, high, value):
    share = min(1.0, max(0.0, (value - low) / (high - low)))
    return share * share * (3 - 2 * share)


def torso_size(y):
    """Nửa bề ngang và nửa bề dày của thân áo ở độ cao `y`."""
    for low, high in zip(TORSO, TORSO[1:]):
        if y <= high[0]:
            share = max(0.0, (y - low[0]) / (high[0] - low[0]))
            return low[1] + (high[1] - low[1]) * share, low[2] + (high[2] - low[2]) * share
    return TORSO[-1][1:]


def torso_weight(y):
    chest = ease(1.0, 1.3, y)
    return {"Hips": 1 - chest, "Chest": chest}


class Body:
    """Một lưới: điểm, màu và phần theo từng xương nằm ở đỉnh."""

    def __init__(self, light):
        self.light = light
        self.points, self.colors, self.weights = [], [], []
        self.faces, self.uvs, self.sash = [], [], []

    def loft(self, rings, color, weight, caps=(True, True), sash=False, keep=None):
        """Bọc mặt qua các vòng (tâm, trục ngang, trục dọc vòng). `color`, `weight` là một giá trị hoặc
        hàm của (số vòng, góc quanh vòng). Bản nhẹ chỉ giữ các vòng `keep`."""
        if self.light:
            rings = [(i, rings[i]) for i in (keep or (0, len(rings) // 2, -1))]
        else:
            rings = list(enumerate(rings))
        first, n = len(self.points), len(rings[0][1])
        along = [0.0]
        for (_, a), (_, b) in zip(rings, rings[1:]):
            along.append(along[-1] + (sum(b, Vector()) - sum(a, Vector())).length / n)
        around = max(sum((ring[k] - ring[k - 1]).length for k in range(n)) for _, ring in rings)
        for number, ring in rings:
            for k, point in enumerate(ring):
                turn = math.tau * k / n
                self.points.append(Vector(point))
                self.colors.append(Vector(color(number, turn) if callable(color) else color))
                self.weights.append(weight(number, turn) if callable(weight) else weight)
        for i in range(len(rings) - 1):
            for k in range(n):
                j = (k + 1) % n
                a, b = first + i * n, first + (i + 1) * n
                self.faces.append((a + k, a + j, b + j, b + k))
                self.uvs.append([(u * around / n * UV_PER_METRE, v * UV_PER_METRE)
                    for u, v in ((k, along[i]), (k + 1, along[i]), (k + 1, along[i + 1]), (k, along[i + 1]))])
                self.sash.append(sash)
        for end, wanted in zip((0, len(rings) - 1), caps):
            if wanted:
                corners = [first + end * n + k for k in range(n)]
                self.faces.append(corners if end else corners[::-1])
                self.uvs.append([(p.x * UV_PER_METRE, p.z * UV_PER_METRE) for p in (self.points[c] for c in self.faces[-1])])
                self.sash.append(sash)

    def patch(self, corners, color, weight):
        """Một mặt lẻ."""
        first = len(self.points)
        for corner in corners:
            self.points.append(Vector(corner))
            self.colors.append(Vector(color))
            self.weights.append(weight)
        self.faces.append(list(range(first, first + len(corners))))
        self.uvs.append([(c[0] * UV_PER_METRE, c[1] * UV_PER_METRE) for c in corners])
        self.sash.append(False)

    def triangles(self):
        return sum(len(face) - 2 for face in self.faces)

    def ring(self, center, half_x, half_z, sides, far_sides=4, up=(0, 1, 0), wave=0.0, waves=5):
        """Vòng bầu dục vuông góc với `up`; `wave` làm gấu áo lượn."""
        up = Vector(up).normalized()
        front = Vector((0, 0, 1)) - up * up.z
        front = front.normalized() if front.length > 0.05 else Vector((0, 1, 0))
        side = up.cross(front)
        n = far_sides if self.light else sides
        half_turn = math.pi / n if self.light else 0.0
        result = []
        for k in range(n):
            turn = math.tau * k / n
            size = 1.0 if self.light else 1 + wave * math.sin(turn * waves + 0.6)
            result.append(Vector(center) + (side * math.cos(turn + half_turn) * half_x + front * math.sin(turn + half_turn) * half_z) * size)
        return result


def skirt_weight(share):
    """Tà áo: `share` phần theo hai xương tà, trước và sau chia theo góc."""
    def weight(turn):
        front = ease(-0.75, 0.75, math.sin(turn))
        return {"Hips": 1 - share, "SkirtFront": share * front, "SkirtBack": share * (1 - front)}
    return weight


def hem_weight(turn):
    """Gấu váy dài theo hai cẳng chân, nên ngồi thì rủ từ gối xuống."""
    left = ease(-0.9, 0.9, math.cos(turn))
    return {"ShinL": left, "ShinR": 1 - left}


def dress(body, look):
    color, gown = linear(look["body"]), look.get("gown", False)
    folds = lambda turn, deep: 1 - deep * (0.5 + 0.5 * math.sin(turn * 5 + 0.6 + math.pi))
    body.loft([body.ring((0, y, 0), a, b, 12, 6) for y, a, b in TORSO],
        lambda i, turn: color * folds(turn * 0.8, 0.12), lambda i, turn: torso_weight(TORSO[i][0]), caps=(False, False), keep=(0, 4, 7))
    # Tà áo tới gối (dáng nữ thì gần chạm đất), gấu lật vào trong một chút.
    hem = 0.13 if gown else look.get("hem", 0.50)
    flare = 1.3 if gown else 1.0
    tail = ((1.03, 0.157, 0.121, 0.0), (0.92, 0.190, 0.150, 0.45), (0.52 if gown else (hem + 0.92) * 0.5, 0.228 * (flare + 1) * 0.5, 0.188 * (flare + 1) * 0.5, 0.95),
        (hem, 0.262 * flare, (0.225 if gown else 0.20) * flare, 1.0), (hem + 0.015, 0.21 * flare, 0.185 * flare, 1.0))
    body.loft([body.ring((0, y, 0), a, b, 12, 6, wave=0.055 * i / 3) for i, (y, a, b, _) in enumerate(tail)],
        lambda i, turn: color * folds(turn, 0.10 + 0.08 * i) * (0.45 if i == 4 else 0.82 if i == 3 else 1.0),
        lambda i, turn: hem_weight(turn) if gown and i > 2 else skirt_weight(tail[i][3])(turn), caps=(False, False), keep=(0, 2, 3))
    leather = linear(BELT)
    if look.get("touch") == "belt":
        # Đai vải màu phe thay cho thắt lưng da.
        body.loft([body.ring((0, y, 0), a, b, 12, 6) for y, a, b in ((1.02, 0.176, 0.140), (1.10, 0.170, 0.134))],
            (1, 1, 1), torso_weight(1.05), caps=(False, False), sash=True)
    elif look.get("touch"):
        if not body.light and not look.get("smock"):
            body.loft([body.ring((0, y, 0), a, b, 12) for y, a, b in ((1.035, 0.168, 0.132), (1.085, 0.166, 0.130))],
                leather, torso_weight(1.05), caps=(False, False))
    elif not body.light:
        body.loft([body.ring((0, y, 0), a, b, 12) for y, a, b in ((1.035, 0.168, 0.132), (1.085, 0.166, 0.130), (1.088, 0.154, 0.118))],
            leather, torso_weight(1.05), caps=(False, False))
        # Khóa, đầu thắt lưng thả xuống và túi bên hông.
        body.patch([(-0.022, 1.035, 0.137), (0.022, 1.035, 0.137), (0.022, 1.085, 0.135), (-0.022, 1.085, 0.135)], linear("8a7a55"), torso_weight(1.05))
        body.patch([(0.028, 0.90, 0.166), (0.055, 0.90, 0.164), (0.05, 1.06, 0.134), (0.025, 1.06, 0.135)], leather, skirt_weight(0.4)(math.pi / 2))
        body.loft([body.ring((0.165, y, 0.06), a, b, 6) for y, a, b in ((0.90, 0.02, 0.03), (0.92, 0.042, 0.055), (0.98, 0.045, 0.058), (1.03, 0.022, 0.035))],
            linear("4a3523"), {"Hips": 1.0})
    if look.get("cowl"):
        dark = linear(look["dark"])
        cape = ((1.30, 0.236, 0.164), (1.37, 0.224, 0.156), (1.44, 0.142, 0.114), (1.50, 0.080, 0.080))
        body.loft([body.ring((0, y, -0.008), a, b, 10, 5, wave=0.05 if i == 0 else 0.0) for i, (y, a, b) in enumerate(cape)],
            dark, {"Chest": 1.0}, caps=(False, False), keep=(0, 2, 3))
        if not body.light:
            # Mũ trùm lật ra sau gáy.
            body.loft([body.ring((0, y, z), a, b, 5, up=(0, 1, -0.6)) for y, z, a, b in ((1.37, -0.135, 0.04, 0.02), (1.44, -0.115, 0.078, 0.042), (1.50, -0.08, 0.05, 0.02))],
                dark, {"Chest": 1.0})
    if look.get("smock"):
        # Tạp dề da, cả bản nhẹ cũng có vì nó làm nên dáng.
        hide = linear(look["dark"])
        rows = ((1.37, 0.095, 0.142, 0.018, 0.0), (1.25, 0.125, 0.152, 0.026, 0.0), (1.10, 0.140, 0.150, 0.036, 0.0), (0.92, 0.165, 0.180, 0.045, 0.45),
            (0.72, 0.195, 0.222, 0.055, 0.9), (0.42, 0.215, 0.240, 0.055, 1.0))
        for (y1, a1, z1, back1, s1), (y0, a0, z0, back0, s0) in zip(rows, rows[1:]):
            for side in (-1, 1):
                corners = [(side * a0, y0, z0 - back0), (0, y0, z0 + 0.012), (0, y1, z1 + 0.012), (side * a1, y1, z1 - back1)]
                body.patch(corners if side < 0 else corners[::-1], hide * (0.92 if side < 0 else 1.0), torso_weight(y0))
                shares = (s0, s0, s1, s1) if side < 0 else (s1, s1, s0, s0)
                heights = (y0, y0, y1, y1) if side < 0 else (y1, y1, y0, y0)
                for back, (share, y) in enumerate(zip(shares, heights)):
                    body.weights[back - 4] = skirt_weight(share)(math.pi / 2) if share > 0 else torso_weight(y)
    if gown and not body.light:
        # Tạp dề.
        apron = linear("8c8371")
        for (y0, z0, a0, s0), (y1, z1, a1, s1) in (((0.42, 0.268, 0.140, 0.97), (0.72, 0.226, 0.125, 0.75)), ((0.72, 0.226, 0.125, 0.75), (1.02, 0.152, 0.085, 0.1))):
            body.patch([(-a0, y0, z0 - 0.03), (0, y0, z0 + 0.012), (0, y1, z1 + 0.012), (-a1, y1, z1 - 0.03)], apron * 0.93, skirt_weight(s0)(math.pi / 2))
            body.patch([(0, y0, z0 + 0.012), (a0, y0, z0 - 0.03), (a1, y1, z1 - 0.03), (0, y1, z1 + 0.012)], apron, skirt_weight(s0)(math.pi / 2))
            for back, share in ((8, s0), (7, s0), (6, s1), (5, s1), (4, s0), (3, s0), (2, s1), (1, s1)):
                body.weights[-back] = skirt_weight(share)(math.pi / 2)


def sash(body):
    """Dải vải màu phe quàng chéo từ vai trái xuống hông phải, đuôi thả ở hông."""
    n = 6 if body.light else 12
    low, high = [], []
    for k in range(n):
        turn = math.tau * k / n
        y = 1.225 + 0.185 * math.cos(turn)
        for ring, edge in ((low, y - 0.045), (high, y + 0.045)):
            a, b = torso_size(edge)
            ring.append(Vector((math.cos(turn) * (a + 0.012), edge, math.sin(turn) * (b + 0.012))))
    white = (1, 1, 1)
    heights = [1.225 + 0.185 * math.cos(math.tau * k / n) for k in range(n)]
    light, body.light = body.light, False
    body.loft([low, high], white, lambda i, turn: torso_weight(heights[round(turn / math.tau * n) % n]), caps=(False, False), sash=True)
    body.light = light
    first = len(body.sash)
    body.patch([(-0.196, 0.80, 0.06), (-0.19, 0.80, -0.03), (-0.165, 1.03, -0.02), (-0.165, 1.03, 0.05)], white, skirt_weight(0.5)(math.pi))
    body.sash[first] = True


def scarf(body, look):
    """Khăn màu phe quấn cổ; nón rơm thì thêm dải băng quanh chóp."""
    white = (1, 1, 1)
    broad = look.get("broad", 1.0)
    rings = ((1.405, 0.150 * broad, 0.118), (1.455, 0.122, 0.106), (1.50, 0.072, 0.076))
    body.loft([body.ring((0, y, 0.004), a, b, 10, 5, wave=0.05 if i == 0 else 0) for i, (y, a, b) in enumerate(rings)],
        white, {"Chest": 1.0}, caps=(False, False), sash=True, keep=(0, 1, 2))
    if look.get("straw"):
        body.loft([body.ring((0, y, -0.012), r, r * 1.12, 10, 5) for y, r in ((1.727, 0.108), (1.768, 0.102))],
            white, {"Head": 1.0}, caps=(False, False), sash=True, keep=(0, 1))


def legs(body, look):
    cloth, boot = linear(look["leg"]), linear(BOOT)
    for sign, name in ((-1, "R"), (1, "L")):
        thigh, shin, foot = "Thigh" + name, "Shin" + name, "Foot" + name

        def bend(y):
            if y > KNEE_Y:
                share = ease(KNEE_Y - 0.09, KNEE_Y + 0.09, y)
                return {thigh: share, shin: 1 - share}
            share = ease(KNEE_Y - 0.09, KNEE_Y + 0.09, y)
            return {shin: 1 - share, thigh: share}

        # Xà cạp quấn từ dưới gối xuống ủng: vòng sẫm lõm xen vòng sáng phồng.
        shape = [(0.74, 0.074, 0.003), (0.53, 0.063, 0.005), (0.47, 0.061, 0.008), (0.42, 0.060, 0.0)]
        shape += [(0.40 - 0.038 * i, 0.066 - 0.0027 * i - (0.005 if i % 2 else 0), -0.006 + 0.0007 * i) for i in range(7)]
        body.loft([body.ring((sign * THIGH_X, y, z), r, r * 1.04, 6, 4) for y, r, z in shape],
            lambda i, turn: cloth * (1.0 if i < 4 else 1.12 if i % 2 else 0.68), lambda i, turn: bend(shape[i][0]),
            caps=(False, False), keep=(0, 2, -1))
        path = ((0.18, -0.004, 0.056, 0.058), (0.10, -0.006, 0.047, 0.054), (0.052, 0.012, 0.046, 0.064),
            (0.044, 0.085, 0.045, 0.043), (0.034, 0.145, 0.046, 0.033), (0.022, 0.205, 0.026, 0.020))
        ups = ((0, -1, 0), (0, -1, 0.15), (0, -0.7, 0.8), (0, -0.15, 1), (0, -0.1, 1), (0, -0.1, 1))
        rings = []
        for (y, z, a, b), up in zip(path, ups):
            ring = body.ring((sign * THIGH_X, y, z), a, b, 6, 4, up=up)
            rings.append([Vector((p.x, max(p.y, 0.0), p.z)) for p in ring])
        body.loft(rings, lambda i, turn: boot * (1.35 if i == 0 else 1.0),
            lambda i, turn: {shin: 1.0} if i < 1 else {shin: 0.4, foot: 0.6} if i == 1 else {foot: 1.0}, caps=(False, True), keep=(0, 2, 5))


def arms(body, look):
    sleeve, skin = linear(look["body"]) * 0.93, linear(look["skin"])
    for sign, name in ((-1, "R"), (1, "L")):
        upper, lower = "Arm" + name, "Forearm" + name
        mirror = Vector((sign, 1, 1))
        root = SHOULDER * mirror
        thick = 1.0 + (look.get("broad", 1.0) - 1) * 1.2
        down = ARM_DOWN * mirror

        def spot(t, z=0.0, x=0.0):
            return root + down * t + Vector((sign * x, 0, z))

        tube = ((-0.045, 0.030), (0.0, 0.060), (0.12, 0.062), (0.24, 0.056), (0.33, 0.057), (0.45, 0.054), (0.455, 0.038))

        def bend(t):
            share = ease(UPPER_ARM - 0.07, UPPER_ARM + 0.07, t)
            return {upper: 1 - share, lower: share} if t > 0.0 else {upper: 0.7, "Chest": 0.3}

        body.loft([body.ring(spot(t), r * thick, r * 1.06 * thick, 6, 4, up=-down) for t, r in tube],
            lambda i, turn: sleeve * (0.75 if i == 5 else 0.35 if i == 6 else 1.0), lambda i, turn: bend(tube[i][0]), caps=(False, False), keep=(1, 3, 5))
        # Cẳng tay trần và bàn tay hơi khum; ngón cái ở phía trước.
        hand = ((0.43, 0.036, 0.036, 0, 0), (0.545, 0.024, 0.029, 0, 0), (0.60, 0.020, 0.043, 0, 0.004), (0.665, 0.021, 0.042, -0.006, 0.004),
            (0.72, 0.014, 0.030, -0.022, 0.0))
        body.loft([body.ring(spot(t, z, x), a, b, 6, 4, up=-down) for t, a, b, x, z in hand],
            lambda i, turn: skin * (0.88 if i > 2 else 1.0), {lower: 1.0}, caps=(False, True), keep=(0, 4))
        if not body.light:
            body.loft([body.ring(spot(t, z, x), r, r, 4, up=-down) for t, z, x, r in ((0.585, 0.032, -0.004, 0.013), (0.625, 0.058, -0.012, 0.013), (0.655, 0.064, -0.022, 0.009))],
                skin * 0.95, {lower: 1.0}, caps=(False, True))


def head(body, look):
    skin, hair = linear(look["skin"]), linear(look["hair"])
    whole = {"Head": 1.0}
    body.loft([body.ring((0, y, z), r, r, 7, 4) for y, z, r in ((1.44, -0.008, 0.058), (1.50, 0.0, 0.052), (1.56, 0.006, 0.052))],
        skin * 0.85, lambda i, turn: {"Chest": 1 - i * 0.5, "Head": i * 0.5}, caps=(False, False), keep=(0, 2))
    face = ((1.515, 0.032, 0.035, 0.034), (1.532, 0.053, 0.058, 0.026), (1.57, 0.066, 0.082, 0.012), (1.62, 0.074, 0.093, 0.004),
        (1.665, 0.077, 0.097, -0.003), (1.71, 0.069, 0.088, -0.008), (1.745, 0.040, 0.053, -0.012))
    warm = lambda i, turn: skin * (1.06 if i == 3 else 1.0)
    body.loft([body.ring((0, y, z), a, b, 10, 5) for y, a, b, z in face], warm, whole, keep=(0, 3, 6))
    if not body.light:
        # Mũi, lông mày, mắt, tai.
        body.loft([body.ring((0, y, z), a, b, 4) for y, z, a, b in ((1.590, 0.099, 0.017, 0.016), (1.602, 0.103, 0.017, 0.017), (1.655, 0.089, 0.007, 0.007))],
            skin * 1.05, whole)
        for sign in (-1, 1):
            body.patch([(sign * 0.018, 1.633, 0.0975), (sign * 0.044, 1.633, 0.0835), (sign * 0.044, 1.646, 0.0835), (sign * 0.018, 1.647, 0.0975)], linear(EYE), whole)
            body.patch([(sign * 0.013, 1.655, 0.1015), (sign * 0.052, 1.652, 0.080), (sign * 0.051, 1.664, 0.080), (sign * 0.013, 1.665, 0.1005)], hair * 0.8, whole)
            body.loft([body.ring((sign * x, 1.625, -0.006), 0.026, 0.016, 4, up=(sign, 0, 0)) for x in (0.072, 0.086)], skin * 0.92, whole, caps=(False, True))
    if look.get("beard"):
        beard = ((1.475, 0.020, 0.020, 0.070), (1.50, 0.047, 0.042, 0.056), (1.54, 0.063, 0.060, 0.046), (1.578, 0.069, 0.066, 0.036), (1.60, 0.071, 0.052, 0.022))
        body.loft([body.ring((0, y, z), a, b, 7, 4, wave=0.05) for y, a, b, z in beard], lambda i, turn: hair * (0.8 + 0.07 * i), whole, keep=(0, 2, 4))
    if look.get("cap"):
        dark = linear(look["dark"])
        felt = ((1.655, 0.094, 0.114), (1.685, 0.095, 0.115), (1.695, 0.085, 0.104), (1.75, 0.078, 0.092), (1.795, 0.035, 0.042))
        body.loft([body.ring((0, y, -0.004 - 0.012 * max(0, i - 2)), a, b, 10, 5) for i, (y, a, b) in enumerate(felt)],
            lambda i, turn: dark * (1.3 if i < 2 else 1.0), whole, keep=(0, 3, 4))
        body.loft([body.ring((0, y, z), a, b, 8, 4) for y, a, b, z in ((1.53, 0.055, 0.040, -0.052), (1.58, 0.079, 0.066, -0.040), (1.67, 0.084, 0.080, -0.028))],
            hair, whole, caps=(True, False), keep=(0, 2))
    elif look.get("straw"):
        straw = linear(look["dark"])
        hat = ((1.700, 0.100, -0.012), (1.665, 0.270, -0.004), (1.725, 0.106, -0.012), (1.83, 0.082, -0.014), (1.865, 0.030, -0.016))
        body.loft([body.ring((0, y, z), r, r * 1.1, 12, 5, wave=0.03 if i == 1 else 0.0) for i, (y, r, z) in enumerate(hat)],
            lambda i, turn: straw * (0.45 if i == 0 else 0.95 + 0.12 * math.sin(turn * 6)), whole, caps=(False, True), keep=(0, 1, 2, 4))
        body.loft([body.ring((0, y, z), a, b, 8, 4) for y, a, b, z in ((1.53, 0.055, 0.040, -0.052), (1.58, 0.079, 0.066, -0.040), (1.70, 0.084, 0.080, -0.028))],
            hair, whole, caps=(True, False), keep=(0, 2))
    elif look.get("hood"):
        wool = linear(look["dark"])
        hood = ((1.47, 0.082, 0.080, -0.028), (1.53, 0.086, 0.092, -0.034), (1.62, 0.091, 0.100, -0.028), (1.71, 0.080, 0.094, -0.028), (1.77, 0.046, 0.056, -0.062), (1.80, 0.014, 0.018, -0.135))
        body.loft([body.ring((0, y, z), a, b, 10, 5) for y, a, b, z in hood], lambda i, turn: wool * (0.8 if i == 0 else 1.0), whole, keep=(0, 2, 3, 5))
        if not body.light:
            # Tóc mái thò ra trước trán.
            body.patch([(-0.05, 1.675, 0.088), (0.05, 1.675, 0.088), (0.045, 1.72, 0.072), (-0.045, 1.72, 0.072)], hair, whole)
    elif look.get("gown"):
        scarf = linear(look["dark"])
        wrap = ((1.40, 0.150, 0.095, -0.050), (1.46, 0.098, 0.082, -0.036), (1.51, 0.078, 0.085, -0.030), (1.57, 0.086, 0.088, -0.026), (1.65, 0.090, 0.100, -0.020), (1.72, 0.079, 0.094, -0.020), (1.765, 0.040, 0.052, -0.020))
        body.loft([body.ring((0, y, z), a, b, 10, 5) for y, a, b, z in wrap], lambda i, turn: scarf * (0.85 if i < 2 else 1.0),
            lambda i, turn: {"Chest": 1.0} if i == 0 else {"Chest": 0.5, "Head": 0.5} if i == 1 else whole, keep=(0, 3, 5))
    else:
        mane = ((1.50, 0.048, 0.030, -0.066), (1.54, 0.076, 0.056, -0.052), (1.61, 0.086, 0.080, -0.037), (1.70, 0.083, 0.098, -0.013), (1.764, 0.036, 0.046, -0.014))
        body.loft([body.ring((0, y, z), a, b, 10, 5, wave=0.035) for y, a, b, z in mane],
            lambda i, turn: hair * (0.86 + 0.14 * math.sin(turn * 5)), whole, keep=(0, 3, 4))


def person(look, light):
    body = Body(light)
    dress(body, look)
    legs(body, look)
    arms(body, look)
    head(body, look)
    if look.get("touch") == "scarf":
        scarf(body, look)
    elif not look.get("touch"):
        sash(body)
    broad, big = look.get("broad", 1.0), look.get("head", 1.0)
    pivot = Vector((0, NECK, 0))
    for point, weight in zip(body.points, body.weights):
        # Vai rộng: chỉ ngực nở ra, hông giữ nguyên. Đầu to: phóng quanh gốc cổ.
        if broad != 1.0:
            point.x *= 1 + (broad - 1) * weight.get("Chest", 0.0)
        if big != 1.0:
            point += (point - pivot) * (big - 1) * weight.get("Head", 0.0)
    return body


def shades(body):
    """Bóng khe: đỉnh bị phần khác của thân che gần thì tối hơn."""
    tree = BVHTree.FromPolygons(body.points, body.faces)
    normals = [Vector() for _ in body.points]
    for face in body.faces:
        corners = [body.points[i] for i in face]
        normal = (corners[1] - corners[0]).cross(corners[-1] - corners[0])
        for i in face:
            normals[i] += normal
    result = []
    directions = ray_directions()
    for point, normal in zip(body.points, normals):
        normal = normal.normalized() if normal.length > 0 else Vector((0, 1, 0))
        total = blocked = 0.0
        for direction in directions:
            facing = direction.dot(normal)
            if facing > 0.05:
                total += facing
                distance = tree.ray_cast(point + normal * 0.008, direction, RAY_REACH)[3]
                if distance is not None:
                    blocked += facing * (1 - distance / RAY_REACH)
        result.append(1 - SHADE * blocked / total)
    return result


def to_blender(point):
    return Vector((point[0], -point[2], point[1]))


def bones():
    """Tên → (gốc, ngọn, trục Z của xương); trục X của mọi xương hướng sang trái người."""
    front, back, down = (0, 0, 1), (0, 0, -1), (0, -1, 0)
    result = {
        "Hips": ((0, HIP, 0), (0, CHEST, 0), front),
        "Chest": ((0, CHEST, 0), (0, NECK, 0), front),
        "Head": ((0, NECK, 0), (0, 1.75, 0), front),
        "SkirtFront": ((0, HIP, 0), (0, HIP - 0.4, 0), back),
        "SkirtBack": ((0, HIP, 0), (0, HIP - 0.4, 0), back),
    }
    for sign, name in ((-1, "R"), (1, "L")):
        mirror = Vector((sign, 1, 1))
        root, along = SHOULDER * mirror, ARM_DOWN * mirror
        x = sign * THIGH_X
        result["Arm" + name] = (root, root + along * UPPER_ARM, back)
        result["Forearm" + name] = (root + along * UPPER_ARM, root + along * PALM, back)
        result["Thigh" + name] = ((x, THIGH_Y, 0), (x, KNEE_Y, 0), back)
        result["Shin" + name] = ((x, KNEE_Y, 0), (x, ANKLE_Y, 0), back)
        result["Foot" + name] = ((x, ANKLE_Y, 0), (x, ANKLE_Y, 0.15), down)
    return result


def build_people(name):
    """Dựng mọi dáng vào cảnh trống, trả về số tam giác nhiều nhất của bản đủ và của bản nhẹ."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    materials = [bpy.data.materials.new(surface) for surface in ("cloth", "sash")]
    frame = bpy.data.armatures.new("Bones")
    rig = bpy.data.objects.new("Person", frame)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for bone, (start, end, z_axis) in bones().items():
        made = frame.edit_bones.new(bone)
        made.head, made.tail = to_blender(start), to_blender(end)
        made.align_roll(to_blender(z_axis))
    bpy.ops.object.mode_set(mode="OBJECT")
    most = {}
    for number, look in enumerate(LOOKS):
        for light in (False, True):
            body = person(look, light)
            title = ("Far" if light else "Near") + str(number)
            mesh = bpy.data.meshes.new(title)
            mesh.from_pydata([to_blender(p) for p in body.points], [], body.faces)
            for material in materials:
                mesh.materials.append(material)
            layer = mesh.uv_layers.new(name="UVMap")
            for face, uvs, is_sash in zip(mesh.polygons, body.uvs, body.sash):
                face.material_index = 1 if is_sash else 0
                face.use_smooth = True
                for corner, uv in zip(face.loop_indices, uvs):
                    layer.data[corner].uv = uv
            mesh.set_sharp_from_angle(angle=math.radians(SHARP_DEG))
            colors = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
            for item, color, shade in zip(colors.data, body.colors, shades(body)):
                item.color = (*(min(1.0, v * shade / CLOTH_LEVEL) for v in color), 1.0)
            mesh.color_attributes.active_color = colors
            thing = bpy.data.objects.new(title, mesh)
            bpy.context.collection.objects.link(thing)
            groups = {bone: thing.vertex_groups.new(name=bone) for bone in bones()}
            for i, weights in enumerate(body.weights):
                for bone, share in weights.items():
                    if share > 0.001:
                        groups[bone].add([i], share, "REPLACE")
            thing.modifiers.new("Bones", "ARMATURE").object = rig
            thing.parent = rig
            count = body.triangles()
            print("  %s: %d" % (title, count))
            most[light] = max(most.get(light, 0), count)
    return most[False], most[True]


# Đồ nghề của dân làng. Cán dọc theo +Y từ chỗ cầm, lưỡi về phía +Z; đồ mang theo thì gốc ở giữa.

ASH, BARK, STEEL, GLOW = "8b7352", "5d4a37", "6f7072", "ff8a2a"


def rod(body, start, end, radius, tone, sides=5):
    start, end = Vector(start), Vector(end)
    body.loft([body.ring(at, radius, radius, sides, up=end - start) for at in (start, end)], linear(tone), {})


def axe(body):
    rod(body, (0, 0, 0), (0, 0.78, 0), 0.018, ASH)
    body.loft([body.ring((0, y, z), a, b, 4, up=(0, 0, 1)) for y, z, a, b in ((0.72, -0.045, 0.024, 0.045), (0.72, 0.03, 0.024, 0.045), (0.71, 0.17, 0.005, 0.10))],
        lambda i, turn: linear(STEEL) * (1.5 if i == 2 else 0.8), {})


def hoe(body):
    rod(body, (0, 0, 0), (0, 1.3, 0), 0.018, ASH)
    body.loft([body.ring((0, y, z), a, b, 4, up=(0, -0.35, 1)) for y, z, a, b in ((1.28, -0.02, 0.03, 0.022), (1.27, 0.05, 0.06, 0.014), (1.20, 0.22, 0.105, 0.007))],
        lambda i, turn: linear(STEEL) * (1.3 if i == 2 else 0.8), {})


def hammer(body):
    rod(body, (0, 0, 0), (0, 0.36, 0), 0.016, ASH)
    body.loft([body.ring((0, 0.35, z), 0.045, 0.045, 4, up=(0, 0, 1)) for z in (-0.085, 0.085)], linear(STEEL), {})


def iron(body):
    """Kẹp và thanh sắt nung đỏ một đầu."""
    rod(body, (0, -0.06, 0), (0, 0.30, 0), 0.013, "3a3836")
    rod(body, (0, 0.28, 0), (0, 0.50, 0), 0.020, GLOW)


def logs(body):
    for number, (y, z) in enumerate(((-0.05, -0.11), (-0.05, 0.0), (-0.05, 0.11), (0.045, -0.055), (0.045, 0.055), (0.135, 0.0))):
        first = len(body.points)
        rod(body, (-0.33 - 0.02 * (number % 3), y, z), (0.34 + 0.02 * (number % 2), y, z), 0.054, BARK if number % 2 else "6b5743", 6)
        for i in range(first, len(body.points)):
            body.colors[i] = body.colors[i] * (1 + 0.1 * (number % 3))


def basket(body):
    """Giỏ mây có quai, đầy rau; gốc ở giữa đáy."""
    rings = ((0.0, 0.115), (0.10, 0.155), (0.17, 0.170), (0.17, 0.145), (0.13, 0.13))
    body.loft([body.ring((0, y, 0), r * 1.15, r, 9) for y, r in rings], lambda i, turn: linear("8d7348") * (0.8 + 0.25 * (i % 2)), {}, caps=(True, False))
    for x, z, tone in ((-0.07, 0.03, "6d8040"), (0.075, 0.045, "5f7738"), (0.0, -0.065, "7a8a4a"), (0.01, 0.08, "9a5a35")):
        body.loft([body.ring((x, y, z), r, r, 5) for y, r in ((0.12, 0.05), (0.18, 0.075), (0.235, 0.03))], linear(tone), {})
    arch = [Vector((math.cos(a) * 0.18, 0.16 + math.sin(a) * 0.22, 0)) for a in (0.0, math.pi / 4, math.pi / 2, 3 * math.pi / 4, math.pi)]
    for a, b in zip(arch, arch[1:]):
        rod(body, a, b, 0.012, "7a6240", 4)


def pole(body):
    points = [Vector((x, -0.05 * (x / 0.62) ** 2, 0)) for x in (-0.66, -0.25, 0.25, 0.66)]
    for a, b in zip(points, points[1:]):
        rod(body, a, b, 0.022, ASH)


def yoke(body):
    """Đòn gánh với hai dây treo; xô vẽ riêng."""
    pole(body)
    for side in (-1, 1):
        rod(body, (side * 0.6, -0.04, 0), (side * 0.6, -0.56, 0), 0.008, "8a7a5a", 3)


def bucket(body):
    rings = ((0.0, 0.105), (0.28, 0.140), (0.28, 0.125), (0.22, 0.12))
    body.loft([body.ring((0, y, 0), r, r, 8) for y, r in rings], lambda i, turn: linear("7a6548") * (1.0 if i < 2 else 0.6), {}, caps=(True, False))
    body.patch([(math.cos(math.tau * k / 8) * 0.122, 0.235, -math.sin(math.tau * k / 8) * 0.122) for k in range(8)], linear("3c4c52"), {})
    for side in (-1, 1):
        rod(body, (side * 0.13, 0.27, 0), (0, 0.40, 0), 0.007, STEEL, 3)


def billet(body):
    """Khúc củi dựng trên thớt."""
    body.loft([body.ring((0, y, 0), 0.075, 0.07, 7) for y in (0.0, 0.32)], lambda i, turn: linear("7d6549") * (1.0 if i else 0.8), {})


TOOLS = (axe, hoe, hammer, iron, logs, basket, pole, yoke, bucket, billet)


def build_tools(name):
    """Mỗi món một lưới; trả về tổng số tam giác và của món nhiều nhất."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    material = bpy.data.materials.new("cloth")
    counts = []
    for tool in TOOLS:
        body = Body(False)
        tool(body)
        mesh = bpy.data.meshes.new(tool.__name__)
        mesh.from_pydata([to_blender(p) for p in body.points], [], body.faces)
        mesh.materials.append(material)
        layer = mesh.uv_layers.new(name="UVMap")
        for face, uvs in zip(mesh.polygons, body.uvs):
            face.use_smooth = True
            for corner, uv in zip(face.loop_indices, uvs):
                layer.data[corner].uv = uv
        mesh.set_sharp_from_angle(angle=math.radians(SHARP_DEG))
        colors = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        for item, color in zip(colors.data, body.colors):
            item.color = (*(min(1.0, v / CLOTH_LEVEL) for v in color), 1.0)
        mesh.color_attributes.active_color = colors
        bpy.context.collection.objects.link(bpy.data.objects.new(tool.__name__, mesh))
        counts.append(body.triangles())
        print("  %s: %d" % (tool.__name__, counts[-1]))
    return sum(counts), max(counts)


MODELS = {"person": build_people, "tools": build_tools}


def build(name):
    return MODELS[name](name)
