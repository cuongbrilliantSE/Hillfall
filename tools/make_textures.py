"""Tạo ảnh chất liệu lặp được cho đất, đá, gỗ, vải và nhà cửa.

    python3 tools/make_textures.py assets/textures [tên...]

Không ghi tên thì tạo tất cả. Chạy lại ra đúng file cũ. Mỗi tên cho ảnh màu <tên>.png và ảnh nổi
<tên>_n.png (chỉ đất cỏ không có). Chiều v (dọc ảnh) là chiều thớ gỗ, chiều mái đổ và chiều cao tường.
Đá núi và cỏ là ảnh xám quanh một mức cố định, để nhân lên màu có sẵn mà không làm tối đi.
Riêng foliage.png là một tấm nhiều hình cành lá nền trong suốt, chỗ từng hình nằm ở leaf_sheet.py.
"""

import os
import sys
import zlib

import numpy as np
from PIL import Image, ImageDraw

import leaf_sheet

# Mức trung bình của ảnh xám; LEVELS trong scripts/surfaces.gd và CRAG_LEVEL trong shaders/terrain.gdshader phải theo.
CRAG_LEVEL = 0.66
TURF_LEVEL = 0.5


def tone(text):
    return np.array([int(text[i:i + 2], 16) for i in (0, 2, 4)], float) / 255.0


def ramp(t, *stops):
    """Đổi giá trị 0..1 thành màu theo các mốc (vị trí, màu)."""
    places = [stop[0] for stop in stops]
    colors = np.array([tone(stop[1]) for stop in stops])
    return np.stack([np.interp(np.clip(t, 0, 1), places, colors[:, k]) for k in range(3)], -1)


def blend(a, b, t):
    t = np.clip(t, 0, 1)[..., None]
    return a * (1 - t) + b * t


class Canvas:
    """Ô vuông `size` điểm ảnh, nhiễu lấy từ số gốc theo tên ảnh nên thêm ảnh mới không đổi ảnh cũ."""

    def __init__(self, name, size):
        self.size = size
        self.rng = np.random.default_rng(zlib.crc32(name.encode()))
        self.y, self.x = np.mgrid[0:size, 0:size].astype(float)
        self.fx = np.fft.fftfreq(size)[None, :]
        self.fy = np.fft.fftfreq(size)[:, None]

    def noise(self, across, along):
        """Nhiễu lặp được, mịn cỡ `across` điểm theo bề ngang, `along` theo bề dọc; độ lệch chuẩn 1."""
        blur = np.exp(-2 * np.pi ** 2 * ((self.fx * across) ** 2 + (self.fy * along) ** 2))
        field = np.real(np.fft.ifft2(np.fft.fft2(self.rng.standard_normal((self.size,) * 2)) * blur))
        return (field - field.mean()) / field.std()

    def bend(self, field, shift):
        """Xê dịch từng hàng theo bề ngang."""
        x = (self.x + shift) % self.size
        left = np.floor(x).astype(int) % self.size
        part = x - np.floor(x)
        rows = self.y.astype(int)
        return field[rows, left] * (1 - part) + field[rows, (left + 1) % self.size] * part

    def cells(self, count, wobble):
        """Chia ảnh thành `count` mảnh không đều. Trả về (mảnh nào, khoảng tới mạch, vị trí trong mảnh)."""
        spots = self.rng.uniform(0, self.size, (count, 2))
        best = np.full((self.size,) * 2, 1e9)
        second = best.copy()
        owner = np.zeros((self.size,) * 2, int)
        offset = np.zeros((self.size, self.size, 2))
        half = self.size / 2
        for i, (sx, sy) in enumerate(spots):
            dx = (self.x + wobble[0] - sx + half) % self.size - half
            dy = (self.y + wobble[1] - sy + half) % self.size - half
            away = np.hypot(dx, dy)
            closer = away < best
            second = np.where(closer, best, np.minimum(second, away))
            best = np.where(closer, away, best)
            owner[closer] = i
            offset[closer] = np.stack([dx, dy], -1)[closer]
        return owner, second - best, offset


