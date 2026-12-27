#if UNITY_EDITOR
using System.IO;
using MobileGrassField.Core;
using MobileGrassField.Environment;
using MobileGrassField.Input;
using MobileGrassField.Movement;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;
using UnityEngine.SceneManagement;
using UnityEngine.UI;

namespace MobileGrassField.Editor
{
    /// <summary>
    /// Monta automaticamente o URP otimizado para mobile, materiais, iluminação leve,
    /// planície com grama instanciada e o controle flutuante em uma cena pronta para rodar.
    /// </summary>
    [InitializeOnLoad]
    public static class MobileGrassFieldSceneSetup
    {
        private const string SettingsDir = "Assets/Settings";
        private const string MaterialsDir = "Assets/Materials";
        private const string ScenesDir = "Assets/Scenes";

        private const string RendererAssetPath = SettingsDir + "/MobileURP_Renderer.asset";
        private const string PipelineAssetPath = SettingsDir + "/MobileURP_Asset.asset";
        private const string PlainMatPath = MaterialsDir + "/M_StylizedPlain.mat";
        private const string GrassMatPath = MaterialsDir + "/M_StylizedGrass.mat";
        private const string MainScenePath = ScenesDir + "/MainPlain.unity";

        static MobileGrassFieldSceneSetup()
        {
            EditorApplication.delayCall += NotifyIfSceneNotGeneratedYet;
        }

        private static void NotifyIfSceneNotGeneratedYet()
        {
            if (!File.Exists(MainScenePath))
            {
                Debug.Log("[MobileGrassField] Para gerar a cena inicial completa com URP, grama e controle flutuante, use o menu: Tools > Mobile Grass Field > Criar Cena Inicial (URP)");
            }
        }

        [MenuItem("Tools/Mobile Grass Field/Criar Cena Inicial (URP)")]
        public static void CreateInitialScene()
        {
            EnsureFolder(SettingsDir);
            EnsureFolder(MaterialsDir);
            EnsureFolder(ScenesDir);

            ConfigureMobileUrpPipeline();
            Material plainMat = CreateOrLoadMaterial(PlainMatPath, "MobileGrassField/StylizedPlain", enableInstancing: false);
            Material grassMat = CreateOrLoadMaterial(GrassMatPath, "MobileGrassField/StylizedGrass", enableInstancing: true);

            Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);

            ConfigureLightweightAtmosphere();
            CreateSystemsObject();
            CreateSunLight();
            CreatePlainGround(plainMat, size: 100f);
            CreateGrassField(grassMat, size: 96f);

            (FloatingJoystick joystick, TouchLookArea lookArea) = CreateMobileHudCanvas();
            CreateEventSystem();
            CreateExplorerRig(joystick, lookArea, plainHalfExtent: 45f);

            EditorSceneManager.SaveScene(scene, MainScenePath);
            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();

            Debug.Log($"[MobileGrassField] Cena inicial criada com sucesso em {MainScenePath}. Aperte Play para testar!");
        }

        private static void ConfigureMobileUrpPipeline()
        {
            UniversalRenderPipelineAsset urpAsset = AssetDatabase.LoadAssetAtPath<UniversalRenderPipelineAsset>(PipelineAssetPath);

            if (urpAsset == null)
            {
                UniversalRendererData rendererData = AssetDatabase.LoadAssetAtPath<UniversalRendererData>(RendererAssetPath);
                if (rendererData == null)
                {
                    rendererData = ScriptableObject.CreateInstance<UniversalRendererData>();
                    AssetDatabase.CreateAsset(rendererData, RendererAssetPath);
                }

                urpAsset = UniversalRenderPipelineAsset.Create(rendererData);
                urpAsset.supportsHDR = false;
                urpAsset.msaaSampleCount = 2;
                urpAsset.renderScale = 1.0f;
                urpAsset.shadowDistance = 35f;
                urpAsset.shadowCascadeCount = 1;
                urpAsset.supportsCameraDepthTexture = false;
                urpAsset.supportsCameraOpaqueTexture = false;

                AssetDatabase.CreateAsset(urpAsset, PipelineAssetPath);
            }

            GraphicsSettings.defaultRenderPipeline = urpAsset;
            QualitySettings.renderPipeline = urpAsset;
        }

