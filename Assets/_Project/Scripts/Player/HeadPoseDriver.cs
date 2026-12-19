using UnityEngine;
using UnityEngine.XR;

namespace Kinetika.Player
{
    /// <summary>Applies the HMD centre-eye pose to this transform (local to the tracking space).</summary>
    public sealed class HeadPoseDriver : MonoBehaviour
    {
        InputDevice device;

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

        void Apply()
        {
            if (!device.isValid)
            {
                device = InputDevices.GetDeviceAtXRNode(XRNode.Head);
                if (!device.isValid)
                {
                    return;
                }
            }
            if (device.TryGetFeatureValue(CommonUsages.centerEyePosition, out Vector3 position))
            {
                transform.localPosition = position;
            }
            if (device.TryGetFeatureValue(CommonUsages.centerEyeRotation, out Quaternion rotation))
            {
                transform.localRotation = rotation;
            }
        }
    }
}