def bumps(height, strength):
    """Ảnh pháp tuyến của mặt có độ cao `height`, trục xanh lá hướng lên."""
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    length = np.sqrt(dx * dx + dy * dy + 1)
    return np.stack([-dx / length, dy / length, 1 / length], -1) * 0.5 + 0.5


def grey(t, level):
    """Ảnh xám có trung bình đúng `level`."""
    t = np.clip(t, 0.02, None)
    return np.repeat((t / t.mean() * level)[..., None], 3, -1)


def timber(c, crack, *stops):
    """Gỗ phơi nắng: thớ dọc uốn quanh mắt gỗ, có vết nứt."""
    n = c.size
    shift = c.noise(60, 140) * 14
    knots = np.zeros((n, n))
    for _ in range(9):
        cx, cy = c.rng.uniform(0, n, 2)
        dx = (c.x - cx + n / 2) % n - n / 2
        dy = (c.y - cy + n / 2) % n - n / 2
        radius = c.rng.uniform(9, 17)
        away = np.hypot(dx, dy * 0.55)
        shift += np.sign(dx) * radius * 1.3 * np.exp(-(away / (radius * 2.2)) ** 2)
        knots = np.maximum(knots, np.exp(-(away / radius) ** 2))
    fine = c.bend(c.noise(0.9, 60), shift)
    grain = c.bend(c.noise(3.2, 170), shift)
    cracks = np.clip(c.bend(c.noise(2.0, 85), shift) - crack, 0, 1.1) / 1.1
    t = 0.60 + fine * 0.055 + grain * 0.055 + c.noise(30, 160) * 0.06 - cracks * 0.62 - knots * 0.34
    color = ramp(t, *stops)
    warm = np.clip(c.noise(45, 120) * 0.5, 0, 1) * 0.22
    color = blend(color, color * np.array([1.12, 0.95, 0.75]), warm)
    return color, bumps(fine * 0.10 + grain * 0.12 - cracks * 1.5 - knots * 0.5, 1.6)


def wood(c):
    return timber(c, 1.45, (0, "1a1714"), (0.3, "443d35"), (0.55, "6f675c"), (0.8, "948b7e"), (1, "b3aba0"))


def wood_pale(c):
    return timber(c, 1.75, (0, "26211b"), (0.3, "5f5548"), (0.55, "8f8472"), (0.8, "b0a695"), (1, "cbc3b4"))


def rope(c):
    """u dọc dây, v là một vòng quanh dây."""
    u, v = c.x / c.size, c.y / c.size
    strand = np.sin(np.pi * ((u * 4 + v) % 1)) ** 0.7
    fibre = np.sin(2 * np.pi * (u * 28 + v * 20)) * 0.06 + c.noise(2, 1) * 0.05
    edge = np.sin(np.pi * (v + 0.5 / c.size)) ** 0.45
    around = 0.5 - 0.5 * np.cos(2 * np.pi * v)
    t = (0.2 + 0.6 * strand + fibre + c.noise(30, 30) * 0.05) * (0.45 + 0.55 * edge)
    return ramp(t, (0, "231c15"), (0.35, "5b4d3b"), (0.7, "8c7c62"), (1, "ae9e80")), bumps(strand * around + fibre, 9)


def iron(c):
    dents = c.noise(4, 4) * 0.5 + c.noise(14, 14) * 0.6
    rust = np.clip(c.noise(20, 20) * 0.5 + 0.2, 0, 1)
    color = ramp(0.45 + dents * 0.10 + c.noise(1, 1) * 0.03, (0, "141312"), (0.5, "3c3936"), (1, "716a62"))
    return color * (1 - rust[..., None] * 0.4) + tone("5a3d2a") * rust[..., None] * 0.35, bumps(dents, 0.8)


