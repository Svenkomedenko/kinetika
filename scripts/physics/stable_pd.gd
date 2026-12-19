class_name StablePD
extends RefCounted
## "Stable" PD controller with implicit damping. It stays stable at a 72-120 Hz
## physics rate with high gains. Gains are given as a frequency (Hz) and a damping
## ratio (1 = critical damping).


## Returns Vector2(ksg, kdg): stiffness and damping gains already divided by the
## implicit-integration factor.
static func gains(frequency: float, damping: float, dt: float) -> Vector2:
	var kp := (6.0 * frequency) * (6.0 * frequency) * 0.25
	var kd := 4.5 * frequency * damping
	var g := 1.0 / (1.0 + kd * dt + kp * dt * dt)
	return Vector2(kp * g, (kd + kp * dt) * g)


## Acceleration that drives the error toward zero.
static func acceleration(error: Vector3, velocity_error: Vector3, frequency: float, damping: float, dt: float) -> Vector3:
	var k := gains(frequency, damping, dt)
	return error * k.x + velocity_error * k.y


## Shortest rotation from current to target as an axis * angle vector (radians).
static func rotation_error(current: Basis, target: Basis) -> Vector3:
	var q := Quaternion(target.orthonormalized()) * Quaternion(current.orthonormalized()).inverse()
	q = q.normalized()
	if q.w < 0.0:
		q = -q
	var angle := q.get_angle()
	if angle < 1e-5:
		return Vector3.ZERO
	var axis := q.get_axis()
	if not axis.is_finite() or axis.length_squared() < 1e-12:
		return Vector3.ZERO
	return axis.normalized() * angle


static func angular_velocity_from_delta(from: Basis, to: Basis, dt: float) -> Vector3:
	return rotation_error(from, to) / dt if dt > 0.0 else Vector3.ZERO


## Converts an angular acceleration into a torque using the body's world inertia tensor.
static func torque_for(state: PhysicsDirectBodyState3D, angular_acceleration: Vector3) -> Vector3:
	var inverse_tensor := state.inverse_inertia_tensor
	if absf(inverse_tensor.determinant()) < 1e-12:
		return Vector3.ZERO
	return inverse_tensor.inverse() * angular_acceleration
