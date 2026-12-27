"""Làng trung cổ: nhà khung gỗ trát vữa, lều mái tranh, kho thóc và các chỗ làm việc.

Dùng qua build_models.py. Mét; trước là +X, trên là +Z, bên trái là +Y; cửa và mặt làm việc hướng +X.
Mỗi vật là một lưới riêng, gốc ở mặt đất giữa chân nó; chỗ đặt nằm trong scripts/village_layout.gd.
Mặt lưới mang tên chất liệu của Surfaces, thêm "Cloth" (vải màu phe) và "Fire" (lửa tự sáng).
"""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

import machines
from machines import IRON, LEATHER, PALE, ROPE, STONE, WOOD, beam, log

MASONRY, PLASTER, PLANKS, THATCH, SHINGLE = "masonry", "plaster", "planks", "thatch", "shingle"
CLOTH, FIRE = "Cloth", "Fire"
# Màu đỉnh trong file chỉ chứa tới 1, nên chia sẵn cho mức này; COLOR_LEVEL trong scripts/village_view.gd
# và LEVEL trong shaders/fire.gdshader nhân lại.
COLOR_LEVEL = 2.5
# Một ảnh phủ mấy mét bề mặt.
WRAP = {WOOD: 1.5, MASONRY: 2.6, PLASTER: 3.0, PLANKS: 1.9, THATCH: 2.0, SHINGLE: 2.2, STONE: 1.4, LEATHER: 1.0, IRON: 0.8, PALE: 1.5}
# Móng cắm sâu, để dốc và hố bên cạnh không làm nhà hở đáy; cọc nhỏ thì nông hơn.
FOOTING = 4.2
STAKE = 2.6

DARK = (0.05, 0.045, 0.04)
OLD_WOOD = (0.58, 0.51, 0.44)
STRAW = (1.25, 1.08, 0.74)
STONEWORK = (1.2, 1.1, 0.98)
SOIL = (0.24, 0.17, 0.115)
UPRIGHT = Matrix.Identity(4)
# Quay để mặt -Y của nhà dựng dọc theo X thành mặt trước.
SIDEWAYS = Matrix.Rotation(math.pi / 2, 4, "Z")


class Block(machines.Part):
    """Một vật của làng. `turn` xoay mọi thứ thêm vào sau đó, `tint` nhân vào ảnh."""

    def __init__(self, parts, name):
        super().__init__(parts, name, light=True)
        self.grounded = True
        self.turn = UPRIGHT
        self.tint = (1.0, 1.0, 1.0)
        self.tints = []
        # Thanh có hai đầu nằm khuất thì khỏi bịt.
        self.hidden_ends = False

    def loft(self, rings, around, along, surface, caps=True):
        super().loft([[self.turn @ Vector(p) for p in ring] for ring in rings], around, along, surface, caps and not self.hidden_ends)
        self._paint()

    def _paint(self):
        self.tints += [self.tint] * (len(self.points) - len(self.tints))

    def vary(self, tint, spread=0.1):
        """Đặt màu, mỗi lần sáng tối lệch nhau một chút."""
        shade = 1 + self.rng.uniform(-spread, spread)
        self.tint = tuple(v * shade for v in tint)

    def quad(self, a, b, c, d, surface, uvs=None):
        """Một mặt; `a`, `b` là cạnh dưới, nhìn từ ngoài đi ngược chiều kim đồng hồ."""
        first = len(self.points)
        self.points += [self.turn @ Vector(p) for p in (a, b, c, d)]
        self._face([first, first + 1, first + 2, first + 3], uvs or [(0, 0)] * 4, surface)
        self._paint()

    def sheet(self, a, b, c, d, surface, step=1.2, fixed=None):
        """Mặt lớn chia ô chừng `step` mét để bóng khe có chỗ đổi; ảnh chạy liền qua các ô."""
        a, b, c, d = (Vector(p) for p in (a, b, c, d))
        wide, high = max((b - a).length, (c - d).length), max((d - a).length, (c - b).length)
        cols, rows = fixed or (max(1, round(wide / step)), max(1, round(high / step)))
        wrap, shift = WRAP[surface], self.rng.random()

        def spot(i, j):
            s, t = i / cols, j / rows
            low, top = a.lerp(b, s), d.lerp(c, s)
            # Tọa độ ngang đo từ giữa, để đầu hồi hẹp dần mà vân không xiên.
            across = (0.5 - s) * ((b - a).length * (1 - t) + (c - d).length * t)
            return low.lerp(top, t), (shift - across / wrap, t * high / wrap)

        for i in range(cols):
            for j in range(rows):
                corners = [spot(i, j), spot(i + 1, j), spot(i + 1, j + 1), spot(i, j + 1)]
                self.quad(*(p for p, _ in corners), surface, [uv for _, uv in corners])


# Khối cơ bản. Nhà dựng dọc theo X: hai đầu hồi ở ±X, hai mái đổ về ±Y.


def box(part, center, size, surface, turn=0.0, bottom=False):
    """Khối hộp, xoay quanh trục đứng `turn` radian; đáy thường không thấy nên bỏ."""
    x, y, z = (v * 0.5 for v in size)
    spin = Matrix.Translation(Vector(center)) @ Matrix.Rotation(turn, 4, "Z")
    at = lambda *p: spin @ Vector(p)
    ring = [(-x, -y), (x, -y), (x, y), (-x, y)]
    for i, (a, b) in enumerate(zip(ring, ring[1:] + ring[:1])):
        part.sheet(at(*a, -z), at(*b, -z), at(*b, z), at(*a, z), surface, fixed=(1, 1))
    part.sheet(at(-x, -y, z), at(x, -y, z), at(x, y, z), at(-x, y, z), surface, fixed=(1, 1))
    if bottom:
        part.sheet(at(-x, y, -z), at(x, y, -z), at(x, -y, -z), at(-x, -y, -z), surface, fixed=(1, 1))


def walls(part, length, width, low, high, surface, skip=(), step=1.2):
    """Bốn tường đứng; `skip` là số thứ tự tường bỏ trống: 0 là -Y, 1 là +X, 2 là +Y, 3 là -X."""
    x, y = length * 0.5, width * 0.5
    ring = [(-x, -y), (x, -y), (x, y), (-x, y)]
    for i, (a, b) in enumerate(zip(ring, ring[1:] + ring[:1])):
        if i not in skip:
            part.sheet((*a, low), (*b, low), (*b, high), (*a, high), surface, step)


def footing(part, length, width, high, surface=MASONRY):
    """Chân tường đá, đi thẳng xuống thành móng."""
    walls(part, length, width, 0.0, high, surface)
    walls(part, length, width, -FOOTING, 0.0, surface, step=9.0)


def gables(part, length, width, eave, ridge, surface, ends=(-1, 1)):
    for end in ends:
        x, y = length * 0.5 * end, width * 0.5 * end
        middle = eave + (ridge - eave) * 0.5
        part.sheet((x, -y, eave), (x, y, eave), (x, y * 0.5, middle), (x, -y * 0.5, middle), surface, fixed=(2, 1))
        part.sheet((x, -y * 0.5, middle), (x, y * 0.5, middle), (x, y * 0.02, ridge), (x, -y * 0.02, ridge), surface, fixed=(1, 1))


