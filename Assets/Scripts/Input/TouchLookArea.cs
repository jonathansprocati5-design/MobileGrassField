using UnityEngine;
using UnityEngine.EventSystems;

namespace MobileGrassField.Input
{
    /// <summary>
    /// Área opcional no lado direito da tela para girar a câmera arrastando o dedo,
    /// funcionando em conjunto com o controle flutuante no lado esquerdo.
    /// </summary>
    public sealed class TouchLookArea : MonoBehaviour,
        IPointerDownHandler,
        IDragHandler,
        IPointerUpHandler
    {
        [SerializeField, Range(0.05f, 1.5f)] private float sensitivity = 0.22f;

        private int _activePointerId = -1;
        private bool _isDragging;
        private Vector2 _accumulatedDelta;

        public Vector2 ConsumeLookDelta()
        {
            Vector2 delta = _accumulatedDelta;
            _accumulatedDelta = Vector2.zero;
            return delta;
        }

        public void OnPointerDown(PointerEventData eventData)
        {
            if (_isDragging)
            {
                return;
            }

            _isDragging = true;
            _activePointerId = eventData.pointerId;
        }

        public void OnDrag(PointerEventData eventData)
        {
            if (!_isDragging || eventData.pointerId != _activePointerId)
            {
                return;
            }

            _accumulatedDelta += eventData.delta * sensitivity;
        }

        public void OnPointerUp(PointerEventData eventData)
        {
            if (!_isDragging || eventData.pointerId != _activePointerId)
            {
                return;
            }

            _isDragging = false;
            _activePointerId = -1;
        }

        private void OnDisable()
        {
            _isDragging = false;
            _activePointerId = -1;
            _accumulatedDelta = Vector2.zero;
        }
    }
}
