using System.Collections;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.XR;

namespace Kinetika.Core
{
    /// <summary>
    /// Global start-up: physics settings, collision matrix, display refresh rate, fixed timestep
    /// matched to the refresh rate, foveated rendering and floor-level tracking origin.
    /// </summary>
    [DefaultExecutionOrder(-1000)]
    public sealed class KinetikaBootstrap : MonoBehaviour
    {
        public const string RefreshRatePrefKey = "kinetika.refreshRate";

        [Tooltip("Requested display refresh rate (72 default, 90 optional). Overridden by PlayerPrefs '" + RefreshRatePrefKey + "'.")]
        [SerializeField] float defaultRefreshRate = 72f;

        [Tooltip("Fixed foveated rendering level, 0 = off, 1 = maximum.")]
        [SerializeField, Range(0f, 1f)] float foveationLevel = 1f;

        [SerializeField] int solverIterations = 8;
        [SerializeField] int solverVelocityIterations = 2;
        [SerializeField] float maxAngularSpeed = 50f;
        [SerializeField] float xrStartTimeout = 5f;

        static readonly List<XRDisplaySubsystem> Displays = new List<XRDisplaySubsystem>();
        static readonly List<XRInputSubsystem> Inputs = new List<XRInputSubsystem>();

        public static float CurrentRefreshRate { get; private set; } = 72f;

        void Awake()
        {
            UnityEngine.Physics.defaultSolverIterations = solverIterations;
            UnityEngine.Physics.defaultSolverVelocityIterations = solverVelocityIterations;
            UnityEngine.Physics.defaultMaxAngularSpeed = maxAngularSpeed;
            KinetikaLayers.ApplyCollisionMatrix();
            SetFixedStep(PlayerPrefs.GetFloat(RefreshRatePrefKey, defaultRefreshRate));
        }

        IEnumerator Start()
        {
            XRDisplaySubsystem display = null;
            float waited = 0f;
            while (waited < xrStartTimeout)
            {
                SubsystemManager.GetSubsystems(Displays);
                if (Displays.Count > 0 && Displays[0].running)
                {
                    display = Displays[0];
                    break;
                }
                waited += Time.unscaledDeltaTime;
                yield return null;
            }

            if (display == null)
            {
                Debug.LogWarning("[Kinetika] No running XR display. Running without XR settings.");
                yield break;
            }

            float requested = PlayerPrefs.GetFloat(RefreshRatePrefKey, defaultRefreshRate);
            if (!display.TryRequestDisplayRefreshRate(requested))
            {
                Debug.LogWarning($"[Kinetika] Display refused refresh rate {requested} Hz.");
            }

            // The runtime applies the new rate after a couple of frames.
            yield return null;
            yield return null;

            if (display.TryGetDisplayRefreshRate(out float actual) && actual > 1f)
            {
                SetFixedStep(actual);
            }

            display.foveatedRenderingLevel = foveationLevel;

            SubsystemManager.GetSubsystems(Inputs);
            foreach (XRInputSubsystem input in Inputs)
            {
                input.TrySetTrackingOriginMode(TrackingOriginModeFlags.Floor);
            }
        }

        static void SetFixedStep(float refreshRate)
        {
            refreshRate = Mathf.Clamp(refreshRate, 60f, 120f);
            CurrentRefreshRate = refreshRate;
            Time.fixedDeltaTime = 1f / refreshRate;
            Time.maximumDeltaTime = 3f / refreshRate;
            Debug.Log($"[Kinetika] Refresh {refreshRate:F0} Hz, fixed timestep {Time.fixedDeltaTime * 1000f:F2} ms.");
        }
    }
}
