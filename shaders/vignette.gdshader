shader_type canvas_item;
// Tối dần về bốn góc màn hình, giữa để nguyên.

uniform vec3 shade : source_color;
uniform float strength;
// Khoảng cách tới giữa màn hình, theo phần chiều cao: bắt đầu tối và tối nhất.
uniform vec2 span;

void fragment() {
	float away = length((UV - 0.5) * vec2(1.15, 1.0));
	COLOR = vec4(shade, smoothstep(span.x, span.y, away) * strength);
}