def roof(part, length, width, eave, ridge, surface, tint, courses=5, pieces=5, thick=0.14, over=0.25, ends=0.25, sag=0.12, rough=0.05):
    """Mái dốc nhiều lớp chồng nhau, mép lởm chởm, nóc võng ở giữa. `eave` là độ cao mái ở mặt tường."""
    rng = part.rng
    reach, far = length * 0.5 + ends, width * 0.5 + over
    foot = eave - over * (ridge - eave) / (width * 0.5)
    places = [-reach + 2 * reach * i / pieces for i in range(pieces + 1)]
    dips = [sag * (1 - (x / reach) ** 2) + rng.uniform(-0.35, 0.35) * sag for x in places]
    slope = math.hypot(far, ridge - foot)
    wrap = WRAP[surface]

    def spot(side, i, t, lift):
        return Vector((places[i], side * far * (1 - t), foot + (ridge - foot) * t - dips[i] * t + lift))

    for side in (-1, 1):
        for course in range(courses):
            low = [max(-0.02, course / courses - rng.uniform(0, rough)) for _ in places]
            top = (course + 1) / courses + (0.02 if course < courses - 1 else 0.0)
            for i in range(pieces):
                a, b = (i, i + 1) if side < 0 else (i + 1, i)
                part.vary(tint, 0.14)
                uv = lambda k, t: (places[k] * -side / wrap + course * 0.37, t * slope / wrap)
                part.quad(spot(side, a, low[a], thick), spot(side, b, low[b], thick), spot(side, b, top, thick * 0.4), spot(side, a, top, thick * 0.4),
                    surface, [uv(a, low[a]), uv(b, low[b]), uv(b, top), uv(a, top)])
                part.tint = tuple(v * 0.85 for v in tint)
                part.quad(spot(side, a, low[a], 0), spot(side, b, low[b], 0), spot(side, b, low[b], thick), spot(side, a, low[a], thick),
                    surface, [uv(a, 0), uv(b, 0), uv(b, thick / slope), uv(a, thick / slope)])
            # Hai đầu hồi thấy bề dày của mái.
            part.tint = tuple(v * 0.9 for v in tint)
            for i in (0, pieces):
                rim = [spot(side, i, low[i], 0), spot(side, i, top, 0), spot(side, i, top, thick * 0.4), spot(side, i, low[i], thick)]
                if (i == pieces) == (side > 0):
                    rim = [rim[1], rim[0], rim[3], rim[2]]
                part.quad(*rim, surface, [(0, 0), (0, 0.4), (thick / wrap, 0.4), (thick / wrap, 0)])
        # Mặt dưới mái hiên.
        part.tint = tuple(v * 0.4 for v in tint)
        a, b = (pieces, 0) if side < 0 else (0, pieces)
        part.quad(spot(side, a, 0, 0), spot(side, b, 0, 0), spot(side, b, 1, 0), spot(side, a, 1, 0), surface, [(0, 0), (2, 0), (2, 2), (0, 2)])
    crest = [Vector((x, 0, ridge - dip + thick * 0.4 + 0.05)) for x, dip in zip(places, dips)]
    return crest


def ridge_beam(part, crest, thick, tint=OLD_WOOD):
    part.vary(tint)
    for a, b in zip(crest, crest[1:]):
        beam(part, a, b, thick, surface=WOOD)


def ridge_thatch(part, crest, tint, drop=0.42, thick=0.12):
    """Lớp tranh phủ nóc, ghim bằng que chéo."""
    for i, (a, b) in enumerate(zip(crest, crest[1:])):
        for side in (-1, 1):
            part.vary(tint, 0.1)
            out = Vector((0, side * drop * 0.62, -drop))
            up = Vector((0, 0, thick))
            low, far = (a, b) if side < 0 else (b, a)
            part.quad(low + out + up, far + out + up, far + up * 1.3, low + up * 1.3, THATCH, [(i, 0), (i + 0.5, 0), (i + 0.5, 0.25), (i, 0.25)])
            part.tint = tuple(v * 0.85 for v in tint)
            part.quad(low + out * 0.98, far + out * 0.98, far + out + up, low + out + up, THATCH, [(i, 0), (i + 0.5, 0), (i + 0.5, 0.06), (i, 0.06)])
        part.vary(OLD_WOOD)
        for side in (-1, 1):
            middle = a.lerp(b, 0.5) + Vector((0, 0, thick * 1.4))
            beam(part, middle + Vector((side * 0.14, side * -drop * 0.6, -drop * 0.9)), middle + Vector((side * -0.1, side * 0.16, 0.16)), 0.05)


def verge(part, length, width, eave, ridge, over, ends, tint=OLD_WOOD, thick=0.16):
    """Ván ốp dọc mép mái ở hai đầu hồi."""
    foot = eave - over * (ridge - eave) / (width * 0.5)
    for end in (-1, 1):
        x = (length * 0.5 + ends - 0.03) * end
        for side in (-1, 1):
            part.vary(tint)
            beam(part, (x, side * (width * 0.5 + over), foot - 0.04), (x, 0, ridge - 0.04), 0.1, thick)


def framing(part, a, b, low, high, posts, braces=(), rail=None, thick=0.17, tint=OLD_WOOD):
    """Khung gỗ nổi trên mặt tường từ `a` tới `b` (x, y): cột, xà trên dưới, thanh chéo ở các gian `braces`."""
    a, b = Vector((*a, 0)), Vector((*b, 0))
    up = Vector((0, 0, 1))
    spots = [a.lerp(b, i / (posts - 1)) for i in range(posts)]
    for z in (low, high):
        part.vary(tint, 0.18)
        beam(part, a + up * z, b + up * z, thick)
    part.hidden_ends = True
    if rail:
        part.vary(tint, 0.18)
        beam(part, a + up * rail, b + up * rail, thick * 0.75)
    for spot in spots:
        part.vary(tint, 0.18)
        beam(part, spot + up * low, spot + up * high, thick * 0.8, thick * 0.8)
    for bay in braces:
        part.vary(tint, 0.18)
        left, right = spots[abs(bay) - 1], spots[abs(bay)]
        if bay < 0:
            left, right = right, left
        beam(part, left + up * low, right + up * high, thick * 0.7)
    part.hidden_ends = False


