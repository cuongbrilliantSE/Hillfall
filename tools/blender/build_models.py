"""Dựng các mô hình của game và xuất ra .glb.

    blender -b --factory-startup -P tools/blender/build_models.py -- assets/models [tên...]

Không ghi tên thì dựng tất cả. Chạy lại ra đúng file cũ.
Mét; trước là +X, trên là +Z, bên trái là +Y (trong Godot là -Z). Gốc ở giữa chân máy.
Màu nằm ở đỉnh, cả mô hình chung một vật liệu, nên mỗi phần chỉ tốn một lượt vẽ. Riêng cờ của
thành là vật liệu thứ hai, để game thay bằng vải màu phe. Hai cỗ máy có ảnh, dựng trong machines.py;
người có bộ xương, và đồ nghề của dân làng, dựng trong people.py; các vật của làng dựng trong village.py;
cây cỏ dựng trong foliage.py.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
import foliage
import machines
import people
import village

WOOD = "6c5035"
DARK_WOOD = "493727"
IRON = "524c46"
LEATHER = "6b4a30"
STONE = "a39c8e"
BOULDER = "56564c"
MOSS = "46502e"
MASONRY = "918169"
TRIM = "a3947a"
DARK_HOLE = "1d1915"
SLATE = "5a4636"
FRAME_WOOD = "2b2118"
TABLE_WOOD = "2a2018"
BRASS = "4d4130"
PARCHMENT = "a68d62"

# Mỗi thanh sáng tối lệch nhau một chút; cạnh vát sáng hơn để khối nổi rõ từ xa.
TONE_SPREAD = 0.12
EDGE_LIGHT = 1.35
# Cạnh gập quá góc này thì để sắc, không làm mượt.
SHARP_DEG = 40.0


def linear(tone):
    """Màu viết kiểu web đổi sang giá trị tuyến tính, là thứ glTF lưu ở đỉnh."""
    values = (int(tone[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in values)


class Part:
    """Một phần quay hoặc ẩn riêng: gom nhiều khối thành một lưới, gốc là điểm xoay."""

    def __init__(self, model, name, at=(0, 0, 0), parent=None):
        self.model = model
        self.name = name
        self.at = at
        self.parent = parent
        self.points = []
        self.faces = []
        self.colors = []
        # Số thứ tự các mặt là vải cờ.
        self.cloth = set()
        model.parts.append(self)

    def add(self, solid, tone, bright=()):
        """Nhập một khối bmesh rồi bỏ nó đi; các mặt trong `bright` sáng hơn."""
        shade = 1.0 + self.model.rng.uniform(-TONE_SPREAD, TONE_SPREAD)
        color = [v * shade for v in linear(tone)]
        lit = [min(v * EDGE_LIGHT, 1.0) for v in color]
        first = len(self.points)
        solid.verts.index_update()
        self.points.extend(v.co.copy() for v in solid.verts)
        for face in solid.faces:
            self.faces.append([first + v.index for v in face.verts])
            self.colors.append(lit if face in bright else color)
        solid.free()


    def face(self, corners, color):
        """Thêm một mặt lẻ, màu tuyến tính cho sẵn."""
        first = len(self.points)
        self.points.extend(Vector(corner) for corner in corners)
        self.faces.append(list(range(first, len(self.points))))
        self.colors.append(color)


class Model:
    def __init__(self, name):
        self.parts = []
        self.rng = random.Random(name)

    def part(self, name, at=(0, 0, 0), parent=None):
        return Part(self, name, at, parent)


# Khối cơ bản


def frame_of(start, end):
    """Hệ trục có Z chạy từ `start` tới `end`, Y nằm ngang máy (thanh ngang máy thì Y dọc máy)."""
    along = (end - start).normalized()
    side = Vector((0, 1, 0)) if abs(along.y) < 0.9 else Vector((1, 0, 0))
    side = (side - along * side.dot(along)).normalized()
    turn = Matrix((side.cross(along), side, along)).transposed().to_4x4()
    return Matrix.Translation(start) @ turn


def beam(part, start, end, thick, tone, width=None, taper=1.0, bevel=0.05):
    """Thanh nối hai điểm. `width` là bề ngang máy, `taper` là tỉ lệ thu nhỏ ở đầu `end`."""
    start, end = Vector(start), Vector(end)
    half = Vector((thick * 0.5, (width or thick) * 0.5))
    pose = frame_of(start, end)
    solid = bmesh.new()
    rings = []
    for z, scale in ((0.0, 1.0), ((end - start).length, taper)):
        rings.append([solid.verts.new(pose @ Vector((x * half.x * scale, y * half.y * scale, z)))
            for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    low, high = rings
    solid.faces.new(low[::-1])
    solid.faces.new(high)
    for i in range(4):
        j = (i + 1) % 4
        solid.faces.new((low[i], low[j], high[j], high[i]))
    bright = ()
    if bevel > 0.0:
        bright = set(bmesh.ops.bevel(solid, geom=solid.edges[:], offset=bevel, segments=1,
            profile=0.5, affect="EDGES")["faces"])
    part.add(solid, tone, bright)


def box(part, center, size, tone, bevel=0.05):
    """Khối hộp thẳng theo ba trục."""
    x, y, z = center
    beam(part, (x, y, z - size[2] * 0.5), (x, y, z + size[2] * 0.5), size[0], tone, size[1], bevel=bevel)



def cylinder(part, start, end, radius, tone, radius_end=None, sides=10):
    start, end = Vector(start), Vector(end)
    depth = (end - start).length
    solid = bmesh.new()
    bmesh.ops.create_cone(solid, cap_ends=True, segments=sides, radius1=radius,
        radius2=radius if radius_end is None else radius_end, depth=depth,
        matrix=frame_of(start, end) @ Matrix.Translation((0, 0, depth * 0.5)))
    part.add(solid, tone)



# Đá: một phần tên Prop, gốc ở mặt đất, chân cắm sâu xuống để không hở trên dốc.


def boulder(part, center, size, tone=BOULDER, corners=20):
    """Tảng đá nhiều mặt phẳng: bao lồi của các điểm rải trên hình bầu."""
    rng = part.model.rng
    solid = bmesh.new()
    for _ in range(corners):
        out = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
        solid.verts.new(Vector(center) + Vector(out[i] * size[i] * 0.5 for i in range(3)))
    solid.verts.index_update()
    bmesh.ops.convex_hull(solid, input=solid.verts[:])
    bmesh.ops.delete(solid, geom=[v for v in solid.verts if not v.link_faces], context="VERTS")
    solid.normal_update()
    mossy = [face.normal.z > 0.62 for face in solid.faces]
    first = len(part.colors)
    part.add(solid, tone)
    # Mặt ngửa lên phủ rêu.
    for i, covered in enumerate(mossy):
        if covered:
            part.colors[first + i] = [v * rng.uniform(0.85, 1.15) for v in linear(MOSS)]


def rock_a(model):
    boulder(model.part("Prop"), (0, 0, 0.35), (2.8, 2.2, 2.3), corners=26)


def rock_b(model):
    prop = model.part("Prop")
    boulder(prop, (0.2, 0, 0.3), (2.4, 2.1, 1.9))
    boulder(prop, (-1.35, 0.5, 0.1), (1.2, 1.3, 1.1), corners=14)
    boulder(prop, (0.7, -1.35, 0.05), (0.9, 0.8, 0.8), corners=12)


def rock_c(model):
    """Mỏm đá dựng đứng."""
    prop = model.part("Prop")
    boulder(prop, (0, 0, 0.8), (1.9, 1.7, 3.8))
    boulder(prop, (0.95, 0.55, 0.4), (1.7, 1.6, 2.4))
    boulder(prop, (-0.8, -0.7, 0.2), (1.6, 1.4, 1.7), corners=16)


def rock_d(model):
    """Hai phiến đá bẹt chồng lệch nhau."""
    prop = model.part("Prop")
    boulder(prop, (0, 0, 0.15), (3.6, 2.6, 1.3), corners=24)
    boulder(prop, (0.45, 0.2, 0.75), (2.2, 1.7, 1.0))


# Thành: mười khối rời, gốc mỗi khối ở mặt đất giữa chân nó. Cả thành nằm trong ô vuông 24 m.

# Móng cắm sâu dưới đất, để hố bên cạnh không làm khối hở đáy.
FOOTING = 6.0
STONE_LONG, STONE_HIGH = 1.25, 0.62


def masonry(part, center, size, low, high, tone=MASONRY, batter=0.0):
    """Khối xây hộp: mặt ngoài ghép từ các viên đá lệch mạch, mỗi viên một sắc. `batter` là độ
    choãi của chân tường, mét. Móng xây bằng đá hộc to và tối hơn, chỉ lộ ra khi khối đổ hay cạnh hố."""
    rng = part.model.rng
    x, y = center
    # Lõi kín ngay sau lớp đá, để mạch ghép không lọt sáng.
    inset = 0.04
    beam(part, (x, y, -FOOTING), (x, y, high - inset), size[0] - inset * 2, tone, size[1] - inset * 2, bevel=0.0)
    base = linear(tone)
    rows = max(1, round((high - low) / STONE_HIGH))
    courses = [low + (high - low) * row / rows for row in range(rows + 1)]
    if low < 0:
        # Các hàng đá hộc của móng nằm dưới hàng đầu tiên.
        courses = [-FOOTING, (low - FOOTING) * 0.65, (low - FOOTING) * 0.35 + low * 0.3] + courses
    for turn in range(4):
        across, deep = (size[1], size[0]) if turn % 2 == 0 else (size[0], size[1])
        out = Vector((math.cos(turn * math.pi / 2), math.sin(turn * math.pi / 2), 0))
        side = Vector((-out.y, out.x, 0))
        count = max(1, round(across / STONE_LONG))

        def spot(along, z):
            spread = batter * min(1.0, max(0.0, 1.0 - (z - low) / 2.4))
            along *= 1.0 + 2.0 * spread / across
            return Vector((x, y, z)) + out * (deep * 0.5 + spread) + side * along

        for row, (z0, z1) in enumerate(zip(courses, courses[1:])):
            # Hàng lẻ lệch nửa viên.
            cuts = [-0.5] + [(i + (0.5 if row % 2 else 0.0)) / count - 0.5
                for i in range(0 if row % 2 else 1, count)] + [0.5]
            for a, b in zip(cuts, cuts[1:]):
                shade = rng.uniform(0.8, 1.14) * (0.72 + 0.28 * min(1.0, max(0.0, z0 - low + 0.6) / 3.0))
                if rng.random() < 0.07:
                    shade *= 0.72
                warm = rng.uniform(-0.05, 0.05)
                color = [base[0] * shade * (1 + warm), base[1] * shade, base[2] * shade * (1 - warm)]
                a *= across
                b *= across
                part.face((spot(a, z0), spot(b, z0), spot(b, z1), spot(a, z1)), color)


def merlons(part, start, end, z, count, thick=0.55, high=1.25, share=0.58):
    """Hàng răng tường từ `start` tới `end`, hai đầu đều là răng."""
    start, end = Vector((*start, z)), Vector((*end, z))
    pitch = (end - start).length / (count - 1 + share)
    along = (end - start).normalized()
    for i in range(count):
        middle = start + along * pitch * (i + share * 0.5)
        size = [thick, thick, high]
        size[0 if abs(along.x) > 0.5 else 1] = pitch * share
        box(part, middle + Vector((0, 0, high * 0.5)), size, TRIM if i % 3 else MASONRY, bevel=0.09)


def crown(part, center, size, z, count):
    """Đỉnh tháp: vành đá nhô ra trên hàng con sơn, rồi răng tường bốn phía."""
    x, y = center
    over = 0.32
    wide, deep = size[0] + over * 2, size[1] + over * 2
    for turn in range(4):
        across = size[1] if turn % 2 == 0 else size[0]
        reach = (size[0] if turn % 2 == 0 else size[1]) * 0.5 + over * 0.45
        out = Vector((round(math.cos(turn * math.pi / 2)), round(math.sin(turn * math.pi / 2)), 0))
        side = Vector((-out.y, out.x, 0))
        brackets = max(3, round(across / 1.0))
        for i in range(brackets):
            at = Vector((x, y, z - 0.35)) + out * reach + side * across * ((i + 0.5) / brackets - 0.5)
            box(part, at, (0.36, 0.36, 0.7), TRIM, bevel=0.0)
    box(part, (x, y, z + 0.2), (wide, deep, 0.42), TRIM, bevel=0.08)
    # Sàn lát tối, để răng tường nổi lên khi nhìn từ trên xuống.
    box(part, (x, y, z + 0.44), (wide - 1.2, deep - 1.2, 0.08), SLATE, bevel=0.0)
    thick = 0.55
    half_x, half_y = wide * 0.5 - thick * 0.5, deep * 0.5 - thick * 0.5
    for side in (-1, 1):
        merlons(part, (x - wide * 0.5, y + half_y * side), (x + wide * 0.5, y + half_y * side), z + 0.4, count[0], thick)
        # Hai góc đã có răng của cạnh kia.
        inner = half_y - thick * 0.5 - 0.55
        merlons(part, (x + half_x * side, y - inner), (x + half_x * side, y + inner), z + 0.4, max(1, count[1] - 2), thick)


def slit(part, at, out, high=1.5, wide=0.34):
    """Lỗ châu mai: khe tối trong khung đá sáng, trên mặt tường hướng `out` (x, y)."""
    at, out = Vector(at), Vector((*out, 0))
    size = lambda thick, across, tall: ((thick, across, tall) if abs(out.x) > 0.5 else (across, thick, tall))
    box(part, at, size(0.16, wide + 0.4, high + 0.4), TRIM, bevel=0.0)
    box(part, at + out * 0.05, size(0.16, wide, high), DARK_HOLE, bevel=0.0)


def pole_flag(part, x, y, low, high, reach=4.2, tall=2.4):
    """Cột cờ và lá cờ thẳng về +X. Ở vải cờ, kênh đỏ của màu là khoảng cách tới cột chia cho 5 m."""
    cylinder(part, (x, y, low), (x, y, high), 0.14, DARK_WOOD, 0.09, sides=6)
    top = high - 0.15
    steps = 6
    for i in range(steps):
        a, b = reach * i / steps, reach * (i + 1) / steps
        # Đuôi cờ thuôn dần.
        ha, hb = (tall * (1.0 - 0.45 * s / reach) for s in (a, b))
        cloth_face(part, ((x + a, y, top - tall * 0.5 - ha * 0.5), (x + b, y, top - tall * 0.5 - hb * 0.5),
            (x + b, y, top - tall * 0.5 + hb * 0.5), (x + a, y, top - tall * 0.5 + ha * 0.5)), (a, b, b, a))


def cloth_face(part, corners, reaches):
    part.cloth.add(len(part.faces))
    part.face(corners, [(reach / 5.0, 0.0, 0.0) for reach in reaches])


def banner(part, at, out, wide, tall):
    """Cờ rủ treo sát tường, đuôi nhọn; không bay theo gió."""
    at, out = Vector(at), Vector((*out, 0))
    side = Vector((-out.y, out.x, 0))
    down = Vector((0, 0, -tall))
    left, right = at - side * wide * 0.5, at + side * wide * 0.5
    beam(part, left - side * 0.15 + out * 0.05, right + side * 0.15 + out * 0.05, 0.14, DARK_WOOD, bevel=0.0)
    front = out * 0.08
    cloth_face(part, (left + down * 0.8 + front, at + down + front, right + down * 0.8 + front, right + front, left + front), (0,) * 5)


def lean_to(part, x0, x1, y0, y1, eave, ridge):
    """Nhà gỗ dựa tường, mái dốc dọc theo Y: thấp ở y0, cao ở y1."""
    box(part, ((x0 + x1) * 0.5, (y0 + y1) * 0.5, eave * 0.5 - 0.6), (x1 - x0, abs(y1 - y0) * 0.86, eave + 1.2), WOOD, bevel=0.0)
    strips = 5
    for i in range(strips):
        x = x0 - 0.25 + (x1 - x0 + 0.5) * (i + 0.5) / strips
        out = 0.35 if y1 > y0 else -0.35
        beam(part, (x, y0 - out, eave), (x, y1, ridge), 0.2, SLATE, (x1 - x0 + 0.5) / strips - 0.04, bevel=0.0)


def tower(model, name, x, y, flag=False):
    part = model.part(name, (x, y, 0))
    size = (4.7, 4.7)
    masonry(part, (0, 0), size, -1.2, 11.6, batter=0.25)
    box(part, (0, 0, 7.4), (4.95, 4.95, 0.28), TRIM, bevel=0.06)
    crown(part, (0, 0), size, 11.6, (4, 4))
    face = 2.35
    for out in ((1 if x > 0 else -1, 0), (0, 1 if y > 0 else -1)):
        slit(part, (out[0] * face, out[1] * face, 9.4), out)
        slit(part, (out[0] * face, out[1] * face, 4.9), out)
    if flag:
        pole_flag(part, 0, 0, 11.9, 18.6)


def wall(part, center, along_x, length, high=6.4, thick=1.7, count=7, outward=1):
    """Một đoạn tường có răng ở mép ngoài và lối đi phía trong."""
    x, y = center
    size = (length, thick) if along_x else (thick, length)
    masonry(part, center, size, -1.2, high)
    lip = [size[0], size[1], 0.36]
    lip[1 if along_x else 0] += 0.4
    box(part, (x, y, high + 0.12), lip, TRIM, bevel=0.07)
    edge = outward * (thick * 0.5 - 0.1)
    if along_x:
        merlons(part, (x - length * 0.5, y + edge), (x + length * 0.5, y + edge), high + 0.3, count)
    else:
        merlons(part, (x + edge, y - length * 0.5), (x + edge, y + length * 0.5), high + 0.3, count)


def castle(model):
    corner = 9.1
    for name, x, y in (("Tower1", 1, 1), ("Tower2", 1, -1), ("Tower3", -1, 1), ("Tower4", -1, -1)):
        tower(model, name, corner * x, corner * y, flag=x < 0)
    reach = corner * 2 - 4.4

    # Tường trước chừa chỗ cho cổng.
    front = model.part("Wall1", (corner, 0, 0))
    for side in (-1, 1):
        wall(front, (0, side * 4.7), False, 4.4, count=3)
    for name, side in (("Wall2", 1), ("Wall3", -1)):
        part = model.part(name, (0, corner * side, 0))
        wall(part, (0, 0), True, reach, outward=side)
        lean_to(part, -5.6, 0.6, -3.4 * side, -0.8 * side, 2.5, 4.3)
        for x in (-3.6, 0, 3.6):
            slit(part, (x, 0.85 * side, 4.2), (0, side), 1.2)
    back = model.part("Wall4", (-corner, 0, 0))
    wall(back, (0, 0), False, reach, outward=-1)

    keep = model.part("Keep", (-2.6, 0, 0))
    size = (8.2, 8.6)
    masonry(keep, (0, 0), size, -1.2, 16.4, batter=0.4)
    for z in (6.6, 11.8):
        box(keep, (0, 0, z), (size[0] + 0.25, size[1] + 0.25, 0.3), TRIM, bevel=0.06)
    # Trụ ốp bốn góc.
    for x in (-1, 1):
        for y in (-1, 1):
            masonry(keep, (x * 3.75, y * 3.95), (1.5, 1.5), -1.2, 16.4, TRIM)
    crown(keep, (0, 0), size, 16.4, (6, 6))
    # Chòi canh mái nhọn ở một góc, cao hơn cả.
    masonry(keep, (-2.3, -2.4), (3.3, 3.3), 16.4, 20.2)
    crown(keep, (-2.3, -2.4), (3.3, 3.3), 20.2, (3, 3))
    pole_flag(keep, -2.3, -2.4, 20.4, 27.4, 4.8, 2.7)
    for out, half in (((1, 0), 4.1), ((-1, 0), 4.1), ((0, 1), 4.3), ((0, -1), 4.3)):
        for shift in (-1.9, 1.9):
            for z in (9.3, 14.2):
                slit(keep, (out[0] * half + abs(out[1]) * shift, out[1] * half + abs(out[0]) * shift, z), out, 1.7, 0.5)
    banner(keep, (4.2, 0, 15.6), (1, 0), 2.0, 6.4)

    gate = model.part("Gate", (corner + 0.1, 0, 0))
    masonry(gate, (0, 0), (4.6, 5.8), -1.2, 9.0)
    crown(gate, (0, 0), (4.6, 5.8), 9.0, (4, 5))
    # Vòm cổng: khung đá, lòng tối, hai cánh gỗ.
    face = 2.3
    box(gate, (face, 0, 1.6), (0.3, 3.5, 4.4), TRIM, bevel=0.0)
    cylinder(gate, (face - 0.15, 0, 3.8), (face + 0.15, 0, 3.8), 1.75, TRIM, sides=16)
    box(gate, (face + 0.05, 0, 1.5), (0.3, 2.7, 4.6), DARK_HOLE, bevel=0.0)
    cylinder(gate, (face - 0.1, 0, 3.8), (face + 0.2, 0, 3.8), 1.35, DARK_HOLE, sides=16)
    for i in range(6):
        y = -1.1 + 0.44 * i
        beam(gate, (face + 0.16, y, -1.0), (face + 0.16, y, 3.9), 0.14, WOOD, 0.4, bevel=0.0)
    for z in (0.7, 2.7):
        box(gate, (face + 0.24, 0, z), (0.1, 2.6, 0.24), IRON, bevel=0.0)
    for side in (-1, 1):
        banner(gate, (face, 2.3 * side, 7.9), (1, 0), 0.95, 4.6)
    slit(gate, (face, 0, 7.2), (1, 0), 1.3)


# Khung bàn, mặt bàn và đồ vật: gốc ở giữa bàn, ngang mặt đất.

BOARD = (512.0, 320.0)
TABLE_TOP = -11.0
# Mặt cắt khung: cách mép bàn, độ cao.
FRAME_EDGE = [(0.0, -6.0), (0.0, 1.9), (0.5, 2.5), (2.1, 2.5), (2.6, 3.0), (7.4, 3.0), (8.0, 2.5),
    (8.0, 0.2), (8.6, -0.4), (10.0, -1.0), (10.6, -1.8), (10.6, -6.6), (11.4, -7.6), (11.4, TABLE_TOP - 0.5)]
FRAME_TONES = [0.7, 1.7, 1.1, 1.8, 1.0, 1.8, 0.85, 1.4, 1.0, 1.6, 0.85, 1.4, 0.8]


def ring(offset):
    """Bốn góc hình chữ nhật cách mép bàn `offset` mét, ngược chiều kim đồng hồ."""
    x, y = BOARD[0] * 0.5 + offset, BOARD[1] * 0.5 + offset
    return [Vector((x, -y, 0)), Vector((x, y, 0)), Vector((-x, y, 0)), Vector((-x, -y, 0))]


def frame(part):
    rng = part.model.rng
    base = linear(FRAME_WOOD)
    for side in range(4):
        length = BOARD[1] if side % 2 == 0 else BOARD[0]
        pieces = round(length / 32)
        for k, (near, far) in enumerate(zip(FRAME_EDGE, FRAME_EDGE[1:])):
            a, b = ring(near[0])[side], ring(near[0])[(side + 1) % 4]
            c, d = ring(far[0])[side], ring(far[0])[(side + 1) % 4]
            for i in range(pieces):
                shade = FRAME_TONES[k] * rng.uniform(0.86, 1.14)
                s, e = i / pieces, (i + 1) / pieces
                rise = [Vector((0, 0, near[1])), Vector((0, 0, far[1]))]
                part.face((c.lerp(d, s) + rise[1], c.lerp(d, e) + rise[1], a.lerp(b, e) + rise[0], a.lerp(b, s) + rise[0]),
                    [v * shade for v in base])


def metal(part):
    """Đai ôm khung cách đều, ke góc, và hàng đinh dọc hai gờ."""
    for side in range(4):
        start, end = ring(0.0)[side], ring(0.0)[(side + 1) % 4]
        along = (end - start).normalized()
        out = Vector((along.y, -along.x, 0))
        length = (end - start).length
        count = round(length / 64)
        spots = [length * i / count for i in range(1, count)]
        for place, half in [(p, 1.3) for p in spots] + [(-5.0, 6.5), (length + 5.0, 6.5)]:
            strip(part, start + along * place, along, out, half)
            for shift in (-half + 0.7, half - 0.7):
                for away in (3.6, 6.4):
                    stud(part, start + along * (place + shift) + out * away + Vector((0, 0, 3.1)), 0.42)
        studs = round(length / 8)
        for i in range(studs):
            stud(part, start + along * length * (i + 0.5) / studs + out * 1.3 + Vector((0, 0, 2.5)), 0.42)


def strip(part, at, along, out, half):
    """Dải sắt uốn theo mặt cắt khung, nhô ra 0,1 m."""
    color = [v * part.model.rng.uniform(0.85, 1.15) for v in linear(BRASS)]
    profile = [(offset, z + 0.12) for offset, z in FRAME_EDGE[2:9]]
    for near, far in zip(profile, profile[1:]):
        low, high = (at + out * (p[0] + (0.12 if p[1] < 2.6 and p[0] > 7 else 0.0)) + Vector((0, 0, min(p[1], 3.01 if half < 0 else p[1]))) for p in (near, far))
        part.face((high - along * half, high + along * half, low + along * half, low - along * half), color)


def stud(part, at, radius):
    cone = bmesh.new()
    bmesh.ops.create_cone(cone, cap_ends=False, segments=6, radius1=radius, radius2=radius * 0.45, depth=0.3,
        matrix=Matrix.Translation(at + Vector((0, 0, 0.1))))
    cone.verts.ensure_lookup_table()
    top = sorted(cone.verts, key=lambda v: -v.co.z)[:6]
    bmesh.ops.contextual_create(cone, geom=top)
    part.add(cone, BRASS)


def scroll(part, start, end, radius, sheet=0.0):
    """Cuộn giấy nằm giữa hai điểm trên mặt bàn; `sheet` là bề dài phần giấy mở ra."""
    start, end = (Vector((*p, TABLE_TOP + radius)) for p in (start, end))
    along = (end - start).normalized()
    side = Vector((-along.y, along.x, 0))
    turns, steps = 2.25, 36
    color = linear(PARCHMENT)
    rim = []
    for i in range(steps + 1):
        angle = math.tau * turns * i / steps - math.pi * 0.5
        reach = radius * (1.0 - 0.6 * i / steps)
        rim.append(side * math.cos(angle) * reach + Vector((0, 0, math.sin(angle) * reach)))
    if sheet:
        rim = [rim[0] - side * sheet * (1.0 - i / 4.0) + Vector((0, 0, 0.15)) for i in range(4)] + rim
    for i, (a, b) in enumerate(zip(rim, rim[1:])):
        shade = 0.92 + 0.12 * math.sin(i * 1.7)
        pale = [v * shade for v in color]
        part.face((start + a, end + a, end + b, start + b), pale)
        part.face((start + b, end + b, end + a, start + a), [v * 0.55 for v in pale])
    # Dây buộc.
    if not sheet:
        middle = start.lerp(end, 0.5)
        cylinder(part, middle - along * 1.2, middle + along * 1.2, radius + 0.25, LEATHER, sides=16)


def candle(dish, flame, x, y, high):
    base = TABLE_TOP
    cylinder(dish, (x, y, base), (x, y, base + 1.2), 11.0, BRASS, 12.0, sides=20)
    cylinder(dish, (x, y, base + 1.2), (x, y, base + 2.6), 7.4, BRASS, 6.6, sides=16)
    rng = dish.model.rng
    # Thân nến sáng dần về phía ngọn lửa.
    levels = [2.4, high * 0.45, high * 0.65, high * 0.85, high]
    # Sáp hắt sáng từ bên trong, nên vẽ cùng ngọn lửa, không nhận bóng; càng gần lửa càng sáng.
    for low, top, tone in zip(levels, levels[1:], ("87714e", "a3855a", "c49c60", "e2b468")):
        sides = 16
        for i in range(sides):
            a, b = (math.tau * k / sides for k in (i, i + 1))
            ends = [Vector((x + math.cos(t) * 5.0, y + math.sin(t) * 5.0, base + z)) for z in (low, top) for t in (a, b)]
            flame.face((ends[0], ends[1], ends[3], ends[2]), linear(tone))
    for i in range(9):
        angle = math.tau * i / 9 + rng.uniform(-0.2, 0.2)
        at = Vector((x + math.cos(angle) * 4.9, y + math.sin(angle) * 4.9, 0))
        cylinder(flame, at + Vector((0, 0, base + high - rng.uniform(3, 14))), at + Vector((0, 0, base + high)), 0.5, "cfa263", 0.95, sides=6)
    cylinder(flame, (x, y, base + high - 0.2), (x, y, base + high + 0.05), 5.3, "f3d28c", 4.6, sides=16)
    cylinder(dish, (x, y, base + high), (x, y, base + high + 1.8), 0.3, DARK_HOLE, sides=6)
    rings = [(0.9, 0.35), (2.2, 1.35), (3.6, 1.55), (5.6, 1.0), (8.6, 0.0)]
    colors = [linear(tone) for tone in ("f79a34", "ffc65c", "fff0b8", "ffd27a")]
    for (z0, r0), (z1, r1), color in zip(rings, rings[1:], colors):
        for i in range(10):
            a, b = (math.tau * k / 10 for k in (i, i + 1))
            ends = [Vector((x + math.cos(t) * r, y + math.sin(t) * r, base + high + z)) for z, r in ((z0, r0), (z1, r1)) for t in (a, b)]
            flame.face((ends[0], ends[1], ends[3], ends[2]) if r1 else (ends[0], ends[1], ends[3]), color)


def table(model):
    frame(model.part("Frame"))
    metal(model.part("Metal"))
    top = model.part("Top")
    far = 1500.0
    top.face(((-far, -far, TABLE_TOP), (far, -far, TABLE_TOP), (far, far, TABLE_TOP), (-far, far, TABLE_TOP)), linear(TABLE_WOOD))
    scrolls, dish, flame = model.part("Scrolls"), model.part("Dishes"), model.part("Flames")
    # Mỗi phe thấy cùng một cảnh: đồ vật ở hai góc đối nhau đặt đối xứng qua tâm.
    for s in (-1, 1):
        x, y = BOARD[0] * 0.5 * s, BOARD[1] * 0.5 * s
        candle(dish, flame, x + 78 * s, y + 62 * s, 25.0)
        scroll(scrolls, (x + 26 * s, y + 66 * s), (x - 66 * s, y + 44 * s), 7.0, 26.0)
        scroll(scrolls, (x + 8 * s, y + 92 * s), (x - 70 * s, y + 104 * s), 5.5)
        scroll(scrolls, (x + 52 * s, -y - 30 * s), (x + 44 * s, -y + 62 * s), 6.5, 24.0)


MODELS = {
    "rock_a": rock_a,
    "rock_b": rock_b,
    "rock_c": rock_c,
    "rock_d": rock_d,
    "castle": castle,
    "table": table,
}


# Xuất file


def painted_material(name="Painted"):
    material = bpy.data.materials.new(name)
    material.use_backface_culling = True
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (1, 1, 1, 1)
    shader.inputs["Roughness"].default_value = 0.9
    return material


def build(name):
    """Dựng một mô hình vào cảnh trống, trả về số tam giác."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    model = Model(name)
    MODELS[name](model)
    material, cloth = painted_material(), painted_material("Cloth")
    made = {}
    triangles = 0
    for part in model.parts:
        mesh = bpy.data.meshes.new(part.name)
        mesh.from_pydata(part.points, [], part.faces)
        mesh.materials.append(material)
        colors = mesh.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
        if part.cloth:
            mesh.materials.append(cloth)
        for face, color in zip(mesh.polygons, part.colors):
            face.use_smooth = True
            face.material_index = 1 if face.index in part.cloth else 0
            # Vải cờ có màu riêng ở từng góc, các mặt khác một màu.
            many = color if face.index in part.cloth else [color] * len(face.loop_indices)
            for corner, value in zip(face.loop_indices, many):
                colors.data[corner].color = (*value, 1.0)
        mesh.set_sharp_from_angle(angle=math.radians(SHARP_DEG))
        made[part] = bpy.data.objects.new(part.name, mesh)
        made[part].location = part.at
        made[part].parent = made.get(part.parent)
        bpy.context.collection.objects.link(made[part])
        triangles += sum(len(face) - 2 for face in part.faces)
    return triangles


def export(folder, name):
    textured = next((module for module in (machines, people) if name in module.MODELS), None)
    if name in village.MODELS:
        size = "%d tam giác, vật nhiều nhất %d" % village.build(name)
    elif name in foliage.MODELS:
        size = foliage.build(name)
    else:
        size = "%d tam giác, nhìn xa %d" % textured.build(name) if textured else "%d tam giác" % build(name)
    bpy.ops.export_scene.gltf(filepath=os.path.join(folder, name + ".glb"), export_format="GLB",
        export_yup=True, export_apply=True, export_animations=False, export_vertex_color="ACTIVE")
    print("%s: %s" % (name, size))


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not args:
        sys.exit("Thiếu thư mục xuất: ... -- assets/models [tên...]")
    known = [*machines.MODELS, *people.MODELS, *village.MODELS, *foliage.MODELS, *MODELS]
    folder, names = os.path.abspath(args[0]), args[1:] or known
    unknown = [name for name in names if name not in known]
    if unknown:
        sys.exit("Không có mô hình: %s. Các tên có sẵn: %s" % (", ".join(unknown), ", ".join(known)))
    os.makedirs(folder, exist_ok=True)
    for name in names:
        export(folder, name)


main()
