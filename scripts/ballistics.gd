class_name Ballistics
## Từ thông số bắn và gió tính ra đường bay. Không biết gì về hình ảnh.


## Hệ số k trong a = g - k·|v - gió|·(v - gió), với đạn hình cầu.
static func drag_k(mass: float, density: float, cd: float, air: float) -> float:
	var radius := pow(3.0 * mass / (4.0 * PI * density), 1.0 / 3.0)
	return 0.5 * air * cd * PI * radius * radius / mass


static func launch_speed(counterweight: float, mass: float, c: Tuning) -> float:
	var energy := c.arm_efficiency * counterweight * c.gravity * c.counterweight_drop
	return sqrt(2.0 * energy / (mass + c.arm_inertia_mass))


## Hướng 0° là +x, số dương lệch về +z (bên phải người bắn).
static func direction(elevation_deg: float, yaw_deg: float) -> Vector3:
	var e := deg_to_rad(elevation_deg)
	var y := deg_to_rad(yaw_deg)
	return Vector3(cos(e) * cos(y), sin(e), cos(e) * sin(y))


static func fly(origin: Vector3, velocity: Vector3, wind: Vector3, k: float,
		height_at: Callable, bounds: Rect2, c: Tuning, boxes: Array[HitBox] = []) -> FlightResult:
	var result := FlightResult.new()
	var dt := c.time_step
	var pos := origin
	var vel := velocity
	var clearance: float = pos.y - height_at.call(pos.x, pos.z)
	var steps := int(c.max_flight_time / dt)
	result.points.append(pos)
	for i in steps:
		# RK4
		var a1 := _acceleration(vel, wind, k, c.gravity)
		var v2 := vel + a1 * (dt * 0.5)
		var a2 := _acceleration(v2, wind, k, c.gravity)
		var v3 := vel + a2 * (dt * 0.5)
		var a3 := _acceleration(v3, wind, k, c.gravity)
		var v4 := vel + a3 * dt
		var a4 := _acceleration(v4, wind, k, c.gravity)
		var next := pos + (vel + 2.0 * v2 + 2.0 * v3 + v4) * (dt / 6.0)
		vel += (a1 + 2.0 * a2 + 2.0 * a3 + a4) * (dt / 6.0)
		result.velocities.append(vel)
		result.beyond = next

		# Hộp gặp trước tiên trong bước này; 2 là không trúng hộp nào.
		var hit_part := 2.0
		var hit_index := -1
		for j in boxes.size():
			var at := boxes[j].first_hit(pos, next)
			if at >= 0.0 and at < hit_part:
				hit_part = at
				hit_index = j
		var next_clearance: float = next.y - height_at.call(next.x, next.z)
		if next_clearance <= 0.0:
			var part := clampf(clearance / (clearance - next_clearance), 0.0, 1.0) if clearance > 0.0 else 0.0
			if part <= hit_part:
				return _finish(result, FlightResult.Outcome.GROUND, pos.lerp(next, part), vel, (i + part) * dt)
		if hit_index >= 0:
			result.hit_index = hit_index
			return _finish(result, FlightResult.Outcome.MACHINE, pos.lerp(next, hit_part), vel,
				(i + hit_part) * dt)
		if not bounds.has_point(Vector2(next.x, next.z)):
			return _finish(result, FlightResult.Outcome.OUT_OF_MAP, next, vel, (i + 1) * dt)
		pos = next
		clearance = next_clearance
		result.points.append(pos)
	return _finish(result, FlightResult.Outcome.TIMEOUT, pos, vel, steps * dt)


## Bước thứ `i` của `flight` có chạm `box` không. Có thì trả đường bay dừng ở đó, không thì null.
static func strike(flight: FlightResult, i: int, box: HitBox, index: int, c: Tuning) -> FlightResult:
	var last := flight.points.size() - 2
	var from := flight.points[i]
	var to := flight.beyond if i == last else flight.points[i + 1]
	var at := box.first_hit(from, to)
	if at < 0.0 or (i == last and at >= flight.time / c.time_step - i):
		return null
	var result := FlightResult.new()
	result.points = flight.points.slice(0, i + 1)
	result.velocities = flight.velocities.slice(0, i + 1)
	result.beyond = to
	result.hit_index = index
	return _finish(result, FlightResult.Outcome.MACHINE, from.lerp(to, at), flight.velocities[i], (i + at) * c.time_step)


static func _acceleration(vel: Vector3, wind: Vector3, k: float, gravity: float) -> Vector3:
	var relative := vel - wind
	return Vector3(0.0, -gravity, 0.0) - relative * (k * relative.length())


static func _finish(result: FlightResult, outcome: FlightResult.Outcome, pos: Vector3,
		vel: Vector3, time: float) -> FlightResult:
	result.outcome = outcome
	result.points.append(pos)
	result.end_position = pos
	result.end_velocity = vel
	result.time = time
	return result
