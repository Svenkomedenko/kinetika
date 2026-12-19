using System;
using Kinetika.Core;
using Kinetika.PhysicsCore;
using UnityEngine;

namespace Kinetika.Interaction
{
    /// <summary>
    /// Physical hand: a Rigidbody driven toward the controller pose by a force-limited PD controller.
    /// It collides with the world (cannot pass through walls) and, because force and torque are capped,
    /// heavy held objects lag behind and need a second hand.
    /// </summary>
    [RequireComponent(typeof(Rigidbody))]
    public sealed class PhysicsHand : MonoBehaviour
    {
        [SerializeField] Hand hand;
        [Tooltip("Controller pose target (child of the tracking space).")]
        [SerializeField] Transform target;

        [Header("Tracking")]
        [SerializeField] float positionFrequency = 15f;
        [SerializeField] float positionDamping = 1f;
        [SerializeField] float rotationFrequency = 20f;
        [SerializeField] float rotationDamping = 1f;
        [Tooltip("Maximum force in newtons. One hand can hold roughly maxForce / 9.81 kg against gravity.")]
        [SerializeField] float maxForce = 450f;
        [SerializeField] float maxTorque = 30f;

        [Header("Recovery")]
        [Tooltip("If the hand stays further than this from the controller for resetDelay seconds it is teleported back.")]
        [SerializeField] float resetDistance = 0.6f;
        [SerializeField] float resetDelay = 0.5f;

        [Header("Haptics")]
        [SerializeField] float hapticMinSpeed = 0.3f;
        [SerializeField] float hapticMaxSpeed = 3f;

        Rigidbody body;
        Collider[] colliders;
        Vector3 previousTargetPosition;
        Quaternion previousTargetRotation;
        bool hasPreviousTarget;
        float farTimer;
        float heldMass;
        float heldInertia;

        /// <summary>Raised just before the hand is teleported back to the controller.</summary>
        public event Action<PhysicsHand> Teleporting;

        public Hand Hand => hand;
        public Rigidbody Body => body;
        public Collider[] Colliders => colliders;
        public XRControllerInput Input => XRControllerInput.For(hand);

        public Transform Target
        {
            get => target;
            set
            {
                target = value;
                hasPreviousTarget = false;
            }
        }

        public void Configure(Hand handSide, Transform poseTarget)
        {
            hand = handSide;
            Target = poseTarget;
        }

        /// <summary>Share of a held object's mass and inertia this hand carries (set by the grab system).</summary>
        public void SetHeldLoad(float mass, float inertia)
        {
            heldMass = Mathf.Max(0f, mass);
            heldInertia = Mathf.Max(0f, inertia);
        }

        void Awake()
        {
            body = GetComponent<Rigidbody>();
            body.useGravity = false;
            body.interpolation = RigidbodyInterpolation.Interpolate;
            body.collisionDetectionMode = CollisionDetectionMode.ContinuousSpeculative;
            body.maxAngularVelocity = 50f;
            body.solverIterations = 20;
            body.solverVelocityIterations = 8;
            colliders = GetComponentsInChildren<Collider>();
        }

        void OnEnable()
        {
            if (target != null && body != null)
            {
                TeleportToTarget();
            }
        }

        void FixedUpdate()
        {
            if (target == null)
            {
                return;
            }

            float dt = Time.fixedDeltaTime;
            Vector3 targetPosition = target.position;
            Quaternion targetRotation = target.rotation;

            Vector3 targetVelocity = Vector3.zero;
            Vector3 targetAngularVelocity = Vector3.zero;
            if (hasPreviousTarget)
            {
                targetVelocity = (targetPosition - previousTargetPosition) / dt;
                targetAngularVelocity = StablePD.AngularVelocityFromDelta(previousTargetRotation, targetRotation, dt);
            }
            previousTargetPosition = targetPosition;
            previousTargetRotation = targetRotation;
            hasPreviousTarget = true;

            float distance = Vector3.Distance(body.position, targetPosition);
            farTimer = distance > resetDistance ? farTimer + dt : 0f;
            if (farTimer > resetDelay)
            {
                TeleportToTarget();
                return;
            }

            // Linear: PD acceleration scaled by the carried mass, plus gravity compensation for the held share.
            Vector3 acceleration = StablePD.Acceleration(
                targetPosition - body.position,
                targetVelocity - body.linearVelocity,
                positionFrequency, positionDamping, dt);
            Vector3 force = acceleration * (body.mass + heldMass) - UnityEngine.Physics.gravity * heldMass;
            body.AddForce(Vector3.ClampMagnitude(force, maxForce), ForceMode.Force);

            // Angular: PD angular acceleration through the hand inertia plus the held object's share.
            Vector3 angularAcceleration = StablePD.Acceleration(
                StablePD.RotationError(body.rotation, targetRotation),
                targetAngularVelocity - body.angularVelocity,
                rotationFrequency, rotationDamping, dt);
            Vector3 torque = StablePD.ApplyInertia(body, angularAcceleration) + angularAcceleration * heldInertia;
            body.AddTorque(Vector3.ClampMagnitude(torque, maxTorque), ForceMode.Force);
        }

        public void TeleportToTarget()
        {
            if (target == null)
            {
                return;
            }
            farTimer = 0f;
            Teleporting?.Invoke(this);
            body.position = target.position;
            body.rotation = target.rotation;
            transform.SetPositionAndRotation(target.position, target.rotation);
            body.linearVelocity = Vector3.zero;
            body.angularVelocity = Vector3.zero;
            hasPreviousTarget = false;
        }

        void OnCollisionEnter(Collision collision)
        {
            float speed = collision.relativeVelocity.magnitude;
            if (speed < hapticMinSpeed)
            {
                return;
            }
            float t = Mathf.InverseLerp(hapticMinSpeed, hapticMaxSpeed, speed);
            Input.Haptic(Mathf.Lerp(0.1f, 1f, t), 0.04f);
        }
    }
}