def opening(part, at, out, wide, high, kind, tint=OLD_WOOD):
    """Cửa ra vào ("door"), cửa mở tối ("dark") hoặc cửa sổ ("window"); `at` là giữa ngưỡng, `out` hướng ra (x, y)."""
    at, out = Vector(at), Vector((*out, 0)).normalized()
    side, up = Vector((-out.y, out.x, 0)), Vector((0, 0, 1))
    left, right = at - side * wide * 0.5, at + side * wide * 0.5
    face = out * 0.05
    part.tint = DARK if kind != "door" else (0.55, 0.42, 0.33)
    part.sheet(left + face, right + face, right + face + up * high, left + face + up * high, PLANKS, fixed=(1, 1))
    part.hidden_ends = True
    for spot in (left, right):
        part.vary(tint, 0.15)
        beam(part, spot + face, spot + face + up * high, 0.13)
    part.hidden_ends = False
    part.vary(tint, 0.15)
    beam(part, left - side * 0.12 + face + up * (high + 0.05), right + side * 0.12 + face + up * (high + 0.05), 0.15)
    if kind == "door":
        part.tint = (0.5, 0.5, 0.5)
        for z in (0.25, 0.75):
            beam(part, left + side * 0.05 + out * 0.08 + up * high * z, right - side * 0.12 + out * 0.08 + up * high * z, 0.07, 0.04, IRON)
    if kind == "window":
        part.vary(tint, 0.15)
        beam(part, left - side * 0.1 + face, right + side * 0.1 + face, 0.13)
        # Hai cánh chớp mở áp vào tường.
        for sign, spot in ((-1, left), (1, right)):
            part.vary((0.75, 0.68, 0.6), 0.1)
            a, b = (spot - side * 0.36, spot - side * 0.07) if sign < 0 else (spot + side * 0.07, spot + side * 0.36)
            part.sheet(a + out * 0.11, b + out * 0.11, b + out * 0.11 + up * high, a + out * 0.11 + up * high, PLANKS, fixed=(1, 1))


def chimney(part, x, y, low, high, size=0.62):
    part.vary((0.95, 0.92, 0.88), 0.05)
    box(part, (x, y, (low + high) * 0.5), (size, size, high - low), MASONRY)
    part.vary((0.8, 0.78, 0.75), 0.05)
    box(part, (x, y, high + 0.04), (size + 0.14, size + 0.14, 0.16), MASONRY)
    part.tint = DARK
    box(part, (x, y, high + 0.13), (size - 0.2, size - 0.2, 0.05), MASONRY)


def lump(part, center, size, surface, sides=6, squash=0.8):
    """Cục tròn thô: đá, bắp cải, bao, rơm."""
    rng = part.rng
    center = Vector(center)
    turn = rng.uniform(0, math.tau)
    rings = []
    for z, reach in ((-0.9, 0.55), (-0.1, 1.0), (0.62, 0.78), (0.95, 0.25)):
        rings.append([center + Vector((math.cos(turn + math.tau * k / sides) * reach * size * rng.uniform(0.88, 1.1),
            math.sin(turn + math.tau * k / sides) * reach * size * rng.uniform(0.88, 1.1), z * size * squash)) for k in range(sides)])
    part.loft(rings, [k / sides * 2 * size / WRAP[surface] * 3 for k in range(sides + 1)], [0, 0.3 * size, 0.7 * size, size], surface)


def cloth(part, rows, reaches=None):
    """Tấm vải màu phe qua các hàng điểm. Kênh đỏ: khoảng cách tới cột cờ chia 5 m; kênh lục: phần tối."""
    before = part.tint
    for j in range(len(rows) - 1):
        for i in range(len(rows[0]) - 1):
            first = len(part.points)
            corners = [(j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i)]
            part.points += [part.turn @ Vector(rows[r][k]) for r, k in corners]
            part._face([first + k for k in range(4)], [(0, 0)] * 4, CLOTH)
            for r, k in corners:
                part.tints.append((reaches[k] / 5.0, 0.0, 0.0) if reaches else (0.0, 0.3 + 0.22 * (k % 2) + 0.08 * (r % 2), 0.0))
    part.tint = before


def banner(part, at, out, wide, tall):
    """Cờ rủ trên tường, đuôi nhọn."""
    at, out = Vector(at), Vector((*out, 0))
    side = Vector((-out.y, out.x, 0))
    part.tint = OLD_WOOD
    beam(part, at - side * (wide * 0.5 + 0.1), at + side * (wide * 0.5 + 0.1), 0.07)
    face = at + out * 0.06
    rows = []
    for t in (1.0, 0.5, 0.0):
        rows.append([face + side * wide * (s - 0.5) - Vector((0, 0, tall * t * (1.0 if s != 0.5 else (1.18 if t == 1.0 else 1.0)))) for s in (0.0, 0.5, 1.0)])
    cloth(part, rows)


def flames(part, center, size, count=4):
    """Lưỡi lửa cao thấp lệch nhau, ngọn uốn, mỗi lưỡi có ruột sáng. Tọa độ ảnh v là phần lay động."""
    rng = part.rng
    x, y, z = center
    for number in range(count):
        turn = math.tau * number / count + rng.uniform(-0.3, 0.3)
        out = Vector((math.cos(turn), math.sin(turn), 0))
        at = Vector((x, y, z)) + out * size * 0.3
        high = size * (rng.uniform(1.6, 1.9) if number == 0 else rng.uniform(0.9, 1.4))
        bend = out * rng.uniform(-0.25, 0.1) * size + Vector((-out.y, out.x, 0)) * rng.uniform(-0.2, 0.2) * size
        for share, tones in ((1.0, ((1.7, 0.6, 0.1), (1.5, 0.36, 0.04), (0.9, 0.1, 0.01))), (0.6, ((2.2, 1.6, 0.6), (2.1, 1.05, 0.2), (1.5, 0.4, 0.05)))):
            rings = [(0.0, 0.26), (0.3, 0.33), (1.0, 0.01)]
            for (h0, r0), (h1, r1), low, top in zip(rings, rings[1:], tones, tones[1:]):
                for k in range(5):
                    ends = [math.tau * (k + step) / 5 for step in (0, 1)]
                    first = len(part.points)
                    for h, r, a, tone in ((h0, r0, ends[0], low), (h0, r0, ends[1], low), (h1, r1, ends[1], top), (h1, r1, ends[0], top)):
                        flat = Vector((math.cos(a), math.sin(a), 0)) * r * size * share
                        part.points.append(at + flat + bend * h * h + Vector((0, 0, h * high * (0.55 + 0.45 * share))))
                        part.tints.append(tone)
                    part._face([first + i for i in range(4)], [(0, h0), (0, h0), (0, h1), (0, h1)], FIRE)


def embers(part, center, size):
    x, y, z = center
    first = len(part.points)
    for k in range(6):
        a = math.tau * k / 6
        part.points.append(Vector((x + math.cos(a) * size, y + math.sin(a) * size, z + 0.02 * (k % 2))))
        part.tints.append((1.5, 0.35, 0.05) if k % 2 else (0.9, 0.13, 0.02))
    part._face([first + k for k in range(6)], [(0, 0)] * 6, FIRE)


def leaning_logs(part, x, y, wide, rows, length=0.8, radius=0.09, stakes=False):
    """Đống củi, đầu khúc quay ra +X."""
    count = int(wide / (radius * 2.05))
    for row in range(rows):
        for i in range(count - row % 2):
            part.vary((0.82, 0.72, 0.6), 0.22)
            at = Vector((x, y - wide * 0.5 + radius * (1 + 2.05 * i + (1.0 if row % 2 else 0.0)), radius + row * radius * 1.75))
            jut = part.rng.uniform(-0.05, 0.05)
            log(part, at + Vector((jut - length * 0.5, 0, 0)), at + Vector((jut + length * 0.5, 0, 0)), radius * part.rng.uniform(0.85, 1.0), surface=PALE, sides=6)
    if stakes:
        for side in (-1, 1):
            part.vary(OLD_WOOD)
            beam(part, (x, y + side * (wide * 0.5 + 0.06), -0.7), (x, y + side * (wide * 0.5 + 0.06), rows * radius * 1.8 + 0.25), 0.09)


