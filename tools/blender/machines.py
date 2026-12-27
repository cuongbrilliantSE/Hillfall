"""Hai cỗ máy: gỗ đẽo xám bạc, buộc thừng, có tọa độ ảnh và bóng khe ở đỉnh.

Dùng qua build_models.py. Mét; trước là +X, trên là +Z, bên trái là +Y.
Mặt lưới mang tên chất liệu của Surfaces. Mỗi hình có bản đủ và bản nhẹ (tên bắt đầu bằng "Far")
dựng từ cùng một hàm và cùng số ngẫu nhiên, nên nhìn từ xa không khác nhau.
"""

import math
import random

import bmesh
import bpy
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

WOOD, PALE, ROPE, IRON, STONE, LEATHER = SURFACES = ("wood", "wood_pale", "rope", "iron", "limestone", "leather")
# Một ảnh phủ mấy mét bề mặt: ngang thớ, dọc thớ, và dọc sợi thừng.
GRAIN_WIDE = 1.5
GRAIN_LONG = 3.0
ROPE_WRAP = 0.35

# Bóng khe: số tia từ mỗi đỉnh, tầm xa của tia, độ đậm; gỗ sát đất tối thêm.
RAYS = 40
RAY_REACH = 1.6
SHADE = 0.85
GROUND_SHADE = 0.38
GROUND_REACH = 0.9
SHARP_DEG = 50.0

X_AXIS, Y_AXIS, Z_AXIS = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


class Part:
    """Một lưới quay hoặc ẩn riêng, gốc là điểm xoay. `light` là bản nhẹ, `like` là các bản đủ nó thay."""

    def __init__(self, parts, name, at=(0, 0, 0), parent=None, light=False, like=()):
        self.name = name
        self.at = Vector(at)
        self.parent = parent
        self.light = light
        self.like = like
        self.sharp_deg = SHARP_DEG
        # Phần nằm sát đất, và phần che ánh sáng của nhau.
        self.grounded = False
        self.beside = []
        self.rng = random.Random(name)
        self.points = []
        self.faces = []
        self.uvs = []
        self.surfaces = []
        parts.append(self)

    def seed(self, name):
        """Bản đủ và bản nhẹ gọi cùng tên thì gặp cùng dãy số."""
        self.rng = random.Random(name)

    def loft(self, rings, around, along, surface, caps=True):
        """Bọc mặt qua các vòng điểm. `around`, `along`: tọa độ ảnh theo vòng và theo dọc."""
        first = len(self.points)
        n = len(rings[0])
        for ring in rings:
            self.points += [Vector(point) for point in ring]
        for i in range(len(rings) - 1):
            low, high = first + i * n, first + (i + 1) * n
            for j in range(n):
                k = (j + 1) % n
                self._face([low + j, low + k, high + k, high + j], [(around[j], along[i]), (around[j + 1], along[i]),
                    (around[j + 1], along[i + 1]), (around[j], along[i + 1])], surface)
        if not caps:
            return
        for i in (0, len(rings) - 1):
            ring = [Vector(point) for point in rings[i]]
            center = sum(ring, Vector()) / n
            across = (ring[0] - center).normalized()
            up = (ring[1] - center).cross(across).normalized().cross(across)
            corners = list(range(first + i * n, first + (i + 1) * n))
            uvs = [(around[0] + (p - center).dot(across) * 0.5, along[i] + (p - center).dot(up) * 0.06) for p in ring]
            if i == 0:
                corners.reverse()
                uvs.reverse()
            self._face(corners, uvs, surface)

    def _face(self, corners, uvs, surface):
        self.faces.append(corners)
        self.uvs.append(uvs)
        self.surfaces.append(surface)

    def triangles(self):
        return sum(len(face) - 2 for face in self.faces)


# Khối cơ bản. Mỗi hàm luôn lấy cùng số lượng số ngẫu nhiên, dù dựng bản đủ hay bản nhẹ.


def axes(start, end):
    """Hệ trục có Z từ `start` tới `end`, Y nằm ngang máy (thanh ngang máy thì Y dọc máy)."""
    along = (end - start).normalized()
    side = Y_AXIS if abs(along.y) < 0.9 else X_AXIS
    side = (side - along * side.dot(along)).normalized()
    return side.cross(along), side, along


