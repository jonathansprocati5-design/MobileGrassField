using UnityEngine;

namespace MobileGrassField.Core
{
    /// <summary>
    /// Configurações iniciais de performance pensadas para dispositivos mobile (economia de bateria e FPS estável).
    /// </summary>
    public sealed class MobilePerformanceBootstrap : MonoBehaviour
    {
        [SerializeField, Range(30, 120)] private int targetFrameRate = 60;
        [SerializeField] private bool preventScreenSleep = true;

        private void Awake()
        {
            QualitySettings.vSyncCount = 0;
            Application.targetFrameRate = targetFrameRate;

            if (preventScreenSleep)
            {
                Screen.sleepTimeout = SleepTimeout.NeverSleep;
            }
        }
    }
}