# Nhà: ba kiểu, tên bắt đầu bằng house, cottage, hut. Kiểu "b" quay đầu hồi ra trước.


def tall_house(part, plaster, shingles, ridge, flip):
    """Nhà hai tầng: tầng đá, tầng trên khung gỗ nhô ra, mái ván dốc, ống khói đá. `flip` đổi cửa và
    ống khói sang bên kia."""
    part.turn = SIDEWAYS
    length, width, floor, eave, out = 4.2, 3.2, 2.1, 3.95, 0.16
    part.vary(STONEWORK, 0.05)
    footing(part, length, width, floor)
    part.vary(plaster, 0.03)
    walls(part, length + out * 2, width + out * 2, floor, eave, PLASTER)
    gables(part, length + out * 2, width + out * 2, eave, ridge - 0.12, PLASTER)
    x, y = length * 0.5 + out, width * 0.5 + out
    for side in (-1, 1):
        framing(part, (-x * side, y * -side), (x * side, y * -side), floor + 0.06, eave - 0.3, 6, (1, -5))
        framing(part, (x * side, -y * side), (x * side, y * side), floor + 0.06, eave - 0.02, 4, (-1, 3), eave - 0.75)
        part.vary(OLD_WOOD)
        beam(part, (x * side, 0, eave), (x * side, 0, ridge - 0.3), 0.14)
        for lean in (-1, 1):
            part.vary(OLD_WOOD)
            beam(part, (x * side, lean * y * 0.62, eave), (x * side, 0, eave + 1.25), 0.12)
        # Đầu dầm đỡ tầng trên.
        for i in range(5):
            part.vary(OLD_WOOD)
            at = -length * 0.5 + length * (i + 0.5) / 5
            box(part, (at, side * (width * 0.5 + 0.06), floor - 0.08), (0.14, 0.26, 0.15), WOOD, bottom=True)
    crest = roof(part, length + out * 2, width + out * 2, eave, ridge, SHINGLE, shingles, 5, 5, 0.1)
    ridge_beam(part, crest, 0.17)
    verge(part, length + out * 2, width + out * 2, eave, ridge, 0.25, 0.25)
    opening(part, (-0.75 * flip, -width * 0.5, 0.0), (0, -1), 0.95, 1.85, "door")
    part.vary((0.9, 0.88, 0.85), 0.05)
    box(part, (-0.75 * flip, -width * 0.5 - 0.2, 0.02), (1.2, 0.36, 0.2), MASONRY)
    opening(part, (0.95 * flip, -width * 0.5, 0.95), (0, -1), 0.5, 0.65, "window")
    for at in (-0.86, 0.86):
        opening(part, (at, -y, floor + 0.75), (0, -1), 0.5, 0.72, "window")
    opening(part, (0, y, floor + 0.75), (0, 1), 0.5, 0.72, "window")
    banner(part, (0, -y - 0.04, eave - 0.42), (0, -1), 0.5, 1.25)
    chimney(part, 1.15 * flip, 0.72, 4.2, ridge + 0.6)


def house_a(part):
    tall_house(part, (1.37, 1.32, 1.21), (2.4, 2.2, 1.95), 6.9, 1)


def house_c(part):
    tall_house(part, (1.32, 1.10, 0.84), (1.95, 2.15, 2.35), 6.55, -1)


def house_b(part):
    """Nhà hẹp quay đầu hồi ra trước: đầu hồi ván, ban công nhỏ, mái ván rất dốc."""
    length, width, floor, eave, ridge, out = 3.9, 2.95, 2.0, 3.7, 7.1, 0.12
    part.vary(STONEWORK, 0.05)
    footing(part, length, width, floor)
    part.vary((1.32, 1.23, 1.08), 0.03)
    walls(part, length + out * 2, width + out * 2, floor, eave, PLASTER)
    part.vary((0.95, 0.88, 0.8), 0.03)
    gables(part, length + out * 2, width + out * 2, eave, ridge - 0.12, PLANKS)
    x, y = length * 0.5 + out, width * 0.5 + out
    for side in (-1, 1):
        framing(part, (-x * side, y * -side), (x * side, y * -side), floor + 0.06, eave - 0.32, 5, (-1, 4), floor + 0.95)
        framing(part, (x * side, -y * side), (x * side, y * side), floor + 0.06, eave, 5, (1, -4))
        opening(part, (0.0, side * y, floor + 0.7), (0, side), 0.45, 0.7, "window")
    crest = roof(part, length + out * 2, width + out * 2, eave, ridge, SHINGLE, (2.45, 1.75, 1.32), 6, 4, 0.1, sag=0.08)
    ridge_beam(part, crest, 0.16)
    verge(part, length + out * 2, width + out * 2, eave, ridge, 0.25, 0.25)
    opening(part, (length * 0.5, -0.45, 0.0), (1, 0), 0.95, 1.8, "door")
    opening(part, (length * 0.5, 0.75, 0.95), (1, 0), 0.42, 0.6, "window")
    opening(part, (x, 0, floor + 0.72), (1, 0), 0.62, 0.75, "window")
    opening(part, (x, 0, eave + 0.55), (1, 0), 0.5, 0.8, "dark")
    # Đòn kéo hàng trên cửa gác.
    part.vary(OLD_WOOD)
    beam(part, (x - 0.2, 0, ridge - 1.15), (x + 0.32, 0, ridge - 1.15), 0.13)
    banner(part, (x + 0.09, -0.95, eave - 0.2), (1, 0), 0.42, 1.2)
    chimney(part, -0.9, -0.55, 4.6, 7.85, 0.56)


def low_house(part, plaster, tint, ridge, flip):
    """Nhà thấp vách trát vữa, mái tranh dày võng nóc."""
    part.turn = SIDEWAYS
    length, width, eave = 3.9, 2.8, 2.05
    footing(part, length + 0.1, width + 0.1, 0.45)
    part.vary(plaster, 0.03)
    walls(part, length, width, 0.45, eave + 0.1, PLASTER)
    gables(part, length, width, eave, ridge - 0.12, PLASTER)
    x, y = length * 0.5, width * 0.5
    for side in (-1, 1):
        framing(part, (-x * side, y * -side), (x * side, y * -side), 0.5, eave - 0.28, 5, (1, -4), 1.25 if side < 0 else None)
        framing(part, (x * side, -y * side), (x * side, y * side), 0.5, eave, 3, (-1, 2))
        part.vary(OLD_WOOD)
        beam(part, (x * side, 0, eave), (x * side, 0, ridge - 0.3), 0.14)
    crest = roof(part, length, width, eave, ridge, THATCH, tint, 3, 6, 0.26, 0.32, 0.26, 0.2, 0.07)
    ridge_thatch(part, crest, tint)
    opening(part, (0.0, -y, 0.02), (0, -1), 0.92, 1.68, "door")
    for at in (-1.25, 1.25):
        opening(part, (at, -y, 0.95), (0, -1), 0.42, 0.55, "window")
    # Ghế dài cạnh cửa.
    part.vary(OLD_WOOD)
    beam(part, (0.75 * flip, -y - 0.22, 0.42), (1.75 * flip, -y - 0.22, 0.42), 0.07, 0.26)
    for at in (0.9 * flip, 1.6 * flip):
        beam(part, (at, -y - 0.22, -0.3), (at, -y - 0.22, 0.4), 0.1)
    chimney(part, -1.1 * flip, 0.45, 2.9, ridge + 0.35, 0.5)


