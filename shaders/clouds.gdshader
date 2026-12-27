shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Dải mây mỏng nằm ngang quanh bàn, thấp hơn mép khung. Tan dần khi tới gần bàn và khi ra xa.

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec3 tone : source_color;
uniform float density;
// Hình chữ nhật của bàn: giữa và nửa cạnh, mét.
uniform vec2 middle;
uniform vec2 half_size;
// Cách bàn: bắt đầu có mây, dày nhất, bắt đầu tan, hết hẳn.
uniform vec4 reach;
// Mét mỗi giây.
uniform vec2 drift;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float away = length(max(abs(at.xz - middle) - half_size, 0.0));
	float band = smoothstep(reach.x, reach.y, away) * (1.0 - smoothstep(reach.z, reach.w, away));
	// Mỗi tầng lấy một chỗ khác của ảnh nhiễu.
	vec2 spot = at.xz + drift * TIME + at.y * 37.0;
	float puffs = texture(detail, spot * vec2(0.0008, 0.0013)).r * 0.75 + texture(detail, spot * vec2(0.003, 0.0045)).r * 0.25;
	ALBEDO = tone;
	ALPHA = density * band * smoothstep(0.4, 0.85, puffs);
}
