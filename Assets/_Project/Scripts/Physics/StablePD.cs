using UnityEngine;

namespace Kinetika.PhysicsCore
{
    /// <summary>
    /// "Stable" PD controller (implicit damping) that stays stable at the 72-90 Hz physics rate with high gains.
    /// Gains are expressed as frequency (Hz) and damping ratio (1 = critical).
    /// </summary>
    public static class StablePD
    {
        public static void GetGains(float frequency, float damping, float dt, out float ksg, out float kdg)
        {
            float kp = 6f * frequency * (6f * frequency) * 0.25f;
            float kd = 4.5f * frequency * damping;
            float g = 1f / (1f + kd * dt + kp * dt * dt);
            ksg = kp * g;
            kdg = (kd + kp * dt) * g;
        }

        /// <summary>Acceleration that drives the error toward zero.</summary>
        public static Vector3 Acceleration(Vector3 error, Vector3 velocityError, float frequency, float damping, float dt)
        {
            GetGains(frequency, damping, dt, out float ksg, out float kdg);
            return error * ksg + velocityError * kdg;
        }

        /// <summary>Shortest rotation from current to target as an axis * angle vector (radians).</summary>
        public static Vector3 RotationError(Quaternion current, Quaternion target)
        {
            Quaternion q = target * Quaternion.Inverse(current);
            if (q.w < 0f)
            {
                q.x = -q.x;
                q.y = -q.y;
                q.z = -q.z;
                q.w = -q.w;
            }
            q.ToAngleAxis(out float degrees, out Vector3 axis);
            if (degrees < 1e-4f || float.IsNaN(axis.x) || float.IsInfinity(axis.x))
            {
                return Vector3.zero;
            }
            if (degrees > 180f)
            {
                degrees -= 360f;
            }
            return axis.normalized * (degrees * Mathf.Deg2Rad);
        }

        public static Vector3 AngularVelocityFromDelta(Quaternion from, Quaternion to, float dt)
        {
            return dt > 0f ? RotationError(from, to) / dt : Vector3.zero;
        }

        /// <summary>Converts an angular acceleration into a torque using the body's world inertia tensor.</summary>
        public static Vector3 ApplyInertia(Rigidbody body, Vector3 angularAcceleration)
        {
            Quaternion inertiaRotation = body.rotation * body.inertiaTensorRotation;
            Vector3 local = Quaternion.Inverse(inertiaRotation) * angularAcceleration;
            return inertiaRotation * Vector3.Scale(body.inertiaTensor, local);
        }
    }
}