def cottage_a(part):
    low_house(part, (1.37, 1.31, 1.21), (2.3, 2.04, 1.58), 4.75, 1)


def cottage_c(part):
    low_house(part, (1.29, 1.12, 0.88), (2.0, 2.15, 1.5), 4.5, -1)


def cottage_b(part):
    """Nhà ván quay đầu hồi ra trước, mái tranh, hiên nhỏ trên cửa."""
    length, width, eave, ridge = 3.6, 2.75, 1.9, 4.55
    footing(part, length + 0.1, width + 0.1, 0.4)
    part.vary((1.05, 0.96, 0.86), 0.03)
    walls(part, length, width, 0.4, eave + 0.1, PLANKS)
    part.vary((1.34, 1.25, 1.12), 0.03)
    gables(part, length, width, eave, ridge - 0.12, PLASTER)
    x, y = length * 0.5, width * 0.5
    for end in (-1, 1):
        framing(part, (x * end, -y * end), (x * end, y * end), 0.42, eave, 3)
        for lean in (-1, 1):
            part.vary(OLD_WOOD)
            beam(part, (x * end, lean * y * 0.55, eave), (x * end, 0, eave + 1.1), 0.12)
        for side in (-1, 1):
            part.vary(OLD_WOOD)
            beam(part, (0, side * y, 0.4), (0, side * y, eave - 0.15), 0.13)
    tint = (2.3, 1.92, 1.42)
    crest = roof(part, length, width, eave, ridge, THATCH, tint, 3, 5, 0.26, 0.3, 0.24, 0.12, 0.07)
    ridge_thatch(part, crest, tint)
    opening(part, (x, 0.45, 0.02), (1, 0), 0.9, 1.7, "door")
    opening(part, (x, -0.7, 0.95), (1, 0), 0.4, 0.5, "window")
    opening(part, (x, 0, eave + 0.45), (1, 0), 0.4, 0.5, "dark")
    leaning_logs(part, -0.6, -y - 0.12, 0.3, 3, 1.1, 0.075)


def hut(part, length, width, ridge, tint, stack):
    """Lều mái sát đất: hai mái tranh tựa vào nhau, hai đầu hồi ván."""
    eave = 0.75
    footing(part, length - 0.3, width - 0.35, 0.3)
    part.vary((1.0, 0.9, 0.8), 0.03)
    walls(part, length - 0.3, width - 0.3, 0.3, eave, PLANKS)
    gables(part, length - 0.3, width - 0.3, eave, ridge - 0.15, PLANKS)
    crest = roof(part, length - 0.3, width - 0.3, eave, ridge, THATCH, tint, 4, 5, 0.24, 0.22, 0.32, 0.14, 0.06)
    ridge_thatch(part, crest, tint)
    x, y = length * 0.5 + 0.12, width * 0.5
    for end in (-1, 1):
        for side in (-1, 1):
            # Hai cây chống bắt chéo trên nóc.
            part.vary(OLD_WOOD, 0.15)
            beam(part, (x * end, side * (y + 0.02), 0.1), (x * end, side * -0.3, ridge + 0.5), 0.13)
        part.vary(OLD_WOOD)
        beam(part, (x * end, -y * 0.52, 1.95), (x * end, y * 0.52, 1.95), 0.11)
    face = (length - 0.3) * 0.5
    opening(part, (face, 0.0, 0.02), (1, 0), 0.9, 1.65, "dark")
    leaning_logs(part, face + 0.18, stack * 0.85, 0.6, 3, 0.34, 0.09)


def hut_a(part):
    hut(part, 3.5, 3.2, 4.2, (1.30, 1.22, 1.04), 1)


def hut_b(part):
    hut(part, 3.2, 3.05, 3.8, (1.17, 1.17, 1.02), -1)


def barn(part):
    """Kho thóc vách ván, một gian mở chất rơm, mái tranh lớn."""
    part.turn = SIDEWAYS
    length, width, eave, ridge = 5.7, 3.8, 2.75, 5.75
    x, y = length * 0.5, width * 0.5
    footing(part, length + 0.08, width + 0.08, 0.35)
    part.vary((1.0, 0.9, 0.8), 0.03)
    walls(part, length, width, 0.35, eave + 0.1, PLANKS, skip=(0,))
    gables(part, length, width, eave, ridge - 0.12, PLANKS)
    # Mặt trước: hai mảng vách kẹp một gian mở.
    left, right, deep = -0.6, 1.9, 1.5
    for a, b in ((-x, left), (right, x)):
        part.vary((1.0, 0.9, 0.8), 0.05)
        part.sheet((a, -y, 0.35), (b, -y, 0.35), (b, -y, eave + 0.1), (a, -y, eave + 0.1), PLANKS)
    part.tint = (0.26, 0.22, 0.19)
    part.sheet((left, -y + deep, 0.0), (right, -y + deep, 0.0), (right, -y + deep, eave), (left, -y + deep, eave), PLANKS)
    part.sheet((left, -y, 0.0), (left, -y + deep, 0.0), (left, -y + deep, eave), (left, -y, eave), PLANKS)
    part.sheet((right, -y + deep, 0.0), (right, -y, 0.0), (right, -y, eave), (right, -y + deep, eave), PLANKS)
    part.tint = (0.4, 0.32, 0.24)
    part.sheet((left, -y - 0.04, 0.37), (right, -y - 0.04, 0.37), (right, -y + deep, 0.37), (left, -y + deep, 0.37), PLANKS, fixed=(1, 1))
    part.vary(STRAW)
    lump(part, (0.15, -y + 0.85, 0.85), 0.62, THATCH, 7, 0.85)
    part.vary(STRAW)
    lump(part, (1.2, -y + 0.95, 0.75), 0.55, THATCH, 7, 0.8)
    for at in (-x, left, right, x):
        part.vary(OLD_WOOD)
        beam(part, (at, -y - 0.04, 0.0), (at, -y - 0.04, eave - 0.2), 0.2)
    part.vary(OLD_WOOD)
    beam(part, (-x, -y - 0.05, eave - 0.3), (x, -y - 0.05, eave - 0.3), 0.2)
    for at, lean in ((left, 1), (right, -1)):
        part.vary(OLD_WOOD)
        beam(part, (at, -y - 0.05, eave - 1.0), (at + lean * 0.7, -y - 0.05, eave - 0.35), 0.13)
    for end in (-1, 1):
        framing(part, (x * end, -y * end), (x * end, y * end), 0.4, eave, 3, (1, -2))
        opening(part, (x * end, 0, eave + 0.6), (end, 0), 0.7, 0.85, "dark")
    part.vary(OLD_WOOD)
    for at in (-1.0, 1.0):
        beam(part, (at, y + 0.04, 0.0), (at, y + 0.04, eave - 0.2), 0.18)
    tint = (2.2, 1.98, 1.6)
    crest = roof(part, length, width, eave, ridge, THATCH, tint, 4, 6, 0.28, 0.3, 0.28, 0.24, 0.06)
    ridge_thatch(part, crest, tint, 0.5)
    banner(part, (-1.75, -y - 0.12, eave - 0.35), (0, -1), 0.6, 1.4)


