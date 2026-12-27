"""Chỗ của từng hình trên ảnh lá chung (foliage.png), dùng cho cả lúc vẽ ảnh lẫn lúc dựng mô hình.

Mỗi ô là (trái, trên, phải, dưới), điểm ảnh. Hình cành và cây cỏ đều mọc từ mép dưới của ô lên.
"""

SIZE = 1024
CELLS = {
    "needles": (0, 0, 512, 512),
    "leaves": (512, 0, 1024, 512),
    "fern": (0, 512, 256, 1024),
    "grass": (256, 512, 640, 768),
    "tall_grass": (640, 512, 1024, 768),
    "umbels": (256, 768, 512, 1024),
    "thistles": (512, 768, 768, 1024),
    "bark": (768, 768, 1024, 1024),
}


def spot(name, across, up):
    """Tọa độ ảnh (u, v hướng lên) của một điểm trong ô: `across` và `up` từ 0 tới 1."""
    left, top, right, bottom = CELLS[name]
    return ((left + (right - left) * across) / SIZE, 1.0 - (bottom - (bottom - top) * up) / SIZE)