        private static Material CreateOrLoadMaterial(string path, string shaderName, bool enableInstancing)
        {
            Material mat = AssetDatabase.LoadAssetAtPath<Material>(path);
            Shader shader = Shader.Find(shaderName);

            if (shader == null)
            {
                Debug.LogError($"[MobileGrassField] Shader não encontrado: {shaderName}");
                return mat;
            }

            if (mat == null)
            {
                mat = new Material(shader);
                mat.enableInstancing = enableInstancing;
                AssetDatabase.CreateAsset(mat, path);
            }
            else
            {
                mat.shader = shader;
                mat.enableInstancing = enableInstancing;
                EditorUtility.SetDirty(mat);
            }

            return mat;
        }

        private static void ConfigureLightweightAtmosphere()
        {
            Color horizonColor = new Color(0.72f, 0.87f, 0.96f, 1f);

            RenderSettings.skybox = null;
            RenderSettings.ambientMode = AmbientMode.Trilight;
            RenderSettings.ambientSkyColor = new Color(0.55f, 0.72f, 0.88f, 1f);
            RenderSettings.ambientEquatorColor = new Color(0.62f, 0.74f, 0.64f, 1f);
            RenderSettings.ambientGroundColor = new Color(0.24f, 0.34f, 0.20f, 1f);

            RenderSettings.fog = true;
            RenderSettings.fogMode = FogMode.Linear;
            RenderSettings.fogColor = horizonColor;
            RenderSettings.fogStartDistance = 26f;
            RenderSettings.fogEndDistance = 78f;
        }

        private static void CreateSystemsObject()
        {
            GameObject systems = new GameObject("Systems");
            systems.AddComponent<MobilePerformanceBootstrap>();
        }

        private static void CreateSunLight()
        {
            GameObject sunGo = new GameObject("SunLight");
            sunGo.transform.rotation = Quaternion.Euler(42f, -35f, 0f);

            Light light = sunGo.AddComponent<Light>();
            light.type = LightType.Directional;
            light.color = new Color(1.0f, 0.96f, 0.88f, 1f);
            light.intensity = 1.15f;
            light.shadows = LightShadows.Soft;
            light.shadowStrength = 0.55f;
        }

        private static void CreatePlainGround(Material plainMat, float size)
        {
            GameObject plane = GameObject.CreatePrimitive(PrimitiveType.Plane);
            plane.name = "PlainGround";
            plane.transform.position = Vector3.zero;
            // O Plane padrão do Unity tem 10x10 unidades; escala por size / 10.
            float scale = size / 10f;
            plane.transform.localScale = new Vector3(scale, 1f, scale);

            if (plane.TryGetComponent(out MeshRenderer renderer))
            {
                renderer.sharedMaterial = plainMat;
                renderer.shadowCastingMode = ShadowCastingMode.Off;
                renderer.receiveShadows = true;
            }
        }

        private static void CreateGrassField(Material grassMat, float size)
        {
            GameObject grassGo = new GameObject("GrassField");
            GrassFieldSpawner spawner = grassGo.AddComponent<GrassFieldSpawner>();
            spawner.Configure(grassMat, size);
        }