# Chỗ làm việc.


def forge(part):
    """Lò rèn: mái ván trên bốn cột, bếp than có ống khói, đe, bể nước."""
    part.turn = SIDEWAYS
    length, width, eave, ridge = 2.9, 2.5, 2.05, 3.35
    x, y = length * 0.5, width * 0.5
    for sx in (-1, 1):
        for sy in (-1, 1):
            part.vary(OLD_WOOD)
            beam(part, (sx * x, sy * y, -STAKE), (sx * x, sy * y, eave - 0.1), 0.2)
            part.vary(OLD_WOOD)
            beam(part, (sx * x, sy * y, eave - 0.75), (sx * (x - 0.5), sy * y, eave - 0.24), 0.1)
    for side in (-1, 1):
        part.vary(OLD_WOOD)
        beam(part, (-x - 0.15, side * y, eave - 0.24), (x + 0.15, side * y, eave - 0.24), 0.16)
        part.vary(OLD_WOOD)
        beam(part, (side * x, -y, eave - 0.1), (side * x, y, eave - 0.1), 0.16)
        part.vary((0.6, 0.55, 0.5), 0.05)
        gables(part, length, width, eave, ridge - 0.05, PLANKS, (side,))
    crest = roof(part, length, width, eave, ridge, SHINGLE, (2.1, 2.0, 1.94), 4, 4, 0.08, 0.28, 0.2, 0.07)
    ridge_beam(part, crest, 0.14)
    # Vách sau bằng đá thấp, bếp xây sát vách.
    part.vary((0.9, 0.88, 0.85), 0.04)
    box(part, (0, y - 0.1, (1.1 - STAKE) * 0.5), (length - 0.2, 0.24, 1.1 + STAKE), MASONRY)
    box(part, (-0.55, y - 0.65, (0.85 - STAKE) * 0.5), (1.25, 0.95, 0.85 + STAKE), MASONRY)
    part.tint = (0.3, 0.28, 0.27)
    box(part, (-0.55, y - 0.65, 0.88), (1.0, 0.7, 0.07), STONE)
    middle = part.turn @ Vector((-0.55, y - 0.7, 0.94))
    embers(part, middle, 0.3)
    flames(part, middle, 0.22, 2)
    chimney(part, -0.55, y - 0.35, 0.85, 4.3, 0.55)
    # Đe trên khúc gỗ.
    part.vary((0.8, 0.72, 0.62))
    log(part, (0.55, -0.35, -0.4), (0.55, -0.35, 0.5), 0.22, 0.2, PALE)
    part.tint = (0.8, 0.8, 0.82)
    box(part, (0.55, -0.35, 0.58), (0.2, 0.18, 0.16), IRON)
    box(part, (0.55, -0.35, 0.72), (0.55, 0.22, 0.14), IRON)
    # Bể nước và dụng cụ.
    part.vary(OLD_WOOD)
    box(part, (1.05, 0.55, 0.1), (0.5, 0.9, 0.7), PLANKS)
    part.tint = (0.12, 0.14, 0.15)
    box(part, (1.05, 0.55, 0.45), (0.38, 0.78, 0.02), STONE)
    for at in (0.35, 0.6, 0.8):
        part.vary((0.7, 0.7, 0.7))
        beam(part, (at, y - 0.26, 0.5), (at + 0.03, y - 0.24, 1.35), 0.05, surface=IRON)


def stall(part):
    """Quầy chợ: mái vải màu phe dốc ra trước, bàn bày hàng."""
    x, y, back, front = 0.72, 1.15, 2.45, 1.95
    for sx, high in ((-1, back), (1, front)):
        for sy in (-1, 1):
            part.vary(OLD_WOOD)
            beam(part, (sx * x, sy * y, -STAKE), (sx * x, sy * y, high), 0.1)
        part.vary(OLD_WOOD)
        beam(part, (sx * x, -y - 0.05, high), (sx * x, y + 0.05, high), 0.08)
    columns = 6
    places = [-y - 0.1 + (2 * y + 0.2) * i / columns for i in range(columns + 1)]
    slope = (front - back) / (2 * x)
    rows = []
    for reach, drop in ((-x - 0.1, 0.0), (0.0, 0.07), (x + 0.12, 0.0)):
        rows.append([(reach, at, back + slope * (reach + x) + 0.14 - drop - 0.03 * (i % 2)) for i, at in enumerate(places)])
    # Diềm rủ, mép lượn.
    rows.append([(x + 0.15, at, front - 0.18 - 0.1 * (i % 2)) for i, at in enumerate(places)])
    cloth(part, [row[::-1] for row in rows])
    part.vary((0.9, 0.82, 0.72))
    box(part, (0.32, 0, 0.8), (0.62, 2.1, 0.07), PLANKS, bottom=True)
    part.vary((0.7, 0.64, 0.56))
    part.sheet((0.6, -1.0, -0.4), (0.6, 1.0, -0.4), (0.6, 1.0, 0.78), (0.6, -1.0, 0.78), PLANKS)
    part.sheet((0.05, 1.0, -0.4), (0.05, -1.0, -0.4), (0.05, -1.0, 0.78), (0.05, 1.0, 0.78), PLANKS)
    # Giỏ hàng: bánh, củ, vải.
    for at, tint, tops in ((-0.72, (1.1, 0.9, 0.6), (1.25, 0.8, 0.42)), (-0.05, (1.0, 0.85, 0.6), (0.62, 0.72, 0.32)), (0.66, (1.1, 0.95, 0.7), (1.0, 0.45, 0.3))):
        part.vary(tint)
        log(part, (0.32, at, 0.83), (0.32, at, 1.0), 0.19, 0.25, THATCH)
        for k in range(3):
            part.vary(tops, 0.15)
            lump(part, (0.32 + 0.1 * math.cos(k * 2.1), at + 0.1 * math.sin(k * 2.1), 1.02), 0.1, PLASTER, 5)
    for at, high in ((-0.55, 0.55), (0.5, 0.45)):
        part.vary((0.85, 0.76, 0.66))
        log(part, (-0.45, at, -0.3), (-0.45, at, high), 0.24, 0.22, PLANKS)


