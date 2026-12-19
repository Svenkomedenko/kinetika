using System;
using UnityEditor;
using UnityEngine;
#if KINETIKA_HAS_OPENXR && KINETIKA_HAS_XRMGMT && KINETIKA_HAS_URP
using UnityEditor.Build;
using UnityEditor.XR.Management;
using UnityEditor.XR.Management.Metadata;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;
using UnityEngine.XR.Management;
using UnityEngine.XR.OpenXR;
using UnityEngine.XR.OpenXR.Features;
#endif

namespace Kinetika.EditorTools.XR
{
    /// <summary>
    /// Step 2 of the project setup: Android/Quest player settings, URP (Quest profile), OpenXR (Meta Quest
    /// support, Touch / Touch Plus profiles, single-pass instanced, foveation), layers and the M1 scene.
    /// Compiles to a stub until the packages from step 1 are installed.
    ///   Unity -batchmode -projectPath . -buildTarget Android
    ///         -executeMethod Kinetika.EditorTools.XR.ProjectConfigurator.ConfigureFromCommandLine
    /// </summary>
    public static class ProjectConfigurator
    {
        const string SettingsFolder = "Assets/_Project/Settings";
        const string UrpAssetPath = SettingsFolder + "/Kinetika_URP_Quest.asset";
        const string UrpRendererPath = SettingsFolder + "/Kinetika_URP_Quest_Renderer.asset";
        const string XrSettingsPath = "Assets/XR/XRGeneralSettingsPerBuildTarget.asset";
        const string ApplicationId = "com.kinetika.vrsandbox";

        // OpenXR features enabled for Android, matched by type name so minor package renames do not break setup.
        static readonly string[] WantedFeatureTypes =
        {
            "MetaQuestFeature",
            "OculusTouchControllerProfile",
            "MetaQuestTouchPlusControllerProfile",
            "FoveatedRenderingFeature",
        };

        [MenuItem("Kinetika/Setup/2. Configure project for Quest")]
        static void ConfigureMenu()
        {
            ConfigureAll();
        }

        public static void ConfigureFromCommandLine()
        {
            bool success = false;
            try
            {
                success = ConfigureAll();
            }
            catch (Exception e)
            {
                Debug.LogException(e);
            }
            EditorApplication.Exit(success ? 0 : 1);
        }

        public static bool ConfigureAll()
        {
#if KINETIKA_HAS_OPENXR && KINETIKA_HAS_XRMGMT && KINETIKA_HAS_URP
            EnsureFolder("Assets/_Project", "Settings");
            EnsureFolder("Assets", "XR");
            ConfigurePlayer();
            ConfigureUrp();
            bool xrOk = ConfigureXr();
            LayerSetup.EnsureLayers();
            SceneBuilder.BuildBootstrapScene();
            AssetDatabase.SaveAssets();
            Debug.Log(xrOk
                ? "[Kinetika] Project configured for Meta Quest 3S."
                : "[Kinetika] Project configured, but XR setup reported problems (see errors above).");
            return xrOk;
#else
            Debug.LogError("[Kinetika] URP, XR Management or OpenXR is missing. Run Kinetika/Setup/1. Install packages first.");
            return false;
#endif
        }

#if KINETIKA_HAS_OPENXR && KINETIKA_HAS_XRMGMT && KINETIKA_HAS_URP
        static void ConfigurePlayer()
        {
            NamedBuildTarget android = NamedBuildTarget.Android;
            PlayerSettings.companyName = "Kinetika";
            PlayerSettings.productName = "Kinetika";
            PlayerSettings.SetApplicationIdentifier(android, ApplicationId);
            PlayerSettings.SetScriptingBackend(android, ScriptingImplementation.IL2CPP);
            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
            PlayerSettings.Android.minSdkVersion = (AndroidSdkVersions)32;
            PlayerSettings.Android.applicationEntry = AndroidApplicationEntry.Activity;
            PlayerSettings.colorSpace = ColorSpace.Linear;
            PlayerSettings.SetUseDefaultGraphicsAPIs(BuildTarget.Android, false);
            PlayerSettings.SetGraphicsAPIs(BuildTarget.Android, new[] { GraphicsDeviceType.Vulkan });
            EditorUserBuildSettings.androidBuildSubtarget = MobileTextureSubtarget.ASTC;
            Debug.Log("[Kinetika] Player settings: IL2CPP, ARM64, Vulkan, Linear, ASTC, min API 32, " + ApplicationId);
        }

