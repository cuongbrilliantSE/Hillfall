"""Cây và tầng cây thấp: các tấm ảnh cành lá cắt mép, lấy từ foliage.png theo ô của leaf_sheet.py.

Pháp tuyến của tấm lá hướng từ giữa tán ra ngoài, nên cả tán sáng tối như một khối. Màu đỉnh là sắc
nhân vào ảnh, đã kể chỗ tối trong lòng và dưới thấp của tán; độ trong của màu đỉnh là mức đung đưa theo gió.
Mỗi cây có phần Prop để nhìn gần, phần Far ít tấm hơn mà to hơn để nhìn xa, và phần Shade là khối kín rất nhẹ
để đổ bóng và để nhìn từ rất xa.
"""

import math
import os
import random
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from leaf_sheet import spot

UP = Vector((0, 0, 1))


def round_z(angle, away=1.0, z=0.0):
    return Vector((math.cos(angle) * away, math.sin(angle) * away, z))


class Leafage:
    """Một phần của cây: đỉnh rời từng tấm, kèm tọa độ ảnh, pháp tuyến, màu và độ đung đưa."""

    def __init__(self, parts, name, seed=None):
        self.name = name
        self.rng = random.Random(seed or name)
        self.points, self.faces, self.uvs, self.normals, self.tints = [], [], [], [], []
        parts.append(self)

    def vertex(self, at, uv, normal, tint, sway=0.0):
        self.points.append(Vector(at))
        self.uvs.append(uv)
        self.normals.append(Vector(normal).normalized())
        self.tints.append((*(min(max(v, 0.0), 1.0) for v in tint), sway))
        return len(self.points) - 1

    def triangles(self):
        return sum(len(face) - 2 for face in self.faces)

    def tube(self, stops, sides, tint, cell="bark", inset=0.02, foot=1.0):
        """Ống theo các mốc (điểm, bán kính), không có nắp; bán kính 0 là chụm lại. `foot` là độ sáng ở mốc đầu."""
        rings = []
        for i, (at, radius) in enumerate(stops):
            ring = []
            for k in range(sides + 1):
                out = round_z(math.tau * k / sides)
                uv = spot(cell, inset + (1 - 2 * inset) * k / sides, inset + (1 - 2 * inset) * i / (len(stops) - 1))
                ring.append(self.vertex(Vector(at) + out * radius, uv, out + UP * 0.25, [v * (foot + (1 - foot) * i / (len(stops) - 1)) for v in tint]))
            rings.append(ring)
        for (low, high), (_, radius) in zip(zip(rings, rings[1:]), stops[1:]):
            for k in range(sides):
                if radius > 0.0:
                    self.faces.append((low[k], low[k + 1], high[k + 1], high[k]))
                else:
                    self.faces.append((low[k], low[k + 1], high[k]))

    def card(self, corners, cell, shade, normal, sway=(0, 0, 0, 0)):
        """Một tấm: bốn góc theo thứ tự gốc trái, gốc phải, ngọn phải, ngọn trái. `shade`, `normal` nhận điểm."""
        uv = ((0, 0), (1, 0), (1, 1), (0, 1))
        self.faces.append(tuple(self.vertex(at, spot(cell, *uv[k]), normal(at), shade(at), sway[k]) for k, at in enumerate(corners)))


# Thông


def bough(tree, base, angle, long, wide, drop, fold, shade, normal):
    """Một cành: hai nửa gập xuống hai bên sống cành như mái nhà, ngọn trĩu."""
    out, side = round_z(angle), round_z(angle + math.pi / 2)
    tip = base + out * long - UP * drop
    for way in (-1, 1):
        edge = side * way * wide * 0.5 - UP * fold
        corners = (base, base + edge, tip + edge, tip)
        across = (0.5, 0.5 + way * 0.5, 0.5 + way * 0.5, 0.5)
        ring = [tree.vertex(at, spot("needles", across[k], (0, 0, 1, 1)[k]), normal(at), shade(at), (0.0, 0.1, 0.35, 0.3)[k])
            for k, at in enumerate(corners)]
        tree.faces.append(tuple(ring if way > 0 else ring[::-1]))


