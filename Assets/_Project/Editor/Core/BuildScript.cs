using System;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEngine;

namespace Kinetika.EditorTools
{
    /// <summary>
    /// Quest APK build.
    ///   Unity -batchmode -projectPath . -buildTarget Android
    ///         -executeMethod Kinetika.EditorTools.BuildScript.BuildQuestAPK [-development] [-output Builds/Android/Kinetika.apk]
    /// Exit code 0 = success, 1 = failure.
    /// </summary>
    public static class BuildScript
    {
        public const string DefaultOutput = "Builds/Android/Kinetika.apk";

        [MenuItem("Kinetika/Build/Build Quest APK (release)")]
        static void BuildReleaseMenu()
        {
            Build(DefaultOutput, false);
        }

        [MenuItem("Kinetika/Build/Build Quest APK (development)")]
        static void BuildDevelopmentMenu()
        {
            Build(DefaultOutput, true);
        }

        public static void BuildQuestAPK()
        {
            bool success = false;
            try
            {
                string output = GetArgValue("-output") ?? DefaultOutput;
                bool development = Environment.GetCommandLineArgs().Contains("-development");
                success = Build(output, development);
            }
            catch (Exception e)
            {
                Debug.LogException(e);
            }
            if (Application.isBatchMode)
            {
                EditorApplication.Exit(success ? 0 : 1);
            }
        }

        public static bool Build(string output, bool development)
        {
            if (EditorUserBuildSettings.activeBuildTarget != BuildTarget.Android &&
                !EditorUserBuildSettings.SwitchActiveBuildTarget(BuildTargetGroup.Android, BuildTarget.Android))
            {
                Debug.LogError("[Kinetika] Could not switch to Android. Is Android Build Support installed?");
                return false;
            }

            string[] scenes = EditorBuildSettings.scenes.Where(s => s.enabled).Select(s => s.path).ToArray();
            if (scenes.Length == 0)
            {
                Debug.LogError("[Kinetika] No scenes in Build Settings. Run Kinetika/Setup/2. Configure project for Quest.");
                return false;
            }

            string directory = Path.GetDirectoryName(output);
            if (!string.IsNullOrEmpty(directory))
            {
                Directory.CreateDirectory(directory);
            }

            EditorUserBuildSettings.buildAppBundle = false;
            BuildPlayerOptions options = new BuildPlayerOptions
            {
                scenes = scenes,
                locationPathName = output,
                target = BuildTarget.Android,
                targetGroup = BuildTargetGroup.Android,
                options = development ? BuildOptions.Development | BuildOptions.ConnectWithProfiler : BuildOptions.None,
            };

            BuildReport report = BuildPipeline.BuildPlayer(options);
            BuildSummary summary = report.summary;
            Debug.Log($"[Kinetika] Build {summary.result}: {summary.outputPath} " +
                      $"({summary.totalSize / (1024f * 1024f):F1} MB, {summary.totalErrors} errors, {summary.totalWarnings} warnings, {summary.totalTime})");
            return summary.result == BuildResult.Succeeded;
        }

        static string GetArgValue(string name)
        {
            string[] args = Environment.GetCommandLineArgs();
            for (int i = 0; i < args.Length - 1; i++)
            {
                if (args[i] == name)
                {
                    return args[i + 1];
                }
            }
            return null;
        }
    }
}
