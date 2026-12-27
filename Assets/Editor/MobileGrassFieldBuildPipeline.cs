#if UNITY_EDITOR
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.Build;
using UnityEditor.Build.Reporting;
using UnityEngine;
using UnityEngine.Rendering;

namespace MobileGrassField.Editor
{
    /// <summary>
    /// Pipeline de build automatizado para Android (compatível com GitHub Actions / GameCI e execução local).
    /// Gera automaticamente a cena inicial URP caso ela ainda não tenha sido salva no repositório.
    /// </summary>
    public static class MobileGrassFieldBuildPipeline
    {
        private const string DefaultScenePath = "Assets/Scenes/MainPlain.unity";
        private const string DefaultOutputDirectory = "build/Android";
        private const string DefaultAppName = "MobileGrassField";
        private const string DefaultPackageId = "com.mobilegrassfield.app";

        [MenuItem("Tools/Mobile Grass Field/Build Android APK")]
        public static void BuildAndroidMenu()
        {
            BuildAndroid();
        }

        public static void BuildAndroid()
        {
            EnsureSceneAndBuildList();
            ConfigureAndroidPlayerSettings();

            string buildFormat = GetCommandLineArg("-buildFormat", "apk").ToLowerInvariant();
            bool buildAppBundle = buildFormat == "aab" || buildFormat == "androidappbundle";
            EditorUserBuildSettings.buildAppBundle = buildAppBundle;

            string extension = buildAppBundle ? ".aab" : ".apk";
            string defaultOutputPath = Path.Combine(DefaultOutputDirectory, DefaultAppName + extension);
            string outputPath = ResolveOutputPath(
                GetCommandLineArg("-buildOutputPath", GetCommandLineArg("-customBuildPath", defaultOutputPath)),
                extension);

            string parentDir = Path.GetDirectoryName(outputPath);
            if (!string.IsNullOrEmpty(parentDir))
            {
                Directory.CreateDirectory(parentDir);
            }

            string[] enabledScenes = EditorBuildSettings.scenes
                .Where(s => s.enabled && !string.IsNullOrEmpty(s.path))
                .Select(s => s.path)
                .ToArray();

            if (enabledScenes.Length == 0)
            {
                FailBuild("[MobileGrassField] Nenhuma cena habilitada encontrada para compilar.");
                return;
            }

            Debug.Log($"[MobileGrassField] Iniciando build Android ({buildFormat.ToUpperInvariant()}) em: {outputPath}");
            Debug.Log($"[MobileGrassField] Cenas incluídas: {string.Join(", ", enabledScenes)}");

            BuildPlayerOptions options = new BuildPlayerOptions
            {
                scenes = enabledScenes,
                locationPathName = outputPath,
                target = BuildTarget.Android,
                options = BuildOptions.None
            };

            BuildReport report = BuildPipeline.BuildPlayer(options);
            BuildSummary summary = report.summary;

            if (summary.result == BuildResult.Succeeded)
            {
                float sizeMb = summary.totalSize / (1024f * 1024f);
                Debug.Log($"[MobileGrassField] Build Android concluído com sucesso! Tamanho: {sizeMb:F2} MB | Tempo: {summary.totalTime.TotalSeconds:F1}s | Arquivo: {outputPath}");
                return;
            }

            FailBuild($"[MobileGrassField] Build Android falhou com status: {summary.result} ({summary.totalErrors} erro(s)).");
        }

        private static void EnsureSceneAndBuildList()
        {
            if (!File.Exists(DefaultScenePath))
            {
                Debug.Log("[MobileGrassField] Cena inicial não encontrada no repositório. Gerando automaticamente via MobileGrassFieldSceneSetup...");
                MobileGrassFieldSceneSetup.CreateInitialScene();
            }

            List<EditorBuildSettingsScene> scenes = new List<EditorBuildSettingsScene>(EditorBuildSettings.scenes);
            bool hasEnabledScene = scenes.Any(s => s.enabled && File.Exists(s.path));

            if (!hasEnabledScene && File.Exists(DefaultScenePath))
            {
                scenes.RemoveAll(s => s.path == DefaultScenePath);
                scenes.Insert(0, new EditorBuildSettingsScene(DefaultScenePath, true));
                EditorBuildSettings.scenes = scenes.ToArray();
            }
        }