def limestone(c):
    pits = np.clip(c.noise(3.5, 3.5) - 1.3, 0, 2)
    t = 0.62 + c.noise(3, 3) * 0.05 + c.noise(12, 12) * 0.06 + c.noise(60, 60) * 0.035 - pits * 0.25
    lumps = c.noise(3, 3) * 0.35 + c.noise(10, 10) * 0.7 + c.noise(40, 40)
    return (ramp(t, (0, "2f2d2a"), (0.4, "77736a"), (0.7, "aaa59a"), (1, "d6d2c6")), bumps(lumps * 0.5 - pits * 0.6, 1.6))


def cloth(c):
    """Vải dệt gần trắng, màu lấy từ màu đỉnh."""
    turn = 2 * np.pi / c.size
    weave = (0.5 + 0.25 * np.sin(c.x * turn * 64) * np.sign(np.sin((c.y + 0.5) * turn * 32))
        + 0.25 * np.sin(c.y * turn * 64))
    t = 0.72 + (weave - 0.5) * 0.22 + c.noise(25, 25) * 0.09 + c.noise(5, 5) * 0.05
    return np.repeat(np.clip(t, 0, 1)[..., None], 3, -1), bumps(weave * 0.5 + c.noise(16, 40) * 0.9, 1.3)


def leather(c):
    """Da thuộc: nếp nhăn li ti chia mặt da thành mảnh nhỏ."""
    _, seam, _ = c.cells(420, (c.noise(5, 5) * 2.5, c.noise(5, 5) * 2.5))
    crease = np.exp(-seam / 1.6)
    t = 0.52 + c.noise(22, 22) * 0.11 + c.noise(2, 2) * 0.03 - crease * 0.20
    return ramp(t, (0, "20150e"), (0.5, "664a35"), (1, "a07f60")), bumps(c.noise(8, 8) * 0.4 - crease * 0.7, 1.4)


def thatch(c):
    """Mái tranh: thớ dọc, bốn lớp chồng nhau, lấm tấm rêu."""
    straw = c.noise(0.7, 28) * 0.5 + c.noise(1.6, 60) * 0.4 + c.noise(9, 30) * 0.35
    drop = (c.y + c.noise(3, 3) * 4 + c.noise(14, 400) * 5) % 128 / 128
    t = 0.5 + straw * 0.2 - 0.42 * np.exp(-drop * 7) + 0.12 * drop
    color = ramp(t, (0, "2f2b27"), (1, "8d8372")) * (1 + 0.10 * c.noise(50, 50))[..., None]
    moss = np.clip(c.noise(26, 26) - 0.9, 0, 1) * 0.55
    color = blend(color, tone("5c6136") * (0.6 + 0.8 * np.clip(t, 0, 1))[..., None], moss)
    return color, bumps(straw * 0.35 - np.exp(-drop * 7) * 1.2, 1.5)


