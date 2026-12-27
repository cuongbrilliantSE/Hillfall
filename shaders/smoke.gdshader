shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;
// Mỗi hạt là một tấm vuông luôn quay về camera, tô như quả cầu mờ. Màu các hạt gần như nhau
// nên thứ tự vẽ, kể cả của hai đám chồng nhau, không lộ ra.

uniform vec3 light : source_color;
uniform vec3 dark : source_color;
uniform float density;
// Hạt cao nhất ngả theo gió bao nhiêu mét.
uniform vec3 lean;

// Tấm vuông đặt ở mặt trước quả cầu, tính theo bề ngang hạt, để che cả vật nằm trong hạt.
const float FRONT = 0.45;
// Khói mờ dần trong mấy mét sát đất, không để lộ đường cắt với mặt đất.
const float GROUND_FADE = 1.5;

varying float layer;
varying float above_ground;

void vertex() {
	// INSTANCE_CUSTOM: pha chuyển động, tầng (0 thấp, 1 cao), độ cao đất dưới hạt.
	float phase = INSTANCE_CUSTOM.x * TAU;
	layer = INSTANCE_CUSTOM.y;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 centre = MODEL_MATRIX[3].xyz;
	centre += lean * layer * (0.8 + 0.2 * sin(TIME * 0.6 + phase));
	centre += vec3(sin(TIME * 0.35 + phase), 0.5 * sin(TIME * 0.5 + phase * 2.0), cos(TIME * 0.3 + phase)) * 0.6;
	vec3 to_camera = CAMERA_POSITION_WORLD - centre;
	float distance = length(to_camera);
	float forward = min(size * FRONT, distance * 0.5);
	// Kéo lại gần thì thu nhỏ để bề ngang trên màn hình không đổi.
	size *= 1.0 - forward / distance;
	vec3 at = centre + to_camera / distance * forward
		+ (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size;
	above_ground = at.y - INSTANCE_CUSTOM.z;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	ALBEDO = mix(dark, light, clamp(0.35 + layer * 0.4 - p.y * 0.35, 0.0, 1.0));
	ALPHA = density * (1.0 - smoothstep(0.4, 1.0, length(p))) * smoothstep(0.0, GROUND_FADE, above_ground);
}
