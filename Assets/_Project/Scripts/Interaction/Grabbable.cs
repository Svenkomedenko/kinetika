using System;
using System.Collections.Generic;
using Kinetika.Core;
using UnityEngine;

namespace Kinetika.Interaction
{
    /// <summary>
    /// A physical object the player can grab with one or both hands. Keeps its real mass (heavy objects lag),
    /// records its velocity while held and applies the averaged velocity on release for consistent throws.
    /// </summary>
    [RequireComponent(typeof(Rigidbody))]
    public class Grabbable : MonoBehaviour
    {
        [Tooltip("Hint for UI and AI: the object is too heavy to handle comfortably with one hand.")]
        [SerializeField] bool twoHanded;
        [SerializeField] float throwVelocityScale = 1f;
        [SerializeField] float maxThrowSpeed = 25f;
        [SerializeField, Range(2, 20)] int velocitySamples = 6;

        readonly List<HandGrabber> holders = new List<HandGrabber>();
        Rigidbody body;
        Collider[] colliders;
        GrabPoint[] grabPoints;
        Vector3[] linearHistory;
        Vector3[] angularHistory;
        int historyCount;
        int historyIndex;
        int heldLayer = -1;
        GameObject[] layerObjects;
        int[] originalLayers;

        public event Action<Grabbable, HandGrabber> Grabbed;
        public event Action<Grabbable, HandGrabber> Released;

        public Rigidbody Body => body;
        public Collider[] Colliders => colliders;
        public bool IsHeld => holders.Count > 0;
        public IReadOnlyList<HandGrabber> Holders => holders;

        public bool TwoHanded
        {
            get => twoHanded;
            set => twoHanded = value;
        }

        protected virtual void Awake()
        {
            body = GetComponent<Rigidbody>();
            colliders = GetComponentsInChildren<Collider>();
            grabPoints = GetComponentsInChildren<GrabPoint>();
            linearHistory = new Vector3[velocitySamples];
            angularHistory = new Vector3[velocitySamples];
            heldLayer = LayerMask.NameToLayer(KinetikaLayers.Held);
        }

        /// <summary>Nearest grab point within maxDistance of the given position, or null.</summary>
        public GrabPoint FindGrabPoint(Vector3 position, float maxDistance)
        {
            GrabPoint best = null;
            float bestDistance = maxDistance;
            foreach (GrabPoint point in grabPoints)
            {
                if (point == null || !point.isActiveAndEnabled)
                {
                    continue;
                }
                float d = Vector3.Distance(position, point.transform.position);
                if (d <= bestDistance)
                {
                    bestDistance = d;
                    best = point;
                }
            }
            return best;
        }

        internal void NotifyGrabbed(HandGrabber grabber)
        {
            if (holders.Contains(grabber))
            {
                return;
            }
            bool first = holders.Count == 0;
            holders.Add(grabber);
            if (first)
            {
                historyCount = 0;
                historyIndex = 0;
                body.interpolation = RigidbodyInterpolation.Interpolate;
                body.collisionDetectionMode = CollisionDetectionMode.ContinuousSpeculative;
                SetHeldLayer(true);
            }
            RecalculateLoads();
            Grabbed?.Invoke(this, grabber);
        }

        internal void NotifyReleased(HandGrabber grabber, bool applyThrow)
        {
            if (!holders.Remove(grabber))
            {
                return;
            }
            RecalculateLoads();
            if (holders.Count == 0)
            {
                SetHeldLayer(false);
                if (applyThrow && historyCount > 0)
                {
                    body.linearVelocity = Vector3.ClampMagnitude(Average(linearHistory) * throwVelocityScale, maxThrowSpeed);
                    body.angularVelocity = Average(angularHistory);
                }
            }
            Released?.Invoke(this, grabber);
        }

        void RecalculateLoads()
        {
            int count = holders.Count;
            if (count == 0)
            {
                return;
            }
            Vector3 tensor = body.inertiaTensor;
            float ownInertia = Mathf.Max(tensor.x, Mathf.Max(tensor.y, tensor.z));
            foreach (HandGrabber holder in holders)
            {
                float d = Vector3.Distance(holder.Palm.position, body.worldCenterOfMass);
                float inertia = ownInertia + body.mass * d * d;
                holder.Hand.SetHeldLoad(body.mass / count, inertia / count);
            }
        }

        void FixedUpdate()
        {
            if (holders.Count == 0)
            {
                return;
            }
            linearHistory[historyIndex] = body.linearVelocity;
            angularHistory[historyIndex] = body.angularVelocity;
            historyIndex = (historyIndex + 1) % linearHistory.Length;
            historyCount = Mathf.Min(historyCount + 1, linearHistory.Length);
        }

        Vector3 Average(Vector3[] samples)
        {
            Vector3 sum = Vector3.zero;
            for (int i = 0; i < historyCount; i++)
            {
                sum += samples[i];
            }
            return sum / historyCount;
        }

        void OnCollisionEnter(Collision collision)
        {
            if (holders.Count == 0)
            {
                return;
            }
            float impulse = collision.impulse.magnitude;
            if (impulse < 0.05f)
            {
                return;
            }
            float t = Mathf.Clamp01(impulse / (body.mass * 2f + 0.5f));
            foreach (HandGrabber holder in holders)
            {
                holder.Hand.Input.Haptic(Mathf.Lerp(0.1f, 1f, t), 0.03f);
            }
        }

        void SetHeldLayer(bool held)
        {
            if (heldLayer < 0)
            {
                return;
            }
            if (held)
            {
                Transform[] all = GetComponentsInChildren<Transform>();
                layerObjects = new GameObject[all.Length];
                originalLayers = new int[all.Length];
                for (int i = 0; i < all.Length; i++)
                {
                    layerObjects[i] = all[i].gameObject;
                    originalLayers[i] = all[i].gameObject.layer;
                    all[i].gameObject.layer = heldLayer;
                }
            }
            else if (layerObjects != null)
            {
                for (int i = 0; i < layerObjects.Length; i++)
                {
                    if (layerObjects[i] != null)
                    {
                        layerObjects[i].layer = originalLayers[i];
                    }
                }
                layerObjects = null;
                originalLayers = null;
            }
        }
    }
}