        private static void ConfigureAndroidPlayerSettings()
        {
            if (string.IsNullOrWhiteSpace(PlayerSettings.companyName) || PlayerSettings.companyName == "DefaultCompany")
            {
                PlayerSettings.companyName = DefaultAppName;
            }

            if (string.IsNullOrWhiteSpace(PlayerSettings.productName) || PlayerSettings.productName == "New Unity Project")
            {
                PlayerSettings.productName = DefaultAppName;
            }

#if UNITY_2023_1_OR_NEWER
            string currentAppId = PlayerSettings.GetApplicationIdentifier(NamedBuildTarget.Android);
            if (string.IsNullOrWhiteSpace(currentAppId) || currentAppId.Contains("DefaultCompany"))
            {
                PlayerSettings.SetApplicationIdentifier(NamedBuildTarget.Android, DefaultPackageId);
            }

            PlayerSettings.SetScriptingBackend(NamedBuildTarget.Android, ScriptingImplementation.IL2CPP);
#else
            string currentAppId = PlayerSettings.GetApplicationIdentifier(BuildTargetGroup.Android);
            if (string.IsNullOrWhiteSpace(currentAppId) || currentAppId.Contains("DefaultCompany"))
            {
                PlayerSettings.SetApplicationIdentifier(BuildTargetGroup.Android, DefaultPackageId);
            }

            PlayerSettings.SetScriptingBackend(BuildTargetGroup.Android, ScriptingImplementation.IL2CPP);
#endif

            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel24;

            // Orientação horizontal ideal para controle flutuante na esquerda + câmera na direita.
            PlayerSettings.defaultInterfaceOrientation = UIOrientation.AutoRotation;
            PlayerSettings.allowedAutorotateToLandscapeLeft = true;
            PlayerSettings.allowedAutorotateToLandscapeRight = true;
            PlayerSettings.allowedAutorotateToPortrait = false;
            PlayerSettings.allowedAutorotateToPortraitUpsideDown = false;

            // Vulkan com fallback para OpenGL ES 3.0 para máxima eficiência e compatibilidade mobile.
            PlayerSettings.SetUseDefaultGraphicsAPIs(BuildTarget.Android, false);
            PlayerSettings.SetGraphicsAPIs(BuildTarget.Android, new[]
            {
                GraphicsDeviceType.Vulkan,
                GraphicsDeviceType.OpenGLES3
            });

            AssetDatabase.SaveAssets();
        }

        private static string ResolveOutputPath(string rawPath, string extension)
        {
            if (string.IsNullOrWhiteSpace(rawPath))
            {
                return Path.Combine(DefaultOutputDirectory, DefaultAppName + extension);
            }

            if (rawPath.EndsWith(".apk", StringComparison.OrdinalIgnoreCase) ||
                rawPath.EndsWith(".aab", StringComparison.OrdinalIgnoreCase))
            {
                return Path.ChangeExtension(rawPath, extension);
            }

            if (Directory.Exists(rawPath) || rawPath.EndsWith("/") || rawPath.EndsWith("\\"))
            {
                return Path.Combine(rawPath, DefaultAppName + extension);
            }

            return rawPath + extension;
        }

        private static string GetCommandLineArg(string name, string fallback)
        {
            string[] args = Environment.GetCommandLineArgs();
            for (int i = 0; i < args.Length - 1; i++)
            {
                if (string.Equals(args[i], name, StringComparison.OrdinalIgnoreCase))
                {
                    return args[i + 1];
                }
            }

            return fallback;
        }

        private static void FailBuild(string message)
        {
            Debug.LogError(message);
            if (Application.isBatchMode)
            {
                EditorApplication.Exit(1);
            }
        }
    }
}
#endif
