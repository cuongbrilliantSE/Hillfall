shader_type spatial;
render_mode cull_disabled, specular_disabled, skip_vertex_transform;
// Tầng cây thấp: ảnh lá cắt mép, tự đọc độ cao đất và mất dưới hố, đường mòn, sân làng như bụi cỏ.

#include "res://shaders/ground.gdshaderinc"

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
// Xa hơn mức này (mét) thì hết; cây thấp dần từ 0,7 lần mức này.
uniform float reach;
// Dưới tán rừng kín thì còn mấy phần cỡ.
uniform float in_shade = 1.0;

varying vec3 tint;

void vertex() {
	vec2 at = MODEL_MATRIX[3].xz;
	vec3 under = ground_under(at);
	float wide = textureLod(detail, at * WIDE, 0.0).r - 0.5;
	float middle = textureLod(detail, at * MIDDLE, 0.0).r - 0.5;
	vec2 woods = forest_at(at);
	vec3 root = vec3(at.x, under.x, at.y);
	float size = growth(at, under.yz, wide, middle) * mix(1.0, in_shade, woods.r) * (1.0 - woods.g);
	size *= 1.0 - smoothstep(reach * 0.7, reach, distance(root, CAMERA_POSITION_WORLD));

	vec3 leaf = mat3(MODEL_MATRIX) * VERTEX * size;
	// Nằm theo dốc, và cắm xuống đất một chút.
	leaf.y += dot(under.yz, leaf.xz) - 0.04 - 0.09 * size * length(MODEL_MATRIX[1].xyz);
	leaf.xz += vec2(sin(TIME * 1.3 + at.x * 0.4), cos(TIME * 1.1 + at.y * 0.4)) * COLOR.a * 0.05 * size;
	VERTEX = (VIEW_MATRIX * vec4(root + leaf, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mat3(MODEL_MATRIX) * NORMAL) + vec3(-under.y, 0.6, -under.z), 0.0)).xyz);
	float own = fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
	tint = COLOR.rgb * mix(0.72, 1.12, own) * mix(1.0, 0.62, woods.r) * mix(vec3(1.0), vec3(1.16, 1.0, 0.78), clamp(0.5 + wide * 1.4, 0.0, 1.0));
}

void fragment() {
	vec4 leaf = texture(sheet, UV);
	if (leaf.a < 0.5) {
		discard;
	}
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = leaf.rgb * tint;
	ROUGHNESS = 1.0;
}
