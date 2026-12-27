using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.UI;

namespace MobileGrassField.Input
{
    /// <summary>
    /// Controle flutuante (Floating Joystick) otimizado para telas touch mobile.
    /// Aparece exatamente no ponto onde o jogador toca dentro da área de toque e desaparece ao soltar.
    /// </summary>
    [RequireComponent(typeof(RectTransform))]
    public sealed class FloatingJoystick : MonoBehaviour,
        IPointerDownHandler,
        IDragHandler,
        IPointerUpHandler,
        IMovementInputProvider
    {
        [Header("Referências de UI")]
        [SerializeField] private RectTransform background;
        [SerializeField] private RectTransform handle;
        [SerializeField] private CanvasGroup visualGroup;

        [Header("Comportamento")]
        [SerializeField, Min(10f)] private float maxRadius = 90f;
        [SerializeField, Range(0f, 0.5f)] private float deadZone = 0.1f;
        [SerializeField] private bool followFingerBeyondRadius = true;
        [SerializeField, Range(0f, 1f)] private float idleAlpha = 0f;
        [SerializeField, Range(0.1f, 1f)] private float activeAlpha = 0.85f;
        [SerializeField] private float fadeSpeed = 14f;

        [Header("Fallback no Editor (Opcional)")]
        [SerializeField] private bool allowKeyboardFallbackInEditor = true;

        private RectTransform _touchZone;
        private Canvas _rootCanvas;
        private Camera _uiCamera;
        private Vector2 _touchInput;
        private Vector2 _centerLocalPos;
        private int _activePointerId = -1;
        private bool _isPressed;
        private Sprite _generatedRingSprite;
        private Sprite _generatedKnobSprite;

        public Vector2 MoveInput => ComputeFinalInput();
        public bool IsActive => _isPressed || MoveInput.sqrMagnitude > 0.0001f;

        private void Awake()
        {
            _touchZone = GetComponent<RectTransform>();
            _rootCanvas = GetComponentInParent<Canvas>();
            if (_rootCanvas != null && _rootCanvas.renderMode != RenderMode.ScreenSpaceOverlay)
            {
                _uiCamera = _rootCanvas.worldCamera;
            }

            EnsureVisualSprites();

            if (visualGroup != null)
            {
                visualGroup.alpha = idleAlpha;
            }
        }

        private void EnsureVisualSprites()
        {
            if (background != null && background.TryGetComponent(out Image bgImage) && bgImage.sprite == null)
            {
                _generatedRingSprite = CreateCircleSprite(128, hollowRing: true, ringThicknessNormalized: 0.12f);
                bgImage.sprite = _generatedRingSprite;
            }

            if (handle != null && handle.TryGetComponent(out Image handleImage) && handleImage.sprite == null)
            {
                _generatedKnobSprite = CreateCircleSprite(96, hollowRing: false);
                handleImage.sprite = _generatedKnobSprite;
            }
        }

        private void OnDestroy()
        {
            DestroyGeneratedSprite(ref _generatedRingSprite);
            DestroyGeneratedSprite(ref _generatedKnobSprite);
        }

        private static void DestroyGeneratedSprite(ref Sprite sprite)
        {
            if (sprite == null)
            {
                return;
            }

            if (sprite.texture != null)
            {
                Destroy(sprite.texture);
            }

            Destroy(sprite);
            sprite = null;
        }

        private void Update()
        {
            if (visualGroup == null)
            {
                return;
            }

            float targetAlpha = _isPressed ? activeAlpha : idleAlpha;
            visualGroup.alpha = Mathf.MoveTowards(visualGroup.alpha, targetAlpha, fadeSpeed * Time.unscaledDeltaTime);
        }

        public void ConfigureReferences(RectTransform bg, RectTransform knob, CanvasGroup group)
        {
            background = bg;
            handle = knob;
            visualGroup = group;

            if (visualGroup != null)
            {
                visualGroup.alpha = idleAlpha;
            }
        }

        public void OnPointerDown(PointerEventData eventData)
        {
            if (_isPressed)
            {
                return;
            }

            _isPressed = true;
            _activePointerId = eventData.pointerId;

            if (TryScreenToTouchZoneLocal(eventData.position, out Vector2 localPos))
            {
                _centerLocalPos = localPos;
                if (background != null)
                {
                    background.anchoredPosition = _centerLocalPos;
                }

                if (handle != null)
                {
                    handle.anchoredPosition = Vector2.zero;
                }
            }

            _touchInput = Vector2.zero;
        }

        public void OnDrag(PointerEventData eventData)
        {
            if (!_isPressed || eventData.pointerId != _activePointerId)
            {
                return;
            }

            if (!TryScreenToTouchZoneLocal(eventData.position, out Vector2 localPos))
            {
                return;
            }

            Vector2 delta = localPos - _centerLocalPos;
            float distance = delta.magnitude;

            if (followFingerBeyondRadius && distance > maxRadius)
            {
                Vector2 direction = delta / distance;
                _centerLocalPos = localPos - direction * maxRadius;
                if (background != null)
                {
                    background.anchoredPosition = _centerLocalPos;
                }

                delta = direction * maxRadius;
                distance = maxRadius;
            }

            Vector2 clampedDelta = Vector2.ClampMagnitude(delta, maxRadius);
            if (handle != null)
            {
                handle.anchoredPosition = clampedDelta;
            }

            float normalizedMagnitude = maxRadius > 0.001f ? clampedDelta.magnitude / maxRadius : 0f;
            if (normalizedMagnitude < deadZone)
            {
                _touchInput = Vector2.zero;
            }
            else
            {
                float remapped = (normalizedMagnitude - deadZone) / (1f - deadZone);
                _touchInput = clampedDelta.normalized * Mathf.Clamp01(remapped);
            }
        }

        public void OnPointerUp(PointerEventData eventData)
        {
            if (!_isPressed || eventData.pointerId != _activePointerId)
            {
                return;
            }

            ResetJoystick();
        }

        private void OnDisable()
        {
            ResetJoystick();
        }

        private void ResetJoystick()
        {
            _isPressed = false;
            _activePointerId = -1;
            _touchInput = Vector2.zero;

            if (handle != null)
            {
                handle.anchoredPosition = Vector2.zero;
            }
        }

        private bool TryScreenToTouchZoneLocal(Vector2 screenPosition, out Vector2 localPoint)
        {
            return RectTransformUtility.ScreenPointToLocalPointInRectangle(
                _touchZone,
                screenPosition,
                _uiCamera,
                out localPoint);
        }

        private Vector2 ComputeFinalInput()
        {
            if (_touchInput.sqrMagnitude > 0.0001f)
            {
                return _touchInput;
            }

#if UNITY_EDITOR && ENABLE_LEGACY_INPUT_MANAGER
            if (allowKeyboardFallbackInEditor)
            {
                Vector2 keyInput = new Vector2(
                    UnityEngine.Input.GetAxisRaw("Horizontal"),
                    UnityEngine.Input.GetAxisRaw("Vertical"));
                return Vector2.ClampMagnitude(keyInput, 1f);
            }
#endif
            return Vector2.zero;
        }

        /// <summary>
        /// Gera texturas circulares limpas em tempo de execução para o joystick, sem depender de PNGs externos.
        /// </summary>
        public static Sprite CreateCircleSprite(int size, bool hollowRing, float ringThicknessNormalized = 0.14f)
        {
            Texture2D tex = new Texture2D(size, size, TextureFormat.RGBA32, false)
            {
                wrapMode = TextureWrapMode.Clamp,
                filterMode = FilterMode.Bilinear,
                name = hollowRing ? "FloatingJoystickRing" : "FloatingJoystickKnob"
            };

            Color32[] pixels = new Color32[size * size];
            float half = (size - 1) * 0.5f;
            float outerRadius = half - 1.5f;
            float innerRadius = outerRadius * (1f - Mathf.Clamp(ringThicknessNormalized, 0.05f, 0.9f));

            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                    float dx = x - half;
                    float dy = y - half;
                    float dist = Mathf.Sqrt(dx * dx + dy * dy);

                    float alpha;
                    if (hollowRing)
                    {
                        float outerFade = Mathf.Clamp01(outerRadius - dist + 1f);
                        float innerFade = Mathf.Clamp01(dist - innerRadius + 1f);
                        float fillHint = dist < innerRadius ? 0.12f : 0f;
                        alpha = Mathf.Max(outerFade * innerFade, fillHint * outerFade);
                    }
                    else
                    {
                        alpha = Mathf.Clamp01(outerRadius - dist + 1f);
                    }

                    byte a = (byte)Mathf.RoundToInt(alpha * 255f);
                    pixels[y * size + x] = new Color32(255, 255, 255, a);
                }
            }

            tex.SetPixels32(pixels);
            tex.Apply(false, true);

            return Sprite.Create(tex, new Rect(0, 0, size, size), new Vector2(0.5f, 0.5f), 100f);
        }
    }
}
