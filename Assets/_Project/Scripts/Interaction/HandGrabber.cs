using System.Collections;
using UnityEngine;

namespace Kinetika.Interaction
{
    /// <summary>
    /// Grabs the nearest <see cref="Grabbable"/> around the palm when the grip is squeezed, attaching it with a
    /// locked ConfigurableJoint so the object keeps its mass. Releases (and throws) when the grip opens.
    /// </summary>
    [RequireComponent(typeof(PhysicsHand))]
    public sealed class HandGrabber : MonoBehaviour
    {
        [Tooltip("Grab origin; forward = along the fingers, up = back of the hand.")]
        [SerializeField] Transform palm;
        [SerializeField] float grabRadius = 0.07f;
        [SerializeField] LayerMask grabMask = ~0;
        [SerializeField, Range(0f, 1f)] float gripPress = 0.6f;
        [SerializeField, Range(0f, 1f)] float gripRelease = 0.4f;
        [Tooltip("A grab point closer than this snaps the object into the palm.")]
        [SerializeField] float snapDistance = 0.1f;
        [Tooltip("Hand-object collisions stay disabled after release until they separate, at most this long.")]
        [SerializeField] float collisionRestoreTimeout = 0.5f;

        readonly Collider[] overlap = new Collider[16];
        PhysicsHand hand;
        ConfigurableJoint joint;
        Grabbable held;
        bool gripDown;

        public PhysicsHand Hand => hand;
        public Transform Palm => palm;
        public Grabbable Held => held;

        public void Configure(Transform palmTransform)
        {
            palm = palmTransform;
        }

        void Awake()
        {
            hand = GetComponent<PhysicsHand>();
            if (palm == null)
            {
                palm = transform;
            }
            hand.Teleporting += OnHandTeleporting;
        }

        void OnDestroy()
        {
            if (hand != null)
            {
                hand.Teleporting -= OnHandTeleporting;
            }
        }

        void OnDisable()
        {
            Release(false);
            gripDown = false;
        }

        void Update()
        {
            float grip = hand.Input.Grip;
            if (!gripDown && grip >= gripPress)
            {
                gripDown = true;
                TryGrab();
            }
            else if (gripDown && grip <= gripRelease)
            {
                gripDown = false;
                Release(true);
            }
        }

        public bool TryGrab()
        {
            if (held != null)
            {
                return false;
            }

            Vector3 origin = palm.position;
            int count = UnityEngine.Physics.OverlapSphereNonAlloc(origin, grabRadius, overlap, grabMask, QueryTriggerInteraction.Ignore);
            Grabbable best = null;
            float bestDistance = float.MaxValue;
            for (int i = 0; i < count; i++)
            {
                Collider candidate = overlap[i];
                Rigidbody rb = candidate != null ? candidate.attachedRigidbody : null;
                if (rb == null || rb == hand.Body)
                {
                    continue;
                }
                Grabbable grabbable = rb.GetComponent<Grabbable>();
                if (grabbable == null || !grabbable.isActiveAndEnabled)
                {
                    continue;
                }
                float d = Vector3.Distance(origin, candidate.ClosestPoint(origin));
                if (d < bestDistance)
                {
                    bestDistance = d;
                    best = grabbable;
                }
            }

            if (best == null)
            {
                return false;
            }
            Attach(best);
            return true;
        }

        public void Release(bool applyThrow)
        {
            if (held == null)
            {
                return;
            }
            Grabbable released = held;
            held = null;

            if (joint != null)
            {
                // Destroy() is deferred to the end of the frame: free the joint first so it stops acting now.
                joint.xMotion = joint.yMotion = joint.zMotion = ConfigurableJointMotion.Free;
                joint.angularXMotion = joint.angularYMotion = joint.angularZMotion = ConfigurableJointMotion.Free;
                Destroy(joint);
                joint = null;
            }

            hand.SetHeldLoad(0f, 0f);
            released.NotifyReleased(this, applyThrow);
            if (isActiveAndEnabled)
            {
                StartCoroutine(RestoreCollisionsWhenSeparated(released));
            }
            else
            {
                SetCollisionsIgnored(released, false);
            }
        }

        void Attach(Grabbable target)
        {
            Rigidbody rb = target.Body;

            GrabPoint point = target.FindGrabPoint(palm.position, snapDistance);
            if (point != null && !target.IsHeld)
            {
                AlignToPalm(rb, point.transform);
            }

            joint = hand.Body.gameObject.AddComponent<ConfigurableJoint>();
            joint.autoConfigureConnectedAnchor = true;
            joint.anchor = hand.Body.transform.InverseTransformPoint(palm.position);
            joint.connectedBody = rb;
            joint.xMotion = joint.yMotion = joint.zMotion = ConfigurableJointMotion.Locked;
            joint.angularXMotion = joint.angularYMotion = joint.angularZMotion = ConfigurableJointMotion.Locked;
            joint.enableCollision = false;
            joint.breakForce = float.PositiveInfinity;
            joint.breakTorque = float.PositiveInfinity;

            held = target;
            SetCollisionsIgnored(target, true);
            target.NotifyGrabbed(this);
            hand.Input.Haptic(0.3f, 0.05f);
        }

        void AlignToPalm(Rigidbody rb, Transform point)
        {
            Transform objectTransform = rb.transform;
            Quaternion inverseObjectRotation = Quaternion.Inverse(objectTransform.rotation);
            Vector3 localPosition = inverseObjectRotation * (point.position - objectTransform.position);
            Quaternion localRotation = inverseObjectRotation * point.rotation;

            Quaternion newRotation = palm.rotation * Quaternion.Inverse(localRotation);
            Vector3 newPosition = palm.position - newRotation * localPosition;

            objectTransform.SetPositionAndRotation(newPosition, newRotation);
            rb.position = newPosition;
            rb.rotation = newRotation;
            UnityEngine.Physics.SyncTransforms();
        }

        void SetCollisionsIgnored(Grabbable target, bool ignore)
        {
            Collider[] handColliders = hand.Colliders;
            Collider[] objectColliders = target.Colliders;
            if (handColliders == null || objectColliders == null)
            {
                return;
            }
            foreach (Collider h in handColliders)
            {
                foreach (Collider o in objectColliders)
                {
                    if (h != null && o != null)
                    {
                        UnityEngine.Physics.IgnoreCollision(h, o, ignore);
                    }
                }
            }
        }

        IEnumerator RestoreCollisionsWhenSeparated(Grabbable target)
        {
            float elapsed = 0f;
            while (elapsed < collisionRestoreTimeout && target != null && Overlaps(target))
            {
                elapsed += Time.deltaTime;
                yield return null;
            }
            if (target != null && held != target)
            {
                SetCollisionsIgnored(target, false);
            }
        }

        bool Overlaps(Grabbable target)
        {
            foreach (Collider h in hand.Colliders)
            {
                foreach (Collider o in target.Colliders)
                {
                    if (h != null && o != null && h.bounds.Intersects(o.bounds))
                    {
                        return true;
                    }
                }
            }
            return false;
        }

        void OnHandTeleporting(PhysicsHand _)
        {
            Release(false);
        }
    }
}