        private static (FloatingJoystick, TouchLookArea) CreateMobileHudCanvas()
        {
            GameObject canvasGo = new GameObject("MobileHUD");
            Canvas canvas = canvasGo.AddComponent<Canvas>();
            canvas.renderMode = RenderMode.ScreenSpaceOverlay;

            CanvasScaler scaler = canvasGo.AddComponent<CanvasScaler>();
            scaler.uiScaleMode = CanvasScaler.ScaleMode.ScaleWithScreenSize;
            scaler.referenceResolution = new Vector2(1920f, 1080f);
            scaler.matchWidthOrHeight = 0.5f;

            canvasGo.AddComponent<GraphicRaycaster>();

            // Zona esquerda: controle flutuante de movimentação
            GameObject leftZoneGo = new GameObject("FloatingJoystickZone", typeof(RectTransform), typeof(Image), typeof(FloatingJoystick));
            leftZoneGo.transform.SetParent(canvasGo.transform, false);
            RectTransform leftRect = leftZoneGo.GetComponent<RectTransform>();
            leftRect.anchorMin = new Vector2(0f, 0f);
            leftRect.anchorMax = new Vector2(0.55f, 0.85f);
            leftRect.offsetMin = Vector2.zero;
            leftRect.offsetMax = Vector2.zero;

            Image leftTouchRaycaster = leftZoneGo.GetComponent<Image>();
            leftTouchRaycaster.color = new Color(1f, 1f, 1f, 0f);
            leftTouchRaycaster.raycastTarget = true;

            GameObject bgGo = new GameObject("JoystickBackground", typeof(RectTransform), typeof(Image), typeof(CanvasGroup));
            bgGo.transform.SetParent(leftZoneGo.transform, false);
            RectTransform bgRect = bgGo.GetComponent<RectTransform>();
            bgRect.sizeDelta = new Vector2(210f, 210f);
            bgRect.anchoredPosition = Vector2.zero;

            Image bgImage = bgGo.GetComponent<Image>();
            bgImage.color = new Color(1f, 1f, 1f, 0.75f);
            bgImage.raycastTarget = false;

            CanvasGroup bgGroup = bgGo.GetComponent<CanvasGroup>();
            bgGroup.blocksRaycasts = false;
            bgGroup.interactable = false;

            GameObject handleGo = new GameObject("JoystickHandle", typeof(RectTransform), typeof(Image));
            handleGo.transform.SetParent(bgGo.transform, false);
            RectTransform handleRect = handleGo.GetComponent<RectTransform>();
            handleRect.sizeDelta = new Vector2(86f, 86f);
            handleRect.anchoredPosition = Vector2.zero;

            Image handleImage = handleGo.GetComponent<Image>();
            handleImage.color = new Color(1f, 1f, 1f, 0.92f);
            handleImage.raycastTarget = false;

            FloatingJoystick joystick = leftZoneGo.GetComponent<FloatingJoystick>();
            joystick.ConfigureReferences(bgRect, handleRect, bgGroup);

            // Zona direita: giro suave de câmera ao arrastar o dedo
            GameObject rightZoneGo = new GameObject("TouchLookZone", typeof(RectTransform), typeof(Image), typeof(TouchLookArea));
            rightZoneGo.transform.SetParent(canvasGo.transform, false);
            RectTransform rightRect = rightZoneGo.GetComponent<RectTransform>();
            rightRect.anchorMin = new Vector2(0.55f, 0f);
            rightRect.anchorMax = new Vector2(1f, 1f);
            rightRect.offsetMin = Vector2.zero;
            rightRect.offsetMax = Vector2.zero;

            Image rightTouchRaycaster = rightZoneGo.GetComponent<Image>();
            rightTouchRaycaster.color = new Color(1f, 1f, 1f, 0f);
            rightTouchRaycaster.raycastTarget = true;

            TouchLookArea lookArea = rightZoneGo.GetComponent<TouchLookArea>();
            return (joystick, lookArea);
        }

        private static void CreateEventSystem()
        {
            GameObject esGo = new GameObject("EventSystem");
            esGo.AddComponent<EventSystem>();
            esGo.AddComponent<StandaloneInputModule>();
        }

        private static void CreateExplorerRig(FloatingJoystick joystick, TouchLookArea lookArea, float plainHalfExtent)
        {
            GameObject rigGo = new GameObject("ExplorerRig");
            rigGo.transform.position = Vector3.zero;

            GameObject pivotGo = new GameObject("CameraPivot");
            pivotGo.transform.SetParent(rigGo.transform, false);
            pivotGo.transform.localPosition = new Vector3(0f, 1.75f, 0f);

            GameObject camGo = new GameObject("Main Camera");
            camGo.tag = "MainCamera";
            camGo.transform.SetParent(pivotGo.transform, false);
            camGo.transform.localPosition = Vector3.zero;
            camGo.transform.localRotation = Quaternion.identity;

            Camera cam = camGo.AddComponent<Camera>();
            cam.clearFlags = CameraClearFlags.SolidColor;
            cam.backgroundColor = new Color(0.72f, 0.87f, 0.96f, 1f);
            cam.nearClipPlane = 0.15f;
            cam.farClipPlane = 95f;
            cam.fieldOfView = 62f;

            camGo.AddComponent<AudioListener>();

            UniversalAdditionalCameraData urpCamData = camGo.AddComponent<UniversalAdditionalCameraData>();
            urpCamData.renderPostProcessing = false;
            urpCamData.renderShadows = true;

            PlainExplorerController controller = rigGo.AddComponent<PlainExplorerController>();
            controller.Configure(joystick, lookArea, pivotGo.transform, plainHalfExtent);
            EditorUtility.SetDirty(controller);
            EditorUtility.SetDirty(joystick);
        }

        private static void EnsureFolder(string assetPath)
        {
            if (AssetDatabase.IsValidFolder(assetPath))
            {
                return;
            }

            string parent = Path.GetDirectoryName(assetPath)?.Replace("\\", "/");
            string folderName = Path.GetFileName(assetPath);
            if (!string.IsNullOrEmpty(parent) && !string.IsNullOrEmpty(folderName))
            {
                EnsureFolder(parent);
                AssetDatabase.CreateFolder(parent, folderName);
            }
        }
    }
}
#endif