        static void ConfigureUrp()
        {
            UniversalRenderPipelineAsset asset = AssetDatabase.LoadAssetAtPath<UniversalRenderPipelineAsset>(UrpAssetPath);
            if (asset == null)
            {
                UniversalRendererData renderer = ScriptableObject.CreateInstance<UniversalRendererData>();
                AssetDatabase.CreateAsset(renderer, UrpRendererPath);
                asset = UniversalRenderPipelineAsset.Create(renderer);
                AssetDatabase.CreateAsset(asset, UrpAssetPath);
            }

            asset.msaaSampleCount = 4;
            asset.supportsHDR = false;
            asset.renderScale = 1f;
            asset.shadowDistance = 20f;
            asset.supportsCameraDepthTexture = false;
            asset.supportsCameraOpaqueTexture = false;
            EditorUtility.SetDirty(asset);

            GraphicsSettings.defaultRenderPipeline = asset;
            int current = QualitySettings.GetQualityLevel();
            for (int i = 0; i < QualitySettings.names.Length; i++)
            {
                QualitySettings.SetQualityLevel(i, false);
                QualitySettings.renderPipeline = asset;
            }
            QualitySettings.SetQualityLevel(current, false);
            Debug.Log("[Kinetika] URP Quest asset assigned (MSAA 4x, no HDR, no depth/opaque texture).");
        }

        static bool ConfigureXr()
        {
            const BuildTargetGroup group = BuildTargetGroup.Android;

            EditorBuildSettings.TryGetConfigObject(XRGeneralSettings.k_SettingsKey, out XRGeneralSettingsPerBuildTarget perTarget);
            if (perTarget == null)
            {
                perTarget = ScriptableObject.CreateInstance<XRGeneralSettingsPerBuildTarget>();
                AssetDatabase.CreateAsset(perTarget, XrSettingsPath);
                EditorBuildSettings.AddConfigObject(XRGeneralSettings.k_SettingsKey, perTarget, true);
            }
            if (!perTarget.HasSettingsForBuildTarget(group))
            {
                perTarget.CreateDefaultSettingsForBuildTarget(group);
            }
            if (!perTarget.HasManagerSettingsForBuildTarget(group))
            {
                perTarget.CreateDefaultManagerSettingsForBuildTarget(group);
            }

            XRGeneralSettings general = perTarget.SettingsForBuildTarget(group);
            general.InitManagerOnStart = true;
            bool assigned = XRPackageMetadataStore.AssignLoader(general.AssignedSettings, "UnityEngine.XR.OpenXR.OpenXRLoader", group);
            if (!assigned && general.AssignedSettings.activeLoaders.Count > 0)
            {
                assigned = true; // AssignLoader returns false when the loader is already assigned.
            }
            EditorUtility.SetDirty(perTarget);

            OpenXRSettings openXr = OpenXRSettings.GetSettingsForBuildTargetGroup(group);
            if (openXr == null)
            {
                Debug.LogError("[Kinetika] OpenXR settings for Android not found.");
                return false;
            }
            openXr.renderMode = OpenXRSettings.RenderMode.SinglePassInstanced;

            bool questFeature = false;
            foreach (OpenXRFeature feature in openXr.GetFeatures())
            {
                string typeName = feature.GetType().Name;
                foreach (string wanted in WantedFeatureTypes)
                {
                    if (typeName == wanted)
                    {
                        feature.enabled = true;
                        questFeature |= wanted == "MetaQuestFeature";
                        Debug.Log("[Kinetika] OpenXR feature enabled: " + feature.nameUi + " (" + typeName + ")");
                    }
                }
            }
            EditorUtility.SetDirty(openXr);

            if (!assigned)
            {
                Debug.LogError("[Kinetika] Could not assign the OpenXR loader for Android.");
            }
            if (!questFeature)
            {
                Debug.LogError("[Kinetika] OpenXR 'Meta Quest Support' feature not found.");
            }
            return assigned && questFeature;
        }

        static void EnsureFolder(string parent, string name)
        {
            if (!AssetDatabase.IsValidFolder(parent + "/" + name))
            {
                AssetDatabase.CreateFolder(parent, name);
            }
        }
#endif
    }
}