def well(part):
    """Giếng đá có mái nhỏ, trục quay và gầu."""
    sides, radius, wall = 10, 0.72, 0.2
    ring = lambda reach, z: [(math.cos(math.tau * k / sides) * reach, math.sin(math.tau * k / sides) * reach, z) for k in range(sides)]
    around = [math.tau * radius * k / sides / WRAP[MASONRY] for k in range(sides + 1)]
    part.vary(STONEWORK, 0.03)
    part.loft([ring(radius, -STAKE), ring(radius, 0.0), ring(radius, 0.78)], around, [0, 1.0, 1.3], MASONRY, caps=False)
    part.vary((1.05, 1.0, 0.92), 0.03)
    part.loft([ring(radius + 0.05, 0.76), ring(radius + 0.05, 0.88), ring(radius - wall, 0.88)], around, [0, 0.05, 0.14], MASONRY, caps=False)
    part.tint = (0.35, 0.34, 0.33)
    part.loft([ring(radius - wall, 0.88), ring(radius - wall, 0.2)], around, [0, 0.3], MASONRY, caps=False)
    part.tint = (0.05, 0.065, 0.07)
    first = len(part.points)
    part.points += [Vector(p) for p in ring(radius - wall, 0.3)]
    part._face([first + k for k in range(sides)], [(0, 0)] * sides, STONE)
    part._paint()
    for side in (-1, 1):
        part.vary(OLD_WOOD)
        beam(part, (0, side * 0.7, -0.5), (0, side * 0.7, 2.05), 0.14)
    part.vary(OLD_WOOD)
    log(part, (0, -0.82, 1.45), (0, 0.82, 1.45), 0.09)
    part.tint = (0.7, 0.7, 0.7)
    beam(part, (0, 0.84, 1.45), (0.26, 0.84, 1.3), 0.05, surface=IRON)
    part.tint = (1, 1, 1)
    machines.cord(part, [(0.09, 0.05, 1.45), (0.09, 0.05, 1.3), (0.09, 0.05, 1.2)], 0.02)
    part.vary((0.85, 0.75, 0.64))
    log(part, (0.09, 0.05, 0.92), (0.09, 0.05, 1.2), 0.12, 0.15, PLANKS)
    part.turn = SIDEWAYS
    crest = roof(part, 1.5, 1.1, 2.0, 2.65, SHINGLE, (2.0, 1.8, 1.6), 3, 3, 0.06, 0.2, 0.12, 0.03)
    ridge_beam(part, crest, 0.1)
    part.vary((0.6, 0.55, 0.5))
    gables(part, 1.5, 1.1, 2.0, 2.62, PLANKS)


def woodpile(part):
    """Đống củi giữa hai cọc, trước mặt là thớt chẻ củi. Rìu do game vẽ, để người chẻ củi cầm lên được."""
    leaning_logs(part, -0.2, 0, 1.75, 4, 0.75, 0.135, True)
    part.vary((1.0, 0.9, 0.78))
    log(part, (0.42, -0.55, -0.5), (0.42, -0.55, 0.42), 0.2, 0.19, PALE)
    for k in range(2):
        part.vary((1.1, 0.98, 0.82))
        at = Vector((0.38, 0.35 + 0.3 * k, 0.08))
        log(part, at - Vector((0.16, 0.05, 0)), at + Vector((0.16, 0.05, 0)), 0.08, surface=PALE)


def cart(part):
    """Xe bò chất rơm, càng xe chĩa ra trước."""
    radius = 0.52
    for side in (-1, 1):
        y = side * 0.68
        steps = 12
        # Vành bánh tiết diện vuông.
        rings = []
        for k in range(steps + 1):
            a = math.tau * k / steps
            out = Vector((math.cos(a), 0, math.sin(a)))
            middle = Vector((-0.45, y, radius))
            rings.append([middle + out * (radius + dr) + Vector((0, dy, 0)) for dr, dy in ((0, -0.05), (0, 0.05), (-0.1, 0.05), (-0.1, -0.05))])
        part.vary((0.75, 0.66, 0.56))
        part.loft(rings[::-1], [0, 0.07, 0.14, 0.2, 0.27], [k * 0.09 for k in range(steps + 1)], WOOD, caps=False)
        for k in range(3):
            a = math.pi * k / 3
            out = Vector((math.cos(a), 0, math.sin(a))) * (radius - 0.06)
            beam(part, Vector((-0.45, y, radius)) - out, Vector((-0.45, y, radius)) + out, 0.06)
        log(part, (-0.45, y - 0.1, radius), (-0.45, y + 0.1, radius), 0.1)
        # Càng xe và thành xe.
        part.vary((0.8, 0.7, 0.6))
        beam(part, (-1.4, side * 0.42, 0.72), (1.55, side * 0.36, 0.52), 0.1)
        for z in (0.95, 1.18):
            part.vary((0.8, 0.7, 0.6), 0.2)
            beam(part, (-1.35, side * 0.52, z), (0.45, side * 0.52, z), 0.05, 0.05)
        for at in (-1.3, -0.45, 0.4):
            beam(part, (at, side * 0.5, 0.7), (at, side * 0.54, 1.25), 0.06)
    part.vary((0.7, 0.62, 0.54))
    log(part, (-0.45, -0.62, radius), (-0.45, 0.62, radius), 0.06)
    box(part, (-0.45, 0, 0.8), (1.85, 1.0, 0.07), PLANKS, bottom=True)
    beam(part, (1.45, -0.46, 0.53), (1.45, 0.46, 0.53), 0.09)
    # Chân chống để xe đứng ngang khi không có bò.
    beam(part, (1.2, 0, 0.0), (1.2, 0, 0.52), 0.07)
    beam(part, (1.2, -0.36, 0.52), (1.2, 0.36, 0.52), 0.07)
    for x, y, size in ((-0.95, 0.1, 0.42), (-0.35, -0.08, 0.46), (0.1, 0.1, 0.36)):
        part.vary(STRAW)
        lump(part, (x, y, 1.05), size, THATCH, 7, 0.85)


