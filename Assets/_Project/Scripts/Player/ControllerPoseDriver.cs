using Kinetika.Core;
using UnityEngine;

namespace Kinetika.Player
{
    /// <summary>
    /// Applies a controller grip pose to this transform (local to the tracking space). The transform is the
    /// target a <see cref="Kinetika.Interaction.PhysicsHand"/> follows; it never carries colliders itself.
    /// </summary>
    public sealed class ControllerPoseDriver : MonoBehaviour
    {
        [SerializeField] Hand hand;
        [SerializeField] Vector3 positionOffset;
        [SerializeField] Vector3 rotationOffsetEuler;

        public Hand Hand => hand;

        public void Configure(Hand handSide)
        {
            hand = handSide;
        }

        void OnEnable()
        {
            Application.onBeforeRender += Apply;
        }

        void OnDisable()
        {
            Application.onBeforeRender -= Apply;
        }

        void Update()
        {
            Apply();
        }

        void FixedUpdate()
        {
            Apply();
        }

        void Apply()
        {
            if (XRControllerInput.For(hand).TryGetPose(out Vector3 position, out Quaternion rotation))
            {
                transform.localPosition = position + rotation * positionOffset;
                transform.localRotation = rotation * Quaternion.Euler(rotationOffsetEuler);
            }
        }
    }
}