def spruce(parts, name, seed, high, radius, bare, whorls, boughs, tint, plump=1.0):
    """Vân sam cao `high`, tán rộng `radius` ở tầng thấp nhất, thân trống tới `bare`."""
    tree = Leafage(parts, name, seed)
    rng = tree.rng
    trunk = 0.022 * high + 0.05
    tree.tube([((0, 0, -0.9), trunk * 1.25), ((0, 0, high * 0.55), trunk * 0.55)], 5, (0.62, 0.57, 0.52))

    def reach(z):
        return radius * max(1.0 - (z - bare) / (high - bare), 0.0) ** 0.8 + 0.12 * radius

    def normal(at):
        return Vector((at.x, at.y, 0)).normalized() * 0.8 + UP * (0.45 + 0.4 * at.z / high)

    def shade(at):
        out = min(math.hypot(at.x, at.y) / reach(max(at.z, bare)), 1.0)
        light = (0.30 + 0.70 * out ** 1.2) * (0.62 + 0.38 * min(at.z / high, 1.0))
        return [v * light for v in tint]

    # Lõi tối che các kẽ hở nhìn xuyên qua tán.
    dark = [v * 0.34 for v in tint]
    levels = [(bare + 0.02 * high) * (1 - t) + high * 0.93 * t for t in ((0.0, 0.3, 0.62, 1.0) if whorls > 7 else (0.0, 1.0))]
    for low, top in zip(levels, levels[1:]):
        tree.tube([((0, 0, z), radius * 0.36 * (1 - (z - levels[0]) / (levels[-1] - levels[0]))) for z in (low, top)], 5, dark, "needles", 0.3)
    turn = rng.uniform(0, math.tau)
    for i in range(whorls):
        share = i / (whorls - 1)
        z = bare + 0.09 * high + (high * 0.82 - bare) * share ** 0.95
        count = max(round(boughs * (1 - 0.45 * share)), 3)
        turn += 2.4
        for k in range(count):
            angle = turn + math.tau * (k + rng.uniform(-0.2, 0.2)) / count
            long = reach(z) * rng.uniform(0.78, 1.14)
            wide = min(long * 0.95, math.tau * reach(z) / count * 1.25) * plump
            base = Vector((0, 0, z + rng.uniform(-0.03, 0.03) * high))
            # Cành thấp trĩu hẳn xuống, cành gần ngọn gần như nằm ngang.
            drop = long * rng.uniform(0.62, 0.92) * (1 - 0.45 * share)
            bough(tree, base, angle, long, max(wide, 0.05 * high), min(drop, z + 0.1), wide * rng.uniform(0.26, 0.46), shade, normal)
    for k in range(2):
        side = round_z(turn + k * math.pi / 2, high * 0.05)
        foot = Vector((0, 0, high * 0.86))
        tree.card((foot - side, foot + side, foot + side + UP * high * 0.14, foot - side + UP * high * 0.14), "needles", shade, normal, (0, 0, 0.3, 0.3))
    return tree


def spruce_shade(parts, high, radius, bare, tint):
    """Ba hình nón chồng nhau."""
    shade = Leafage(parts, "Shade")
    for low, top, wide in ((0.0, 0.5, 0.92), (0.3, 0.76, 0.66), (0.58, 1.0, 0.42)):
        span = high - bare
        shade.tube([((0, 0, bare * 0.6 + span * low), radius * wide), ((0, 0, bare + span * top), 0.0)], 6, [v * 0.9 for v in tint], "needles", 0.2, 0.4)


# Cây tán tròn và bụi