def field(part):
    """Luống ruộng: đất vun thành bốn hàng, trồng cải và lúa non."""
    rng = part.rng
    x, y = 0.95, 1.85
    part.vary(SOIL, 0.05)
    # Bờ đất thoải, mép cắm xuống để không hở trên dốc.
    outer = [(-x, -y), (x, -y), (x, y), (-x, y)]
    inner = [(px * 0.93, py * 0.96) for px, py in outer]
    for i in range(4):
        k = (i + 1) % 4
        part.sheet((*outer[i], -0.5), (*outer[k], -0.5), (*inner[k], 0.07), (*inner[i], 0.07), PLASTER, fixed=(3, 1))
    part.sheet(*[(*p, 0.07) for p in inner], PLASTER, fixed=(1, 3))
    rows = 4
    for row in range(rows):
        at = -x * 0.78 + 2 * x * 0.78 * row / (rows - 1)
        steps = 6
        rings = []
        for i in range(steps + 1):
            along = y * 0.93 - 2 * y * 0.93 * i / steps
            high = 0.2 * rng.uniform(0.8, 1.15) if 0 < i < steps else 0.1
            shift = rng.uniform(-0.03, 0.03)
            rings.append([(at + shift - 0.19, along, 0.05), (at + shift + 0.19, along, 0.05), (at + shift + 0.05, along, high), (at + shift - 0.05, along, high)])
        part.vary(SOIL, 0.12)
        part.loft([ring[::-1] for ring in rings], [0, 0.1, 0.2, 0.25, 0.35], [i * 0.2 for i in range(steps + 1)], PLASTER)
        for i in range(6):
            along = -y * 0.84 + 2 * y * 0.84 * i / 5 + rng.uniform(-0.06, 0.06)
            if rng.random() < 0.08:
                continue
            if row % 2 == 0:
                part.vary((0.42, 0.56, 0.22), 0.2)
                lump(part, (at, along, 0.24), rng.uniform(0.12, 0.17), PLASTER, 5, 0.75)
            else:
                # Khóm lá đứng.
                for k in range(3):
                    part.vary((1.5, 1.75, 0.6), 0.2)
                    a = rng.uniform(0, math.tau)
                    lean = Vector((math.cos(a), math.sin(a), 0))
                    base = Vector((at, along, 0.15)) + lean * 0.04
                    side = Vector((-lean.y, lean.x, 0)) * 0.05
                    tip = base + lean * 0.13 + Vector((0, 0, rng.uniform(0.3, 0.42)))
                    part.quad(base - side, base + side, tip + side * 0.2, tip - side * 0.2, LEATHER, [(0, 0), (0.1, 0), (0.1, 0.4), (0, 0.4)])


def fire(part):
    """Đống lửa: vòng đá, củi chụm, lưỡi lửa tự sáng."""
    for k in range(8):
        a = math.tau * k / 8
        part.vary((0.52, 0.5, 0.46), 0.15)
        lump(part, (math.cos(a) * 0.74, math.sin(a) * 0.74, 0.06), part.rng.uniform(0.16, 0.21), STONE, 5)
    part.tint = (0.12, 0.1, 0.09)
    first = len(part.points)
    part.points += [Vector((math.cos(math.tau * k / 9) * 0.72, math.sin(math.tau * k / 9) * 0.72, 0.05)) for k in range(9)]
    part._face(list(range(first, first + 9)), [(0, 0)] * 9, STONE)
    part._paint()
    for k in range(6):
        a = math.tau * k / 6 + 0.3
        out = Vector((math.cos(a), math.sin(a), 0))
        part.vary((0.42, 0.34, 0.28), 0.2)
        log(part, out * 0.58 + Vector((0, 0, 0.08)), out * -0.06 + Vector((0, 0, 0.62)), 0.07, 0.055, WOOD)
    embers(part, (0, 0, 0.1), 0.42)
    flames(part, (0, 0, 0.12), 0.62)


def flag(part):
    """Cột cờ làng; cờ thẳng về +X, bay theo gió."""
    part.vary(OLD_WOOD)
    log(part, (0, 0, -STAKE), (0, 0, 8.5), 0.1, 0.055, WOOD)
    part.tint = (0.9, 0.85, 0.7)
    lump(part, (0, 0, 8.58), 0.11, IRON, 6, 1.0)
    reach, tall, steps = 2.7, 1.55, 5
    reaches = [reach * i / steps for i in range(steps + 1)]
    rows = [[(at, 0, 7.6 + tall * 0.5 * side * (1 - 0.4 * at / reach)) for at in reaches] for side in (-1, 1)]
    cloth(part, rows, reaches)


def fence(part):
    """Một đoạn hàng rào đan cành giữa các cọc."""
    half = 1.18
    posts = [-half + 0.06 + (2 * half - 0.12) * i / 4 for i in range(5)]
    for at in posts:
        part.vary(OLD_WOOD, 0.2)
        beam(part, (0, at, -1.7), (part.rng.uniform(-0.03, 0.03), at, part.rng.uniform(1.0, 1.2)), 0.09, taper=0.75)
    for row in range(4):
        z = 0.16 + row * 0.235
        for i in range(4):
            sway = 0.055 if (row + i) % 2 else -0.055
            part.vary((0.62, 0.52, 0.42), 0.25)
            a, b = posts[i] - (0.06 if i == 0 else 0), posts[i + 1] + (0.06 if i == 3 else 0)
            part.sheet((sway, a, z - 0.11), (-sway, b, z - 0.11), (-sway, b, z + 0.12), (sway, a, z + 0.12), PALE, fixed=(1, 1))
            part.sheet((-sway - 0.02, b, z - 0.11), (sway - 0.02, a, z - 0.11), (sway - 0.02, a, z + 0.12), (-sway - 0.02, b, z + 0.12), PALE, fixed=(1, 1))


PIECES = (house_a, house_b, house_c, cottage_a, cottage_b, cottage_c, hut_a, hut_b, barn, forge, stall, well, woodpile, cart, field, fire, flag, fence)


def build(_name):
    """Dựng mọi vật vào cảnh trống, trả về số tam giác của cả bộ và của vật nhiều nhất."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = []
    for piece in PIECES:
        piece(Block(parts, piece.__name__))
    materials = {}
    for part in parts:
        mesh = bpy.data.meshes.new(part.name)
        mesh.from_pydata(part.points, [], part.faces)
        used = sorted(set(part.surfaces))
        for surface in used:
            if surface not in materials:
                materials[surface] = bpy.data.materials.new(surface)
            mesh.materials.append(materials[surface])
        layer = mesh.uv_layers.new(name="UVMap")
        flames_at, cloth_at = set(), set()
        for face, uvs, surface in zip(mesh.polygons, part.uvs, part.surfaces):
            face.material_index = used.index(surface)
            face.use_smooth = True
            for corner, uv in zip(face.loop_indices, uvs):
                layer.data[corner].uv = uv
            if surface == FIRE:
                flames_at.update(face.vertices)
            elif surface == CLOTH:
                cloth_at.update(face.vertices)
        mesh.set_sharp_from_angle(angle=math.radians(part.sharp_deg))
        shades = machines.open_sky(part, mesh)
        colors = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        for i, (item, tint, shade) in enumerate(zip(colors.data, part.tints, shades)):
            # Lửa tự sáng nên không có bóng khe; vải thì màu đỉnh không phải là màu.
            scale = 1.0 if i in cloth_at else (1.0 if i in flames_at else shade) / COLOR_LEVEL
            item.color = (*(min(v * scale, 1.0) for v in tint), 1.0)
        mesh.color_attributes.active_color = colors
        bpy.context.collection.objects.link(bpy.data.objects.new(part.name, mesh))
        low = [min(p[k] for p in part.points) for k in range(3)]
        top = [max(p[k] for p in part.points) for k in range(3)]
        print("  %s: %d tam giác, x %.2f..%.2f, y %.2f..%.2f, z %.2f..%.2f" % (part.name, part.triangles(), low[0], top[0], low[1], top[1], low[2], top[2]))
    return sum(part.triangles() for part in parts), max(part.triangles() for part in parts)


MODELS = {"village": build}
