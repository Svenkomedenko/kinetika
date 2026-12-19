using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.PackageManager;
using UnityEditor.PackageManager.Requests;
using UnityEngine;

namespace Kinetika.EditorBootstrap
{
    /// <summary>
    /// Step 1 of the project setup. Installs the required packages by name so the Package Manager picks the
    /// versions recommended for the installed Unity 6 editor. Has no package dependencies itself, so it
    /// compiles in a fresh project.
    ///
    /// Batch mode (no -quit; the method exits the editor itself):
    ///   Unity -batchmode -projectPath . -buildTarget Android
    ///         -executeMethod Kinetika.EditorBootstrap.PackageInstaller.InstallFromCommandLine [-withMetaSdk]
    /// </summary>
    [InitializeOnLoad]
    public static class PackageInstaller
    {
        public static readonly string[] RequiredPackages =
        {
            "com.unity.render-pipelines.universal",
            "com.unity.inputsystem",
            "com.unity.xr.management",
            "com.unity.xr.openxr",
            "com.unity.ai.navigation",
            "com.unity.cloud.gltfast",
        };

        // Optional (-withMetaSdk): Meta XR Core SDK and Meta XR Simulator from Meta's npm registry.
        public static readonly string[] MetaPackages = { "com.meta.xr.sdk.core", "com.meta.xr.simulator" };
        const string MetaRegistryUrl = "https://npm.developer.oculus.com";

        const string PendingKey = "Kinetika.PackageInstaller.Pending";
        const double TimeoutSeconds = 1800;

        static AddAndRemoveRequest request;
        static double deadline;
        static bool exitWhenDone;

        static PackageInstaller()
        {
            // After a domain reload caused by the new packages, finish the batch run here.
            if (Application.isBatchMode && SessionState.GetBool(PendingKey, false))
            {
                exitWhenDone = true;
                EditorApplication.update += WaitForIdleThenFinish;
            }
        }

        [MenuItem("Kinetika/Setup/1. Install packages")]
        static void InstallMenu()
        {
            Begin(false, false);
        }

        [MenuItem("Kinetika/Setup/1b. Install packages + Meta XR SDK and Simulator")]
        static void InstallWithMetaMenu()
        {
            Begin(true, false);
        }

        public static void InstallFromCommandLine()
        {
            bool withMeta = Environment.GetCommandLineArgs().Contains("-withMetaSdk");
            Begin(withMeta, true);
        }

        static void Begin(bool withMeta, bool exitAfter)
        {
            exitWhenDone = exitAfter;
            List<string> packages = RequiredPackages.ToList();
            if (withMeta)
            {
                if (!EnsureMetaRegistry())
                {
                    Finish(false);
                    return;
                }
                packages.AddRange(MetaPackages);
            }

            Debug.Log("[Kinetika] Installing packages: " + string.Join(", ", packages));
            request = Client.AddAndRemove(packages.ToArray(), null);
            deadline = EditorApplication.timeSinceStartup + TimeoutSeconds;
            if (exitAfter)
            {
                SessionState.SetBool(PendingKey, true);
            }
            EditorApplication.update += PollRequest;
        }

        static void PollRequest()
        {
            if (request == null)
            {
                EditorApplication.update -= PollRequest;
                return;
            }
            if (!request.IsCompleted)
            {
                if (EditorApplication.timeSinceStartup > deadline)
                {
                    EditorApplication.update -= PollRequest;
                    Debug.LogError("[Kinetika] Package installation timed out.");
                    Finish(false);
                }
                return;
            }

            EditorApplication.update -= PollRequest;
            if (request.Status != StatusCode.Success)
            {
                Debug.LogError("[Kinetika] Package installation failed: " + (request.Error != null ? request.Error.message : "unknown error"));
                Finish(false);
                return;
            }
            foreach (UnityEditor.PackageManager.PackageInfo info in request.Result)
            {
                Debug.Log($"[Kinetika] Installed {info.name}@{info.version}");
            }
            EditorApplication.update += WaitForIdleThenFinish;
        }

        static void WaitForIdleThenFinish()
        {
            if (EditorApplication.isCompiling || EditorApplication.isUpdating)
            {
                return;
            }
            EditorApplication.update -= WaitForIdleThenFinish;

            HashSet<string> installed = new HashSet<string>(
                UnityEditor.PackageManager.PackageInfo.GetAllRegisteredPackages().Select(p => p.name));
            string[] missing = RequiredPackages.Where(p => !installed.Contains(p)).ToArray();
            if (missing.Length > 0)
            {
                Debug.LogError("[Kinetika] Missing packages: " + string.Join(", ", missing));
                Finish(false);
                return;
            }
            Debug.Log("[Kinetika] All required packages are installed. Next: Kinetika/Setup/2. Configure project for Quest.");
            Finish(true);
        }

        static void Finish(bool success)
        {
            SessionState.EraseBool(PendingKey);
            if (exitWhenDone && Application.isBatchMode)
            {
                EditorApplication.Exit(success ? 0 : 1);
            }
        }

        static bool EnsureMetaRegistry()
        {
            string path = Path.Combine(Directory.GetCurrentDirectory(), "Packages", "manifest.json");
            if (!File.Exists(path))
            {
                Debug.LogError("[Kinetika] Packages/manifest.json not found.");
                return false;
            }
            string json = File.ReadAllText(path);
            if (json.Contains(MetaRegistryUrl))
            {
                return true;
            }
            if (json.Contains("\"scopedRegistries\""))
            {
                Debug.LogError("[Kinetika] manifest.json already has scopedRegistries. Add " + MetaRegistryUrl +
                               " (scope com.meta.xr) manually, then run the installer again.");
                return false;
            }
            string entry = "\n  \"scopedRegistries\": [\n    {\n      \"name\": \"Meta XR\",\n      \"url\": \"" + MetaRegistryUrl +
                           "\",\n      \"scopes\": [ \"com.meta.xr\" ]\n    }\n  ],";
            int brace = json.IndexOf('{');
            File.WriteAllText(path, json.Insert(brace + 1, entry));
            Client.Resolve();
            return true;
        }
    }
}