def beam(part, start, end, thick, width=None, surface=WOOD, taper=1.0, rough=1.0, pieces=None):
    """Gỗ đẽo tám cạnh, hơi cong, mặt không phẳng hẳn. `width` là bề ngang máy."""
    start, end = Vector(start), Vector(end)
    width = width or thick
    x, y, _ = axes(start, end)
    length = (end - start).length
    bow = x * part.rng.uniform(-1, 1) * length * 0.006 * rough + y * part.rng.uniform(-1, 1) * length * 0.005 * rough
    seed = Vector((part.rng.uniform(0, 99),) * 3)
    shift, slide = part.rng.random(), part.rng.random()
    cut = 0.66
    corners = ((-1, -cut), (-cut, -1), (cut, -1), (1, -cut), (1, cut), (cut, 1), (-cut, 1), (-1, cut))
    shares = (0, 0.1, 0.25, 0.35, 0.5, 0.6, 0.75, 0.85, 1)
    pieces = pieces or max(2, int(length / 0.7))
    if part.light:
        corners, shares, pieces, rough, bow = ((-0.95, -0.95), (0.95, -0.95), (0.95, 0.95), (-0.95, 0.95)), (0, 0.25, 0.5, 0.75, 1), 1, 0.0, Vector()
    rings = []
    for i in range(pieces + 1):
        s = i / pieces
        center = start.lerp(end, s) + bow * math.sin(math.pi * s)
        size = 0.5 * (1 + (taper - 1) * s)
        ring = []
        for a, b in corners:
            bump = 1 + rough * 0.09 * noise.noise(seed + Vector((a * 1.3, b * 1.3, s * length * 0.8)))
            ring.append(center + (x * a * thick + y * b * width) * size * bump)
        rings.append(ring)
    part.loft(rings, [shift + share * 2 * (thick + width) / GRAIN_WIDE for share in shares],
        [slide + length * i / pieces / GRAIN_LONG for i in range(pieces + 1)], surface)


def log(part, start, end, radius, radius_end=None, surface=PALE, sides=12, rough=1.0, pieces=None):
    """Gỗ tròn, sắt tròn."""
    start, end = Vector(start), Vector(end)
    radius_end = radius if radius_end is None else radius_end
    x, y, _ = axes(start, end)
    length = (end - start).length
    seed = Vector((part.rng.uniform(0, 99),) * 3)
    shift, slide = part.rng.random(), part.rng.random()
    pieces = pieces or max(1, int(length / 0.45))
    if part.light:
        sides, pieces, rough = min(sides, 6), 1, 0.0
    rings = []
    for i in range(pieces + 1):
        s = i / pieces
        ring = []
        for k in range(sides):
            turn = math.tau * k / sides
            bump = 1 + 0.1 * rough * noise.noise(seed + Vector((math.cos(turn), math.sin(turn), s * length * 0.9)) * 1.2)
            ring.append(start.lerp(end, s) + (x * math.cos(turn) + y * math.sin(turn)) * (radius + (radius_end - radius) * s) * bump)
        rings.append(ring)
    wraps = max(0.25, round(math.tau * max(radius, radius_end) / GRAIN_WIDE * 4) / 4)
    part.loft(rings, [shift + wraps * k / sides for k in range(sides + 1)],
        [slide + length * i / pieces / GRAIN_LONG for i in range(pieces + 1)], surface)


def lash(part, center, along, half_x, half_y, turns=5, radius=0.042):
    """Thừng quấn quanh gỗ, mỗi vòng một gờ tròn. `half_x`, `half_y`: nửa bề của gỗ."""
    center = Vector(center)
    x, y, z = axes(center, center + Vector(along))
    sides, steps = (8, 1) if part.light else (16, turns * 4)
    around = [4 * (half_x + half_y) * k / sides / ROPE_WRAP for k in range(sides + 1)]
    rings, places = [], []
    for i in range(steps + 1):
        s = turns * i / steps
        lift = radius * (0.7 if part.light else abs(math.sin(math.pi * s)) ** 0.6)
        ring = []
        for k in range(sides):
            # Vòng gần vuông, ôm góc gỗ.
            across, up = (math.copysign(abs(v) ** 0.55, v) for v in (math.cos(math.tau * k / sides), math.sin(math.tau * k / sides)))
            wave = 0.0 if part.light else 0.012 * math.sin(k * 2.4 + int(s) * 1.7)
            ring.append(center + z * ((2 * s - turns) * radius + wave) + x * across * (half_x + lift) + y * up * (half_y + lift))
        rings.append(ring)
        places.append(s)
    part.loft(rings, around, places, ROPE, caps=part.light)
    if part.light:
        return
    # Bịt hai mép bằng vòng nhỏ sát gỗ.
    for edge in (0, -1):
        inner = [p - (p - center - z * (p - center).dot(z)) * 0.22 for p in rings[edge]]
        part.loft([inner, rings[0]] if edge == 0 else [rings[-1], inner], around, [0, 0.2], ROPE, caps=False)


