using UnityEngine;
using UnityEngine.XR;

namespace Kinetika.Core
{
    public enum Hand
    {
        Left,
        Right
    }

    /// <summary>
    /// Thin wrapper over the built-in XR InputDevices API (works with the OpenXR plugin and Touch Plus
    /// controllers) so gameplay code needs no package references. One cached instance per hand.
    /// </summary>
    public sealed class XRControllerInput
    {
        static XRControllerInput left;
        static XRControllerInput right;

        readonly XRNode node;
        InputDevice device;

        XRControllerInput(Hand hand)
        {
            Hand = hand;
            node = hand == Hand.Left ? XRNode.LeftHand : XRNode.RightHand;
        }

        public static XRControllerInput For(Hand hand)
        {
            if (hand == Hand.Left)
            {
                return left ??= new XRControllerInput(Hand.Left);
            }
            return right ??= new XRControllerInput(Hand.Right);
        }

        public Hand Hand { get; }

        public bool IsValid => Refresh();

        public float Grip => ReadFloat(CommonUsages.grip);
        public float Trigger => ReadFloat(CommonUsages.trigger);
        public bool PrimaryButton => ReadBool(CommonUsages.primaryButton);
        public bool SecondaryButton => ReadBool(CommonUsages.secondaryButton);
        public bool MenuButton => ReadBool(CommonUsages.menuButton);
        public bool ThumbstickClick => ReadBool(CommonUsages.primary2DAxisClick);

        public Vector2 Thumbstick
        {
            get
            {
                if (Refresh() && device.TryGetFeatureValue(CommonUsages.primary2DAxis, out Vector2 value))
                {
                    return value;
                }
                return Vector2.zero;
            }
        }

        /// <summary>Grip pose of the controller in tracking space.</summary>
        public bool TryGetPose(out Vector3 position, out Quaternion rotation)
        {
            position = Vector3.zero;
            rotation = Quaternion.identity;
            if (!Refresh())
            {
                return false;
            }
            bool hasPosition = device.TryGetFeatureValue(CommonUsages.devicePosition, out position);
            bool hasRotation = device.TryGetFeatureValue(CommonUsages.deviceRotation, out rotation);
            return hasPosition && hasRotation;
        }

        public void Haptic(float amplitude, float duration)
        {
            if (!Refresh())
            {
                return;
            }
            if (device.TryGetHapticCapabilities(out HapticCapabilities caps) && caps.supportsImpulse)
            {
                device.SendHapticImpulse(0u, Mathf.Clamp01(amplitude), Mathf.Max(0f, duration));
            }
        }

        bool Refresh()
        {
            if (!device.isValid)
            {
                device = InputDevices.GetDeviceAtXRNode(node);
            }
            return device.isValid;
        }

        float ReadFloat(InputFeatureUsage<float> usage)
        {
            return Refresh() && device.TryGetFeatureValue(usage, out float value) ? value : 0f;
        }

        bool ReadBool(InputFeatureUsage<bool> usage)
        {
            return Refresh() && device.TryGetFeatureValue(usage, out bool value) && value;
        }
    }
}