def planks(c):
    """Ván dọc, mỗi tấm một sắc."""
    wide = 64
    each = c.rng.uniform(-0.16, 0.16, c.size // wide)[(c.x // wide).astype(int)]
    edge = np.minimum(c.x % wide, wide - 1 - c.x % wide)
    gap = np.exp(-edge / 1.6)
    grain = c.noise(1.1, 50) * 0.13 + c.noise(3, 120) * 0.09
    t = 0.52 + each + grain + c.noise(20, 20) * 0.05 - 0.5 * gap
    return ramp(t, (0, "2c241c"), (1, "8a7358")), bumps(grain * 1.5 - gap * 2.0, 1.2)


def masonry(c):
    """Tám hàng đá đẽo lệch mạch."""
    n, high = c.size, 64
    each = np.zeros((n, n))
    seam = np.zeros((n, n))
    for row in range(n // high):
        start = int(c.rng.integers(0, 60))
        cuts = [start]
        while cuts[-1] < start + n - 180:
            cuts.append(cuts[-1] + int(c.rng.integers(60, 120)))
        cuts = np.array(cuts)
        x = (c.x[0] - start) % n + start
        k = np.searchsorted(cuts, x, side="right") - 1
        ends = np.append(cuts[1:], start + n)
        sides = np.minimum(x - cuts[k], ends[k] - 1 - x)
        each[row * high:(row + 1) * high] = c.rng.uniform(-0.2, 0.2, len(cuts))[k]
        for y in range(high):
            seam[row * high + y] = np.minimum(sides, min(y, high - 1 - y))
    # Mép ảnh rơi vào giữa một hàng đá, không trùng mạch vữa.
    each, seam = np.roll(each, high // 2, 0), np.roll(seam, high // 2, 0)
    joint = np.exp(-np.clip(seam + c.noise(4, 4) * 1.3, 0, None) / 2.2)
    rough = c.noise(5, 5) * 0.07 + c.noise(24, 24) * 0.07 + c.noise(1, 1) * 0.04
    return ramp(0.55 + each + rough - 0.5 * joint, (0, "2e2f31"), (1, "9b9a94")), bumps(rough * 4 - joint * 2.5, 1.2)


def plaster(c):
    """Vữa trát loang lổ, ố dọc theo chỗ nước chảy."""
    stain = np.clip(c.noise(18, 90) * 0.5 + c.noise(50, 50) * 0.5, -2, 2)
    cracks = np.exp(-c.cells(26, (c.noise(9, 9) * 9, c.noise(9, 9) * 9))[1] / 0.9)
    t = 0.66 + stain * 0.09 + c.noise(4, 4) * 0.035 + c.noise(1, 1) * 0.02 - cracks * 0.22
    return (ramp(t, (0, "4a4034"), (0.45, "8c7f69"), (0.75, "b3a78d"), (1, "cfc5ad")),
        bumps(c.noise(5, 5) * 0.25 + c.noise(22, 22) * 0.6 - cracks * 0.6, 1.2))


def shingle(c):
    """Ngói gỗ xẻ, hàng dưới thò ra dưới hàng trên."""
    high, wide = 64, 32
    row = (c.y // high).astype(int)
    x = (c.x + row % 2 * wide // 2) % c.size
    column = (x // wide).astype(int)
    each = c.rng.uniform(-0.2, 0.2, (c.size // high, c.size // wide))[row, column]
    side = np.exp(-np.minimum(x % wide, wide - 1 - x % wide) / 1.2)
    under = np.exp(-(c.y % high) / 4)
    grain = c.noise(1, 14) * 0.07
    t = 0.45 + each + 0.25 * (c.y % high) / high - 0.35 * side - 0.45 * under + grain
    return ramp(t, (0, "24262a"), (1, "77736e")), bumps((c.y % high) / high * 2 - side + grain * 2, 1.5)


def crag(c):
    """Vách đá: khối lớn nứt thành khối nhỏ, mỗi mặt nghiêng một hướng. Dùng cho sườn núi và tảng đá."""
    height = np.zeros((c.size,) * 2)
    shade = height.copy()
    for count, weight in ((14, 1.0), (70, 0.5), (360, 0.22)):
        reach = c.size / np.sqrt(count)
        wobble = (c.noise(reach * 0.2, reach * 0.2) * reach * 0.045, c.noise(reach * 0.2, reach * 0.2) * reach * 0.045)
        owner, seam, offset = c.cells(count, wobble)
        lean = c.rng.normal(0, 1, (count, 2))[owner]
        face = (lean * offset).sum(-1) / reach
        crack = np.exp(-seam / (1.2 + weight * 2.2))
        height += weight * reach * (0.16 * face - 0.05 * crack)
        shade += weight * (0.15 * c.rng.normal(0, 1, count)[owner] + 0.16 * face - 0.20 * crack)
    grit = c.noise(1.2, 1.2) * 0.04 + c.noise(5, 5) * 0.05 + c.noise(40, 40) * 0.05
    return grey(0.7 + shade * 0.55 + grit, CRAG_LEVEL), bumps(height + grit * 6, 0.55)


def turf(c):
    """Cỏ ngắn nhìn từ trên: nhiều nét nhỏ chồng nhau, vẽ lớn gấp đôi rồi thu lại."""
    n = c.size * 2
    sheet = Image.new("L", (n, n), 70)
    pen = ImageDraw.Draw(sheet)
    count = 26000
    for i in range(count):
        x, y = c.rng.uniform(0, n, 2)
        angle, length = c.rng.normal(-1.57, 0.9), c.rng.uniform(12, 30)
        shade = int(np.clip(70 + i / count * 85 + c.rng.normal(0, 26), 10, 255))
        dx, dy = length * np.cos(angle), length * np.sin(angle)
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                if -40 < x + ox < n + 40 and -40 < y + oy < n + 40:
                    pen.line((x + ox, y + oy, x + ox + dx, y + oy + dy), fill=shade, width=3)
    return grey(np.asarray(sheet.resize((c.size,) * 2, Image.BOX), float), TURF_LEVEL), None


def litter(c):
    """Nền rừng nhìn từ trên: lá thông và lá rụng chồng nhau, ảnh xám để nhân lên màu đất."""
    n = c.size * 2
    sheet = Image.new("L", (n, n), 80)
    pen = ImageDraw.Draw(sheet)
    count = 15000
    for i in range(count):
        x, y = c.rng.uniform(0, n, 2)
        angle, long = c.rng.uniform(0, 2 * np.pi), c.rng.uniform(7, 17)
        shade = int(np.clip(45 + i / count * 80 + c.rng.normal(0, 38), 8, 255))
        ax, ay = long * np.cos(angle), long * np.sin(angle)
        leaf = i % 4 == 0
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                px, py = x + ox, y + oy
                if not (-40 < px < n + 40 and -40 < py < n + 40):
                    continue
                if leaf:
                    pen.polygon([(px - ax, py - ay), (px - ay * 0.5, py + ax * 0.5), (px + ax, py + ay), (px + ay * 0.5, py - ax * 0.5)], fill=shade)
                else:
                    pen.line((px - ax, py - ay, px + ax, py + ay), fill=shade, width=2)
    return grey(np.asarray(sheet.resize((c.size,) * 2, Image.BOX), float), TURF_LEVEL), None


class Sprig:
    """Bút vẽ cành lá lên một ô của foliage.png. Tọa độ 0..1, y đi lên từ gốc cành; vẽ to gấp ba rồi thu lại."""

    BLOW = 3

    def __init__(self, name, rng):
        left, top, right, bottom = leaf_sheet.CELLS[name]
        self.wide, self.high = (right - left) * self.BLOW, (bottom - top) * self.BLOW
        self.sheet = Image.new("RGBA", (self.wide, self.high), (0, 0, 0, 0))
        self.pen = ImageDraw.Draw(self.sheet)
        self.rng = rng

    def at(self, x, y):
        return x * self.wide, (1.0 - y) * self.high

    def color(self, low, high, t, spread=0.05):
        t = np.clip(t + self.rng.normal(0, 0.12), 0, 1)
        value = (tone(low) * (1 - t) + tone(high) * t) * (1 + self.rng.normal(0, spread))
        return tuple(int(v) for v in np.clip(value * 255, 0, 255)) + (255,)

    def line(self, start, end, wide, color):
        """`wide` tính bằng điểm ảnh của ảnh cuối."""
        self.pen.line((*self.at(*start), *self.at(*end)), fill=color, width=max(1, round(wide * self.BLOW)))

    def blade(self, x, y, angle, long, wide, bend, color, steps=6):
        """Lá thuôn: từ (x, y) đi theo `angle` (radian, 90 độ là lên), cong dần `bend`. Dài, rộng tính theo bề ngang ô."""
        px, py = self.at(x, y)
        left, right = [], []
        for i in range(steps + 1):
            t = i / steps
            half = wide * self.wide * 0.5 * (1 - t ** 1.6)
            dx, dy = np.cos(angle), -np.sin(angle)
            left.append((px - dy * half, py + dx * half))
            right.append((px + dy * half, py - dx * half))
            px, py = px + dx * long * self.wide / steps, py + dy * long * self.wide / steps
            angle += bend / steps
        self.pen.polygon(left + right[::-1], fill=color)

    def leaf(self, x, y, angle, long, plump, color, vein):
        """Lá bầu có gân giữa; dài tính theo bề ngang ô."""
        px, py = self.at(x, y)
        dx, dy = np.cos(angle), -np.sin(angle)
        long *= self.wide
        edge = [(0, 0), (0.25, 0.8), (0.5, 1.0), (0.78, 0.65), (1, 0)]
        side = [(px + dx * long * a - dy * long * plump * b, py + dy * long * a + dx * long * plump * b) for a, b in edge]
        other = [(px + dx * long * a + dy * long * plump * b, py + dy * long * a - dx * long * plump * b) for a, b in edge]
        self.pen.polygon(side + other[::-1], fill=color)
        self.pen.line((px, py, px + dx * long * 0.9, py + dy * long * 0.9), fill=vein, width=self.BLOW)


def paint_needles(s):
    """Cành vân sam nhìn từ trên: cành con chếch về phía ngọn, mỗi cành con phủ kín lá kim."""
    rng = s.rng
    s.line((0.5, 0.0), (0.5, 0.9), 5, (52, 42, 32, 255))
    for layer, (low, high) in enumerate((("141d14", "26362a"), ("22311f", "42583a"), ("2f422c", "6b8257"))):
        for t in np.arange(0.0, 0.97, 0.052):
            for way in (-1, 1):
                t0 = t + rng.uniform(-0.02, 0.02) + layer * 0.017
                long = (0.52 * (1 - t0) ** 0.75 + 0.05) * rng.uniform(0.72, 1.0) * (1.0 - 0.1 * layer)
                angle = np.pi / 2 - way * rng.uniform(0.85, 1.2) * (1 - 0.35 * t0)
                x, y = 0.5, max(t0, 0.0) * 0.93
                pieces = max(int(long * 120), 4)
                for i in range(pieces):
                    u = i / pieces
                    px, py = x + np.cos(angle) * long * u, y + np.sin(angle) * long * u
                    angle += way * 0.22 / pieces
                    s.line((px, py), (x + np.cos(angle) * long * (u + 1 / pieces), y + np.sin(angle) * long * (u + 1 / pieces)), 1.6, (50, 42, 30, 255))
                    for side in (-1, 1):
                        lean = angle + side * rng.uniform(0.45, 0.95)
                        reach = rng.uniform(0.032, 0.05) * (1 - 0.45 * u)
                        s.line((px, py), (px + np.cos(lean) * reach, py + np.sin(lean) * reach), 1.9, s.color(low, high, 0.2 + 0.75 * u))
    for i in range(60):
        lean = np.pi / 2 + rng.uniform(-0.7, 0.7)
        y = rng.uniform(0.86, 0.93)
        s.line((0.5, y), (0.5 + np.cos(lean) * 0.05, y + np.sin(lean) * 0.05), 1.9, s.color("2f422c", "6b8257", 0.8))


def paint_leaves(s):
    """Một chùm lá tròn mép lởm chởm, lá trên sáng hơn lá dưới, còn kẽ hở nhìn xuyên qua."""
    rng = s.rng
    for i in range(9):
        angle = np.pi / 2 + rng.uniform(-1.9, 1.9)
        s.line((0.5, 0.42), (0.5 + np.cos(angle) * 0.36, 0.5 + np.sin(angle) * 0.36), 3, (58, 47, 36, 255))
    tufts = [(0.5 + np.cos(a) * r, 0.5 + np.sin(a) * r) for a, r in zip(rng.uniform(0, 2 * np.pi, 26), 0.37 * np.sqrt(rng.uniform(0, 1, 26)))]
    count = 620
    for i in range(count):
        cx, cy = tufts[rng.integers(len(tufts))]
        x, y = cx + rng.normal(0, 0.05), cy + rng.normal(0, 0.05)
        x, y = np.clip(x, 0.09, 0.91), np.clip(y, 0.09, 0.91)
        out = np.arctan2(y - 0.5, x - 0.5) + rng.normal(0, 0.9)
        t = i / count
        color = s.color("1c2815", "718050", 0.05 + 0.65 * t + 0.25 * (y - 0.5), 0.08)
        s.leaf(x, y, out, rng.uniform(0.05, 0.08), rng.uniform(0.28, 0.4), color, tuple(int(v * 0.8) for v in color[:3]) + (255,))


def paint_fern(s):
    """Một tàu dương xỉ, lá chét ngắn dần về ngọn."""
    s.line((0.5, 0.0), (0.5, 0.96), 3, (74, 74, 44, 255))
    for y in np.arange(0.1, 0.96, 0.021):
        long = 0.46 * np.sin(np.pi * min((y + 0.12) / 1.1, 1.0)) ** 0.8 * (1.08 - y) ** 0.45
        for way in (-1, 1):
            angle = np.pi / 2 - way * (1.22 - 0.35 * y + s.rng.normal(0, 0.06))
            s.blade(0.5, y, angle, long, 0.036, way * -0.3, s.color("2b3b1c", "71814a", 0.35 + 0.5 * y))


def paint_grass(s, count, high, dry, seeds):
    rng = s.rng
    ratio = s.high / s.wide
    for i in range(count):
        t = i / count
        x = 0.5 + rng.normal(0, 0.1)
        lean = (x - 0.5) * 2.2 + rng.normal(0, 0.22)
        long = ratio * rng.uniform(*high) * (1 - 0.35 * abs(lean))
        color = s.color("26321a", "7d8652", 0.15 + 0.7 * t) if rng.uniform() > dry else s.color("5b5434", "a89c6e", 0.2 + 0.7 * t)
        s.blade(np.clip(x, 0.1, 0.9), 0.0, np.pi / 2 - lean * 0.75, long, rng.uniform(0.011, 0.02), -lean * 0.75, color)
        if seeds and i % 3 == 0:
            angle = np.pi / 2 - lean * 0.55
            top = (np.clip(x, 0.1, 0.9) + np.cos(angle) * long * 0.98, np.sin(angle) * long * 0.98 / ratio)
            s.line((np.clip(x, 0.1, 0.9), 0), top, 1.6, s.color("6d6440", "a3966a", 0.6))
            for k in range(9):
                s.blade(top[0] + rng.normal(0, 0.006), top[1] - k * 0.018, angle + rng.normal(0, 0.5), 0.032, 0.012, 0, s.color("7d6f48", "bbab7f", 0.6), 2)


def paint_flowers(s, petals, umbel):
    """Vài thân hoa mảnh giữa đám lá thấp."""
    rng = s.rng
    paint_grass(s, 34, (0.25, 0.55), 0.1, False)
    for i in range(9):
        x = rng.uniform(0.3, 0.7)
        end = (np.clip(x + rng.normal(0, 0.16), 0.12, 0.88), rng.uniform(0.55, 0.88))
        s.line((x, 0), end, 2, (84, 92, 54, 255))
        for k in range(26 if umbel else 14):
            angle, away = rng.uniform(0, 2 * np.pi), np.sqrt(rng.uniform(0, 1))
            wide = 0.085 if umbel else 0.035
            px, py = end[0] + np.cos(angle) * away * wide, end[1] + np.sin(angle) * away * wide * (0.45 if umbel else 1.2)
            if umbel:
                s.line((end[0], end[1] - 0.05), (px, py), 1, (84, 92, 54, 255))
            s.leaf(px, py, rng.uniform(0, 2 * np.pi), 0.026, 0.45, s.color(*petals, 0.5), s.color(*petals, 0.2))


def paint_bark(s):
    """Vỏ cây nứt dọc, phủ kín cả ô."""
    canvas = Canvas("bark", 256)
    ridges = canvas.noise(2.2, 22) * 0.6 + canvas.noise(5, 40) * 0.7 + canvas.noise(1, 5) * 0.25
    color = ramp(0.45 + ridges * 0.17, (0, "1d1a17"), (0.45, "4a433b"), (1, "8a8175"))
    color = blend(color, tone("4c5436"), np.clip(canvas.noise(24, 40) - 0.7, 0, 1) * 0.6)
    pixels = Image.fromarray((np.clip(color, 0, 1) * 255).astype(np.uint8)).convert("RGBA")
    s.sheet = pixels.resize((s.wide, s.high), Image.BICUBIC)


def foliage(c):
    """Tấm lá chung. Chỗ trong suốt mang màu lá trung bình để mép lá không viền đen hay trắng."""
    painters = {
        "needles": paint_needles, "leaves": paint_leaves, "fern": paint_fern,
        "grass": lambda s: paint_grass(s, 120, (0.35, 0.95), 0.16, False),
        "tall_grass": lambda s: paint_grass(s, 84, (0.5, 0.97), 0.42, True),
        "umbels": lambda s: paint_flowers(s, ("a9a68e", "d8d3bd"), True),
        "thistles": lambda s: paint_flowers(s, ("6e3f45", "a86a68"), False),
        "bark": paint_bark,
    }
    sheet = np.zeros((c.size, c.size, 4))
    for name, paint in painters.items():
        left, top, right, bottom = leaf_sheet.CELLS[name]
        sprig = Sprig(name, np.random.default_rng(zlib.crc32(name.encode())))
        paint(sprig)
        pixels = np.asarray(sprig.sheet, float).reshape(bottom - top, sprig.BLOW, right - left, sprig.BLOW, 4) / 255.0
        cover = pixels[..., 3:].mean((1, 3))
        color = (pixels[..., :3] * pixels[..., 3:]).mean((1, 3)) / np.maximum(cover, 1e-6)
        # Lá sát mép ô bị xén tròn để không lẫn sang ô bên; gốc cây ở mép dưới thì giữ.
        if name != "bark":
            cover[:3] = cover[:, :3] = cover[:, -3:] = 0
            middle = (color * cover).sum((0, 1)) / cover.sum()
            color = np.where(cover > 0.02, color, middle)
        sheet[top:bottom, left:right] = np.concatenate([color, cover], -1)
    return sheet, None


SURFACES = {
    "wood": (wood, 1024), "wood_pale": (wood_pale, 1024), "rope": (rope, 256), "iron": (iron, 256),
    "limestone": (limestone, 512), "cloth": (cloth, 512), "leather": (leather, 256), "thatch": (thatch, 512),
    "planks": (planks, 512), "masonry": (masonry, 512), "plaster": (plaster, 512), "shingle": (shingle, 512),
    "crag": (crag, 512), "turf": (turf, 512),
    "litter": (litter, 512), "foliage": (foliage, leaf_sheet.SIZE),
}


def save(folder, name, values):
    pixels = Image.fromarray((np.clip(values, 0, 1) * 255 + 0.5).astype(np.uint8))
    pixels.save(os.path.join(folder, name + ".png"), optimize=True)


def main():
    folder, names = sys.argv[1], sys.argv[2:] or list(SURFACES)
    os.makedirs(folder, exist_ok=True)
    for name in names:
        make, size = SURFACES[name]
        color, relief = make(Canvas(name, size))
        save(folder, name, color)
        if relief is not None:
            save(folder, name + "_n", relief)
        print(name, size)


if __name__ == "__main__":
    main()