def cord(part, points, radius=0.035, sides=6):
    """Sợi thừng qua các điểm; ảnh thừng chạy dọc theo u."""
    points = [Vector(point) for point in points]
    if part.light:
        points, sides = [points[0], points[len(points) // 2], points[-1]], 4
    rings, places = [], [0.0]
    for i, point in enumerate(points):
        x, y, _ = axes(points[max(i - 1, 0)], points[min(i + 1, len(points) - 1)])
        rings.append([point + (x * math.cos(math.tau * k / sides) + y * math.sin(math.tau * k / sides)) * radius for k in range(sides)])
        if i:
            places.append(places[-1] + (point - points[i - 1]).length / ROPE_WRAP)
    first = len(part.faces)
    part.loft(rings, [k / sides for k in range(sides + 1)], places, ROPE)
    part.uvs[first:] = [[(v, u) for u, v in face] for face in part.uvs[first:]]


def hoop(part, center, along, reach, radius, surface=IRON):
    """Vòng tròn, sắt hoặc thừng."""
    center = Vector(center)
    x, y, z = axes(center, center + Vector(along))
    steps, sides = (8, 3) if part.light else (14, 6)
    rings = []
    for i in range(steps + 1):
        turn = math.tau * i / steps
        out = x * math.cos(turn) + y * math.sin(turn)
        rings.append([center + out * (reach + radius * math.cos(math.tau * k / sides)) + z * radius * math.sin(math.tau * k / sides)
            for k in range(sides)])
    part.loft(rings, [k / sides for k in range(sides + 1)], [i * 0.3 for i in range(steps + 1)], surface, caps=False)


def rock(part, center, radius, number, squash=1.0, detail=2):
    """Đá sứt cạnh, mỗi `number` một dáng."""
    solid = bmesh.new()
    bmesh.ops.create_icosphere(solid, subdivisions=1 if part.light else detail, radius=1)
    solid.verts.index_update()
    first = len(part.points)
    seed = Vector((number * 7.3,) * 3)
    for vert in solid.verts:
        out = vert.co.normalized()
        bump = 1 + 0.15 * (noise.cell(seed + out * 1.6) - 0.5) + 0.22 * noise.noise(seed + out * 1.5)
        part.points.append(Vector(center) + Vector((out.x, out.y, out.z * squash)) * radius * bump)
    for face in solid.faces:
        flat = max(range(3), key=lambda i: abs(face.normal[i]))
        part._face([first + v.index for v in face.verts],
            [tuple(v.co[i] * radius * 0.9 + number * 0.37 for i in range(3) if i != flat) for v in face.verts], STONE)
    solid.free()


def peg(part, center, along, length, radius):
    half = Vector(along).normalized() * length / 2
    log(part, Vector(center) - half, Vector(center) + half, radius, radius * 0.8, PALE, 6, 0.4, 1)


def strap(part, start, end, thick, width):
    """Đai sắt phẳng."""
    beam(part, start, end, thick, width, IRON, rough=0.0, pieces=1)


def stakes(part, places, thick):
    """Cọc dài 1,5 m dưới chân máy, che khe hở trên đất gồ ghề."""
    for x, y in places:
        beam(part, (x, y, 0.1), (x, y, -1.5), thick, taper=0.4, pieces=1)


# Trebuchet. Số đo phải khớp TrebuchetShape: trục cao 5 m, tay đòn 5 m và 1,8 m, tời ở (-3,5; 1,35).

WINCH = Vector((-3.5, 0, 1.35))
PIVOT = Vector((0, 0, 5))
WEIGHT_AT = Vector((0, 0, 3.2))


def trebuchet_frame(part):
    part.seed("frame")
    for side in (-1, 1):
        y = 1.6 * side
        beam(part, (-4, y, 0.26), (4, y, 0.26), 0.46, 0.5)
        for end in (-1, 1):
            # Chân chính, chân phụ choãi ra ngoài, thanh chống chéo thấp.
            beam(part, (3.35 * end, y + 0.06 * end, 0.5), (0.42 * end, y + 0.03 * end, 4.62), 0.40, 0.34,
                PALE if end * side > 0 else WOOD, 0.86)
            beam(part, (1.75 * end, y + 0.28 * side, 0.1), (0.30 * end, y + 0.16 * side, 4.45), 0.22, 0.2, PALE)
            beam(part, (0.1 * end, y, 1.95), (1.55 * end, y, 0.48), 0.2)
            lash(part, (2.055 * end, y + 0.02 * end, 2.32), X_AXIS, 0.20, 0.30)
            beam(part, (3.6 * end, y, 0.45), (3.6 * end, y, 1.35), 0.24)
            peg(part, (2.6 * end, y + 0.27 * side, 0.5), (0.15, 0, 1), 0.8, 0.06)
        beam(part, (0, y, 0.4), (0, y, 4.7), 0.42, 0.36)
        # Xà dọc, đầu trước dài hơn để đỡ xà ngang nằm ngoài đường quét của thùng đá.
        beam(part, (-2.55, y + 0.02, 2.32), (3.0, y + 0.02, 2.32), 0.28, 0.24, PALE)
        lash(part, (0, y, 2.32), Z_AXIS, 0.25, 0.27)
        lash(part, (0, y, 4.42), Z_AXIS, 0.52, 0.30, 6)
        # Gối trục: hai má gỗ, nắp, đai sắt.
        beam(part, (-0.62, y, 4.74), (0.62, y, 4.74), 0.22, 0.62)
        beam(part, (-0.7, y, 5.5), (0.7, y, 5.5), 0.2, 0.6)
        beam(part, (-0.3, y, 5.68), (0.3, y, 5.68), 0.2, 0.44, pieces=1)
        for end in (-1, 1):
            beam(part, (0.47 * end, y, 4.8), (0.47 * end, y, 5.42), 0.3, 0.56, pieces=1)
            for face in (-1, 1):
                strap(part, (0.5 * end, y + 0.31 * face, 4.66), (0.5 * end, y + 0.31 * face, 5.62), 0.1, 0.05)
        hoop(part, (0, y + 0.34 * side, 5.02), Y_AXIS, 0.24, 0.06)
        log(part, (0, y + 0.1 * side, 5.02), (0, y + 0.37 * side, 5.02), 0.2, 0.19, PALE, 12, 0.3)
    for x in (-3.0, -1.2, 1.4, 3.3):
        beam(part, (x, -2.05, 0.34), (x, 2.05, 0.34), 0.34)
    for x, z in ((2.75, 2.32), (-2.2, 2.32), (3.6, 1.3)):
        beam(part, (x, -1.75, z), (x, 1.75, z), 0.24, surface=PALE if x > 0 else WOOD)
    for side in (-1, 1):
        beam(part, (3.0, -1.5 * side, 0.5), (3.0, 1.5 * side, 2.2), 0.16)
    # Cột cờ, dựng trên nắp gối trục bên trái.
    log(part, (0, 1.6, 5.6), (0, 1.6, 11.5), 0.12, 0.08, WOOD, 8, 0.5)
    lash(part, (0, 1.6, 5.9), Z_AXIS, 0.11, 0.11, 3, 0.035)


def trebuchet_gear(part):
    """Tời mỗi bên một cái, chừa giữa cho máng đá; máng thò ra sau khung."""
    part.seed("gear")
    x, _, z = WINCH
    for side in (-1, 1):
        log(part, (x, 0.72 * side, z), (x, 2.75 * side, z), 0.13, 0.12, PALE, 10, 0.5)
        log(part, (x, 0.9 * side, z), (x, 1.42 * side, z), 0.27, 0.27, WOOD, 14, 0.3)
        lash(part, (x, 1.15 * side, z), Y_AXIS, 0.24, 0.24, 5, 0.045)
        for y, foot in ((0.78 * side, 0.5), (2.12 * side, 0.85)):
            beam(part, (x, y, 0.1), (x, y, z + 0.16), 0.26, 0.2)
            beam(part, (x - foot, y, 0.12), (x + foot, y, 0.12), 0.22, 0.3)
            for end in (-1, 1):
                beam(part, (x + end * foot * 0.85, y, 0.22), (x + end * 0.1, y, z - 0.2), 0.13, surface=PALE)
        # Thành máng thấp hơn đáy thùng đá lúc nó quét qua.
        beam(part, (-4.9, 0.52 * side, 0.63), (1.2, 0.52 * side, 0.63), 0.14, 0.16, PALE)
        beam(part, (-4.75, 0.72 * side, 0.0), (-4.75, 0.72 * side, 1.0), 0.18)
    for i in range(4):
        beam(part, (-4.85, -0.36 + 0.24 * i, 0.53), (1.1, -0.36 + 0.24 * i, 0.53), 0.06, 0.22, rough=0.5)
    beam(part, (-4.75, -0.8, 0.4), (-4.75, 0.8, 0.4), 0.2, 0.22)
    # Móc kéo ở mũi máy.
    log(part, (3.3, 0, 0.5), (4.1, 0, 0.5), 0.09, 0.09, PALE, 8)
    hoop(part, (4.25, 0, 0.5), (0, 0.3, 1), 0.26, 0.05, ROPE)


def trebuchet_wheel(part, side):
    """Bốn thanh nan bắt chéo thành tám nan, quay quanh trục tời."""
    part.seed("wheel%d" % side)
    hub = WINCH + Vector((0, 2.48 * side, 0))
    for k in range(4):
        turn = math.pi * k / 4
        out = Vector((math.cos(turn), 0, math.sin(turn)))
        shift = Vector((0, 0.12 if k % 2 else -0.12, 0))
        log(part, hub - out + shift, hub + out + shift, 0.05, 0.045, PALE, 7, 0.8)
    log(part, hub - Vector((0, 0.22, 0)), hub + Vector((0, 0.25, 0)), 0.17, 0.16, WOOD, 10, 0.4)


def trebuchet_arm(part):
    part.seed("arm")

    def at(z, x=0.0, y=0.0):
        return PIVOT + Vector((x, y, z))

    log(part, at(-2.15), at(1.4), 0.37, 0.34, PALE, 14)
    log(part, at(1.0), at(5.05), 0.31, 0.13, PALE, 12)
    for side in (-1, 1):
        beam(part, at(-1.7, 0, 0.33 * side), at(2.5, 0, 0.27 * side), 0.34, 0.16, taper=0.7)
    for z, half_x, half_y, turns in ((-1.55, 0.36, 0.43, 8), (-0.72, 0.36, 0.43, 5), (0.85, 0.34, 0.42, 7),
            (1.95, 0.29, 0.37, 7), (3.1, 0.225, 0.225, 4), (4.05, 0.18, 0.18, 3), (4.75, 0.145, 0.145, 3)):
        lash(part, at(z), Z_AXIS, half_x, half_y, turns)
    log(part, at(0, 0, -1.72), at(0, 0, 1.72), 0.22, 0.22, WOOD, 14, 0.4)
    beam(part, at(-0.42), at(0.42), 0.84, 0.92, rough=0.5)
    for z in (-0.3, 0.3):
        strap(part, at(z - 0.05), at(z + 0.05), 0.88, 0.96)
    # Mấu sắt giữ dây văng, vòng móc dây tời, trục treo thùng đá.
    log(part, at(5.0), at(5.38), 0.045, 0.03, IRON, 7, 0)
    hoop(part, at(2.65, -0.36), Y_AXIS, 0.13, 0.035)
    log(part, at(-1.8, 0, -1.15), at(-1.8, 0, 1.15), 0.10, 0.10, IRON, 9, 0.2)
    strap(part, at(-2.2), at(-1.95), 0.78, 0.7)


def trebuchet_weight(part):
    part.seed("weight")

    def at(x, y, z):
        return WEIGHT_AT + Vector((x, y, z))

    for side in (-1, 1):
        for end in (-1, 1):
            beam(part, at(0.08 * end, 0.98 * side, 0.14), at(0.62 * end, 1.0 * side, -1.15), 0.14, 0.12)
            beam(part, at(0.68 * end, 1.05 * side, -2.5), at(0.68 * end, 1.05 * side, -0.92), 0.2)
            strap(part, at(0.45 * end, 1.175 * side, -2.46), at(0.45 * end, 1.175 * side, -1.0), 0.1, 0.03)
        lash(part, at(0, 0.98 * side, 0.02), Z_AXIS, 0.16, 0.08, 3, 0.035)
        for i in range(4):
            z = -2.28 + 0.36 * i
            beam(part, at(-0.72, 1.12 * side, z), at(0.72, 1.12 * side, z), 0.34, 0.08, PALE if i % 2 else WOOD)
            beam(part, at(0.72 * side, -1.12, z), at(0.72 * side, 1.12, z), 0.34, 0.08, WOOD if i % 2 else PALE)
    beam(part, at(0, -1.1, -2.44), at(0, 1.1, -2.44), 0.1, 1.4)
    for i in range(26):
        spot = at(part.rng.uniform(-0.5, 0.5), part.rng.uniform(-0.88, 0.88), part.rng.uniform(-1.22, -0.96))
        rock(part, spot, part.rng.uniform(0.17, 0.29), i + 1, detail=1)


def trebuchet_stones(part):
    """Đống đá chờ, gốc ở mặt đất giữa đống; game đặt nó sau máy."""
    part.seed("stones")
    part.sharp_deg = 25.0
    spots = ((0, 0, 0.27), (0.56, 0.08, 0.27), (0.25, 0.5, 0.27), (-0.42, 0.42, 0.27), (0.83, 0.55, 0.27),
        (0.28, 0.22, 0.68), (-0.2, 0.95, 0.27), (-0.95, 0.1, 0.25))
    for i, spot in enumerate(spots):
        rock(part, spot, part.rng.uniform(0.25, 0.31), 40 + i, 0.93)


def trebuchet():
    parts = []
    frame, gear = Part(parts, "Frame"), Part(parts, "Gear")
    trebuchet_frame(frame)
    trebuchet_gear(gear)
    frame.beside, gear.beside = [gear], [frame]
    wheels = []
    for name, side in (("WheelLeft", 1), ("WheelRight", -1)):
        wheel = Part(parts, name, WINCH + Vector((0, 2.48 * side, 0)))
        trebuchet_wheel(wheel, side)
        wheels.append(wheel)
    far = Part(parts, "Far", light=True, like=[frame, gear, *wheels])
    trebuchet_frame(far)
    trebuchet_gear(far)
    for side in (1, -1):
        trebuchet_wheel(far, side)
    for part in (frame, gear, far):
        part.grounded = True
    arm = Part(parts, "Arm", PIVOT)
    trebuchet_arm(arm)
    trebuchet_arm(Part(parts, "FarArm", PIVOT, arm, True, [arm]))
    weight = Part(parts, "Weight", WEIGHT_AT, arm)
    trebuchet_weight(weight)
    trebuchet_weight(Part(parts, "FarWeight", WEIGHT_AT, weight, True, [weight]))
    stones = Part(parts, "Stones")
    trebuchet_stones(stones)
    trebuchet_stones(Part(parts, "FarStones", (0, 0, 0), stones, True, [stones]))
    stakes(Part(parts, "Stakes", light=True), [(x, y) for x in (-3.6, -1.8, 0, 1.8, 3.6) for y in (-1.6, 1.6)], 0.34)
    return parts


# Ballista. Số đo phải khớp BallistaShape: trục cao 2,4 m, gốc cánh cung ở (1,7; ±0,8; 0,35) trên máng.

RAIL_AT = Vector((0, 0, 2.4))


def ballista_frame(part):
    part.seed("frame")
    for side in (-1, 1):
        beam(part, (-2.5, 1.2 * side, 0.25), (2.5, 1.2 * side, 0.25), 0.42, 0.44)
        for end in (-1, 1):
            beam(part, (1.75 * end, 1.2 * side, 0.4), (0.2 * end, 0.55 * side, 2.2), 0.34, 0.30, PALE if end * side > 0 else WOOD, 0.88)
            lash(part, (1.2 * end, 0.96 * side, 1.1), X_AXIS, 0.17, 0.22, 4)
            lash(part, (1.9 * end, 1.2 * side, 0.25), X_AXIS, 0.23, 0.24, 5)
        beam(part, (-1.35, 0.95 * side, 1.1), (1.35, 0.95 * side, 1.1), 0.24, 0.2, PALE)
        beam(part, (0, 0.5 * side, 1.55), (0, 0.5 * side, 2.8), 0.56, 0.24)
        lash(part, (0, 0.5 * side, 1.95), Z_AXIS, 0.30, 0.14, 4)
        strap(part, (0, 0.63 * side, 2.62), (0, 0.63 * side, 2.72), 0.6, 0.05)
        hoop(part, (0, 0.68 * side, 2.4), Y_AXIS, 0.2, 0.05)
        log(part, (0, 0.6 * side, 2.4), (0, 0.76 * side, 2.4), 0.17, 0.16, IRON, 12, 0.2)
    for x in (-1.9, 1.9):
        beam(part, (x, -1.5, 0.27), (x, 1.5, 0.27), 0.36)
    for x in (-1.15, 1.15):
        beam(part, (x, -1.05, 1.1), (x, 1.05, 1.1), 0.22, surface=PALE)
    beam(part, (0, -0.8, 1.65), (0, 0.8, 1.65), 0.34)
    beam(part, (0, -1.25, 0.25), (0, 1.25, 0.25), 0.34)
    beam(part, (0, 0, 0.3), (0, 0, 1.7), 0.32, surface=PALE)
    log(part, (0, -0.72, 2.4), (0, 0.72, 2.4), 0.13, 0.13, IRON, 10, 0.2)
    # Cột cờ buộc vào đà ngang sau.
    log(part, (-1.9, 1.3, 0.3), (-1.9, 1.3, 7.5), 0.11, 0.07, WOOD, 8, 0.5)
    lash(part, (-1.9, 1.3, 0.75), Z_AXIS, 0.11, 0.11, 5, 0.035)


def ballista_rail(part):
    part.seed("rail")

    def at(x, y, z):
        return RAIL_AT + Vector((x, y, z))

    beam(part, at(-2.8, 0, 0.15), at(3.2, 0, 0.15), 0.38, 0.48)
    for side in (-1, 1):
        beam(part, at(-2.7, 0.17 * side, 0.45), at(3.1, 0.17 * side, 0.45), 0.24, 0.12, PALE)
    for x, turns in ((-1.4, 5), (0.75, 5), (2.75, 4)):
        lash(part, at(x, 0, 0.25), X_AXIS, 0.33, 0.24, turns)
    # Khung cung: hai xà ngang kẹp hai bó thừng xoắn.
    for z in (-0.35, 1.05):
        beam(part, at(1.7, -1.25, z), at(1.7, 1.25, z), 0.34, 0.44, WOOD if z < 0 else PALE)
        for y in (-1.15, 1.15):
            strap(part, at(1.7, y - 0.05, z), at(1.7, y + 0.05, z), 0.38, 0.48)
    for side in (-1, 1):
        for y in (0.44, 1.14):
            beam(part, at(1.7, y * side, -0.3), at(1.7, y * side, 1.0), 0.34, 0.18)
        strands = 8
        for k in range(strands):
            turn = math.tau * k / strands
            cord(part, [at(1.7 + math.cos(turn + s * 2.2) * 0.14, 0.8 * side + math.sin(turn + s * 2.2) * 0.14, -0.3 + 1.3 * s)
                for s in (i / 4 for i in range(5))], 0.065)
        for z in (-0.64, 1.22):
            log(part, at(1.7, 0.8 * side, z), at(1.7, 0.8 * side, z + 0.12), 0.27, 0.27, IRON, 12, 0.2)
        beam(part, at(1.55, 0.44 * side, 1.0), at(-0.3, 0.24 * side, 0.4), 0.16, surface=PALE)
    # Tời căng dây ở đuôi máng.
    log(part, at(-2.5, -0.8, 0.0), at(-2.5, 0.8, 0.0), 0.13, 0.13, PALE, 10, 0.4)
    for side in (-1, 1):
        lash(part, at(-2.5, 0.42 * side, 0.0), Y_AXIS, 0.14, 0.14, 4, 0.035)
        for turn in (0.6, 0.6 + math.pi * 0.5):
            out = Vector((math.cos(turn), 0, math.sin(turn))) * 0.55
            log(part, at(-2.5, 0.74 * side, 0) - out, at(-2.5, 0.74 * side, 0) + out, 0.05, 0.045, PALE, 7, 0.8)


def ballista_bow(part, side):
    """Cong nhẹ về trước, đầu cánh vẫn nằm trên trục ngang."""
    part.seed("bow%d" % side)
    root = part.at
    middle, tip = root + Vector((0.14, 1.65 * side, 0)), root + Vector((0, 3.2 * side, 0))
    beam(part, root, middle, 0.38, 0.42, PALE, 0.85)
    beam(part, root.lerp(middle, 0.97), tip, 0.32, 0.35, PALE, 0.6)
    for start, end, place, half, turns in ((root, middle, 0.35, 0.19, 5), (root, middle, 0.95, 0.17, 6), (middle, tip, 0.5, 0.135, 4),
            (middle, tip, 0.93, 0.105, 3)):
        lash(part, start.lerp(end, place), end - start, half * 0.95, half * 1.05, turns, 0.035)


def ballista():
    parts = []
    frame = Part(parts, "Frame")
    ballista_frame(frame)
    far = Part(parts, "Far", light=True, like=[frame])
    ballista_frame(far)
    frame.grounded = far.grounded = True
    rail = Part(parts, "Rail", RAIL_AT)
    ballista_rail(rail)
    ballista_rail(Part(parts, "FarRail", RAIL_AT, rail, True, [rail]))

    slide = RAIL_AT + Vector((-2.0, 0, 0))
    slider = Part(parts, "Slider", slide, rail)
    strap(slider, slide + Vector((-0.25, 0, 0.57)), slide + Vector((0.25, 0, 0.57)), 0.3, 0.6)
    strap(slider, slide + Vector((-0.22, 0, 0.78)), slide + Vector((-0.02, 0, 0.78)), 0.24, 0.24)

    bolt = Part(parts, "Bolt", slide, slider)
    log(bolt, slide + Vector((0.2, 0, 0.75)), slide + Vector((3.2, 0, 0.75)), 0.09, 0.09, PALE, 8, 0.3)
    log(bolt, slide + Vector((3.05, 0, 0.75)), slide + Vector((3.65, 0, 0.75)), 0.19, 0.01, IRON, 6, 0.0, 1)
    for angle in (90, 210, 330):
        out = Vector((0, math.cos(math.radians(angle)), math.sin(math.radians(angle))))
        middle = slide + Vector((0.55, 0, 0.75)) + out * 0.18
        beam(bolt, middle - X_AXIS * 0.3, middle + X_AXIS * 0.3, 0.04 + 0.22 * abs(out.z), 0.04 + 0.22 * abs(out.y),
            LEATHER, rough=0.0, pieces=1)

    for name, side in (("BowLeft", 1), ("BowRight", -1)):
        at = RAIL_AT + Vector((1.7, 0.8 * side, 0.35))
        bow = Part(parts, name, at, rail)
        ballista_bow(bow, side)
        ballista_bow(Part(parts, "Far" + name, at, bow, True, [bow]), side)
    stakes(Part(parts, "Stakes", light=True), [(x, y) for x in (-2.2, 0, 2.2) for y in (-1.2, 1.2)], 0.3)
    return parts


MODELS = {"trebuchet": trebuchet, "ballista": ballista}


# Dựng lưới và bóng khe


def ray_directions():
    """Rải đều trên mặt cầu."""
    result = []
    for i in range(RAYS):
        z = 1 - 2 * (i + 0.5) / RAYS
        flat = math.sqrt(1 - z * z)
        result.append(Vector((flat * math.cos(i * 2.39996), flat * math.sin(i * 2.39996), z)))
    return result


def open_sky(part, mesh):
    """Mỗi đỉnh còn thấy bao nhiêu phần trời, 1 là không bị gì che."""
    points, faces = [], []
    for each in [part, *part.beside]:
        first = len(points)
        points += [p - part.at for p in each.points]
        faces += [[first + i for i in face] for face in each.faces]
    tree = BVHTree.FromPolygons(points, faces)
    directions = ray_directions()
    shades = []
    for vert in mesh.vertices:
        start = vert.co + vert.normal * 0.02
        total = blocked = 0.0
        for direction in directions:
            facing = direction.dot(vert.normal)
            if facing <= 0.05:
                continue
            total += facing
            distance = tree.ray_cast(start, direction, RAY_REACH)[3]
            if distance is not None:
                blocked += facing * (1 - (distance / RAY_REACH) ** 0.7)
        shade = 1 - SHADE * blocked / total
        if part.grounded:
            shade *= 1 - GROUND_SHADE * (1 - min(1, max(0, vert.co.z / GROUND_REACH)))
        shades.append(shade)
    return shades


def tones(mesh, shades, sums=None):
    """Tổng (độ sáng × diện tích, diện tích) theo từng chất liệu."""
    sums = {} if sums is None else sums
    for face in mesh.polygons:
        light, area = sums.get(face.material_index, (0.0, 0.0))
        mean = sum(shades[i] for i in face.vertices) / len(face.vertices)
        sums[face.material_index] = (light + mean * face.area, area + face.area)
    return sums


def build(name):
    """Dựng một máy vào cảnh trống, trả về số tam giác bản đủ và bản nhẹ."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    materials = [bpy.data.materials.new(surface) for surface in SURFACES]
    parts = MODELS[name]()
    meshes, shades, objects = {}, {}, {}
    for part in parts:
        mesh = meshes[part] = bpy.data.meshes.new(part.name)
        mesh.from_pydata([p - part.at for p in part.points], [], part.faces)
        for material in materials:
            mesh.materials.append(material)
        layer = mesh.uv_layers.new(name="UVMap")
        for face, uvs, surface in zip(mesh.polygons, part.uvs, part.surfaces):
            face.material_index = SURFACES.index(surface)
            face.use_smooth = True
            for corner, uv in zip(face.loop_indices, uvs):
                layer.data[corner].uv = uv
        solid = bmesh.new()
        solid.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(solid, faces=solid.faces[:])
        solid.to_mesh(mesh)
        solid.free()
        mesh.update()
        mesh.set_sharp_from_angle(angle=math.radians(part.sharp_deg))
        shades[part] = open_sky(part, mesh)
    for part in parts:
        mesh, values = meshes[part], shades[part]
        if part.like:
            # Bản nhẹ ít đỉnh nên bóng khe khác đi; kéo về đúng độ sáng trung bình của bản đủ.
            wanted = {}
            for near in part.like:
                tones(meshes[near], shades[near], wanted)
            own = tones(mesh, values)
            scale = {}
            for face in mesh.polygons:
                i = face.material_index
                for v in face.vertices:
                    scale[v] = wanted[i][0] / wanted[i][1] / (own[i][0] / own[i][1])
            values = [min(1.0, value * scale[i]) for i, value in enumerate(values)]
        colors = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        for item, value in zip(colors.data, values):
            item.color = (value, value, value, 1.0)
        mesh.color_attributes.active_color = colors
        thing = objects[part] = bpy.data.objects.new(part.name, mesh)
        thing.location = part.at - (part.parent.at if part.parent else Vector())
        thing.parent = objects.get(part.parent)
        bpy.context.collection.objects.link(thing)
    replaced = {near for part in parts for near in part.like}
    near = sum(part.triangles() for part in parts if not part.like)
    far = sum(part.triangles() for part in parts if part not in replaced)
    for part in parts:
        print("  %s: %d" % (part.name, part.triangles()))
    return near, far