def crown(tree, lobes, cards, size, tint, low, high, core):
    """Tán gồm nhiều khối cầu (giữa, bán kính): lõi tối bên trong, tấm lá quay đủ hướng bên ngoài."""
    rng = tree.rng
    middle = sum((Vector(at) * radius for at, radius in lobes), Vector()) / sum(radius for _, radius in lobes)

    def normal(at):
        return (at - middle).normalized() + UP * 0.35

    def shade(at):
        light = 0.42 + 0.58 * min(max((at.z - low) / (high - low), 0.0), 1.0)
        return [v * light for v in tint]

    if core:
        for at, radius in lobes:
            centre = Vector(at)
            tree.tube([(centre - UP * radius * 0.6, radius * 0.2), (centre, radius * 0.62), (centre + UP * radius * 0.6, 0.0)], 5, [v * 0.4 for v in tint], "leaves", 0.3)
    total = sum(radius ** 2 for _, radius in lobes)
    for at, radius in lobes:
        count = max(round(cards * radius ** 2 / total), 3)
        for i in range(count):
            # Rải đều trên mặt cầu, bỏ phần đáy.
            z = 1.0 - 1.62 * (i + 0.5) / count
            out = round_z(i * 2.399963 + rng.uniform(-0.3, 0.3), math.sqrt(max(1 - z * z, 0.0)), z)
            facing = (out + Vector([rng.gauss(0, 0.6) for _ in range(3)])).normalized()
            across = facing.cross(UP if abs(facing.z) < 0.9 else Vector((1, 0, 0))).normalized()
            along = across.cross(facing)
            spin = rng.uniform(0, math.tau)
            across, along = across * math.cos(spin) + along * math.sin(spin), along * math.cos(spin) - across * math.sin(spin)
            half = size * rng.uniform(0.8, 1.2) * 0.5
            centre = Vector(at) + out * radius * rng.uniform(0.62, 1.12)
            sway = 0.25
            tree.card([centre + across * x * half + along * y * half for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
                "leaves", shade, normal, (sway,) * 4)


OAK = [((0.2, -0.1, 6.55), 1.35), ((1.6, 0.35, 5.2), 1.3), ((-1.35, 0.9, 5.0), 1.45), ((-0.4, -1.65, 4.6), 1.3), ((0.6, 1.75, 4.2), 1.05), ((1.3, -1.35, 3.9), 0.95)]


def oak(parts, name, cards, size, detail):
    """Cây tán tròn cao chừng 8 m."""
    tree = Leafage(parts, name, "oak")
    bark = (0.62, 0.58, 0.52)
    tree.tube([((0, 0, -0.9), 0.36), ((0.05, 0, 2.4), 0.2), ((0.1, 0, 5.2), 0.09)] if detail else [((0, 0, -0.9), 0.34), ((0.1, 0, 4.6), 0.12)], 5 if detail else 4, bark)
    if detail:
        for at, _ in OAK[1:4]:
            tree.tube([((0.05, 0, 2.2), 0.13), (Vector(at) * 0.9, 0.04)], 3, bark)
    crown(tree, OAK, cards, size, (0.86, 0.88, 0.8), 2.6, 7.6, detail)


def lobe_shade(parts, lobes, trunk, tint):
    """Mỗi khối của tán là hai hình nón úp vào nhau."""
    shade = Leafage(parts, "Shade")
    for at, radius in lobes:
        centre = Vector(at)
        shade.tube([(centre - UP * radius, radius * 0.45), (centre + UP * radius * 0.15, radius * 1.08), (centre + UP * radius, 0.0)], 5, [v * 1.7 for v in tint], "leaves", 0.2, 0.6)
    if trunk:
        shade.tube([((0, 0, -0.5), 0.3), ((0, 0, 5.0), 0.0)], 3, (0.62, 0.58, 0.52))


BUSH = [((0.1, 0, 0.62), 0.62), ((-0.62, 0.3, 0.42), 0.5), ((0.45, -0.52, 0.4), 0.48)]


# Từng loại cây: (nhìn gần, nhìn xa). Vân sam nhìn từ trên xuống phải tối hơn cỏ.
NEEDLES = (0.72, 0.76, 0.74)


def pine_a(parts):
    spruce(parts, "Prop", "pine_a", 8.0, 2.35, 0.9, 10, 8, NEEDLES)
    spruce(parts, "Far", "pine_a", 8.0, 2.35, 0.9, 7, 4, NEEDLES, 1.15)
    spruce_shade(parts, 8.0, 2.35, 0.9, NEEDLES)


def pine_b(parts):
    spruce(parts, "Prop", "pine_b", 8.0, 1.65, 1.3, 11, 7, (0.64, 0.72, 0.68))
    spruce(parts, "Far", "pine_b", 8.0, 1.65, 1.3, 7, 4, (0.64, 0.72, 0.68), 1.15)
    spruce_shade(parts, 8.0, 1.65, 1.3, (0.64, 0.72, 0.68))


def round_tree(parts):
    oak(parts, "Prop", 84, 1.75, True)
    oak(parts, "Far", 30, 2.7, False)
    lobe_shade(parts, OAK, True, (0.86, 0.88, 0.8))


def sapling(parts):
    """Thông con cao chừng 2,4 m."""
    spruce(parts, "Prop", "sapling", 2.4, 0.95, 0.12, 6, 6, (0.8, 0.88, 0.76))
    spruce(parts, "Far", "sapling", 2.4, 0.95, 0.12, 4, 3, (0.8, 0.88, 0.76), 1.2)
    spruce_shade(parts, 2.4, 0.95, 0.12, (0.8, 0.88, 0.76))


def bush(parts):
    """Bụi thấp, cao chừng 1,3 m."""
    crown(Leafage(parts, "Prop", "bush"), BUSH, 58, 0.72, (0.78, 0.8, 0.7), -0.1, 1.2, True)
    crown(Leafage(parts, "Far", "bush"), BUSH, 14, 1.1, (0.78, 0.8, 0.7), -0.1, 1.2, False)
    lobe_shade(parts, BUSH, False, (0.78, 0.8, 0.7))


# Tầng thấp: mỗi loại một phần, gốc ở mặt đất. Pháp tuyến hướng lên để hòa vào nền.


def fan(plant, cell, count, wide, high, spread, tint, low=0.45):
    """Các tấm dựng đứng cắt chéo nhau quanh gốc, hơi ngả ra."""
    for k in range(count):
        angle = math.pi * k / count + plant.rng.uniform(-0.15, 0.15)
        side, out = round_z(angle, wide * 0.5), round_z(angle + math.pi / 2, spread)
        foot = out * plant.rng.uniform(-0.2, 0.2)
        top = foot + out * plant.rng.uniform(-1, 1) + UP * high
        plant.card((foot - side, foot + side, top + side, top - side), cell,
            lambda at: [v * (low + (1 - low) * min(at.z / high, 1)) for v in tint], lambda at: UP, (0, 0, 1, 1))


def ferns(plant):
    for k in range(7):
        angle = math.tau * k / 7 + plant.rng.uniform(-0.2, 0.2)
        out, side = round_z(angle), round_z(angle + math.pi / 2, 0.2)
        long = plant.rng.uniform(0.75, 1.0)
        stops = ((0.0, 0.0, 0.4), (0.45, 0.48, 0.85), (1.0, 0.36, 1.0))
        rows = [[plant.vertex(out * long * away + UP * z * long + side * way, spot("fern", 0.5 + way * 0.5, away),
            UP + out * 0.4, [v * light for v in (0.6, 0.68, 0.5)], away * 0.6) for way in (-1, 1)] for away, z, light in stops]
        for low, high in zip(rows, rows[1:]):
            plant.faces.append((low[0], low[1], high[1], high[0]))


def log(plant):
    """Khúc gỗ mục nằm trên đất, có mẩu cành gãy."""
    ends = [Vector((-1.5, 0, 0.16)), Vector((1.5, 0.1, 0.13))]
    sides = 6
    rings = []
    for i, (at, radius) in enumerate(zip(ends, (0.27, 0.2))):
        rings.append([plant.vertex(at + Vector((0, math.cos(a) * radius, math.sin(a) * radius)), spot("bark", 0.02 + 0.96 * k / sides, 0.02 + 0.96 * i),
            (0, math.cos(a), math.sin(a) + 0.3), (0.78, 0.8, 0.66)) for k, a in enumerate(math.tau * k / sides for k in range(sides + 1))])
    for k in range(sides):
        plant.faces.append((rings[0][k], rings[0][k + 1], rings[1][k + 1], rings[1][k]))
    for ring, way in ((rings[0], -1), (rings[1], 1)):
        cap = [plant.vertex(plant.points[i], spot("bark", 0.5 + 0.04 * k, 0.5), (way, 0, 0.2), (0.95, 0.85, 0.66)) for k, i in enumerate(ring[:-1])]
        plant.faces.append(tuple(cap if way < 0 else cap[::-1]))
    plant.tube([((0.4, 0, 0.2), 0.06), ((0.6, 0.35, 0.75), 0.02)], 3, (0.6, 0.56, 0.5))


def stump(plant):
    plant.tube([((0, 0, -0.4), 0.44), ((0, 0, 0.12), 0.31), ((0, 0, 0.52), 0.27)], 7, (0.7, 0.68, 0.58))
    top = [plant.vertex(round_z(math.tau * k / 7, 0.27, 0.52 + 0.05 * (k % 2)), spot("bark", 0.5 + 0.03 * k, 0.5), UP, (1.0, 0.92, 0.74)) for k in range(7)]
    plant.faces.append(tuple(top))


def undergrowth(parts):
    fan(Leafage(parts, "clump"), "grass", 3, 1.25, 0.78, 0.16, (0.5, 0.56, 0.4))
    fan(Leafage(parts, "tall"), "tall_grass", 3, 1.6, 1.12, 0.2, (0.56, 0.55, 0.46))
    ferns(Leafage(parts, "fern"))
    fan(Leafage(parts, "umbels"), "umbels", 2, 0.8, 0.75, 0.1, (0.68, 0.7, 0.62))
    fan(Leafage(parts, "thistles"), "thistles", 2, 0.75, 0.72, 0.1, (0.68, 0.68, 0.62))
    crown(Leafage(parts, "shrub", "shrub"), [((0, 0, 0.36), 0.42), ((0.38, 0.2, 0.24), 0.3)], 18, 0.72, (0.6, 0.66, 0.5), -0.2, 0.9, False)
    log(Leafage(parts, "log"))
    stump(Leafage(parts, "stump"))


MODELS = {"pine_a": pine_a, "pine_b": pine_b, "round_tree": round_tree, "sapling": sapling, "bush": bush, "undergrowth": undergrowth}


def build(name):
    """Dựng một mô hình vào cảnh trống, trả về số tam giác từng phần."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = []
    MODELS[name](parts)
    material = bpy.data.materials.new("Foliage")
    for part in parts:
        mesh = bpy.data.meshes.new(part.name)
        mesh.from_pydata(part.points, [], part.faces)
        mesh.materials.append(material)
        layer = mesh.uv_layers.new(name="UVMap")
        for face in mesh.polygons:
            face.use_smooth = True
            for corner, i in zip(face.loop_indices, face.vertices):
                layer.data[corner].uv = part.uvs[i]
        colors = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        for item, tint in zip(colors.data, part.tints):
            item.color = tint
        mesh.color_attributes.active_color = colors
        mesh.normals_split_custom_set_from_vertices(part.normals)
        bpy.context.collection.objects.link(bpy.data.objects.new(part.name, mesh))
    return ", ".join("%s %d" % (part.name, part.triangles()) for part in parts)
