# Hillfall (Sạt Đồi)

Game 3D theo lượt cho PC: hai phe Xanh và Đỏ dùng máy bắn đá và nỏ lớn công phá nhau trên một sa bàn. Đạn bay theo vật lý, có gió ba chiều. Đất bị đào hố, lún và trượt, nên có thể hạ máy địch bằng cách bắn trúng hoặc làm sập đất dưới chân nó.

![Màn hình đầu trận](media/man-hinh.jpg)

## Luật chính

- Mỗi phe có 5 máy và một tòa thành. Diệt hết máy đối phương hoặc phá được thành thì thắng.
- Mỗi lượt kéo được một máy đi, rồi bắn hoặc kê lại máy.
- Bên bị bắn được né hoặc dựng khiên khi đạn đang bay. Thành thì có hai tấm màn chắn, mỗi tấm đỡ một nửa sát thương.
- Máy vừa bắn trúng thành thì kíp mệt, không né được phát đáp trả.
- Sau 20 vòng, phe có thành vững hơn thắng.
- Đấu với máy (ba độ khó) hoặc hai người chơi chung một máy tính.

## Chạy

Cần [Godot 4.8](https://godotengine.org/download). Mở thư mục này bằng Godot rồi bấm F5, hoặc:

```bash
godot --path . --import
godot --path .
```

## Phím

| Phím | Việc |
|---|---|
| Bấm vào máy, 1–5, Tab | Chọn máy |
| Mũi tên | Kéo máy đi trước khi bắn; né khi đạn tới |
| C | Dựng khiên cho máy hoặc căng màn chắn cho thành khi đạn tới |
| Tab lúc đạn tới | Đổi chỗ cần che |
| Q / E | Giảm, tăng lực |
| W / S | Nâng, hạ góc bắn |
| Kéo chuột, A / D | Xoay hướng bắn |
| Z / X | Đổi loại đạn |
| K | Kê lại máy |
| Space / Enter | Bắn / kết thúc lượt |
| Chuột phải, bánh xe | Xoay, phóng to camera |
| F2 / F4 | Đổi chế độ chơi / độ khó |
| H / Esc | Bảng phím đầy đủ / cài đặt |

## Kiểm thử

Các script tìm Godot qua biến `GODOT`:

```bash
GODOT=/đường/dẫn/godot tests/run.sh
GODOT=/đường/dẫn/godot tests/measure_matches.sh 60 1 6
```

Lệnh thứ hai cho người chơi giả đánh nhiều trận để đo cân bằng.

## Xuất bản Windows

Cài bộ mẫu xuất của Godot 4.8, rồi:

```bash
mkdir -p build/windows
godot --headless --path . --export-release Windows build/windows/Hillfall.exe
```

## Cấu trúc

| Thư mục | Nội dung |
|---|---|
| `scripts/` | Luật chơi, vật lý, hình ảnh, giao diện |
| `scenes/`, `shaders/`, `config/` | Cảnh, shader, thông số cân bằng |
| `assets/` | Mô hình, vân bề mặt, tiếng, phông chữ |
| `tools/` | Script tạo mô hình (Blender), vân và tiếng (Python) |
| `tests/` | Kiểm thử và đo cân bằng |

Nguồn tài nguyên: [assets/NGUON.md](assets/NGUON.md). Phông Noto Serif theo giấy phép SIL Open Font License 1.1.
